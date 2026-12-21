import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/file_service.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_matcher.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// Searches the cached AMLL TTML database index and fetches raw TTML lyrics.
class AmllTtmlDbSource extends LyricsSource {
  AmllTtmlDbSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
    List<String> indexUrls = AppConstants.amllIndexUrls,
    List<String> rawLyricBaseUrls = AppConstants.amllRawLyricBaseUrls,
    File? cacheFile,
    this.enableDiskCache = true,
    this.cacheTtl = AppConstants.amllIndexCacheTtl,
    this.failureCooldown = AppConstants.amllIndexFailureCooldown,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _indexUrls = List<String>.unmodifiable(indexUrls),
       _rawLyricBaseUrls = List<String>.unmodifiable(rawLyricBaseUrls),
       _cacheFile =
           cacheFile ??
           File(
             p.join(
               Directory.systemTemp.path,
               AppConstants.amllIndexCacheFileName,
             ),
           ),
       _clock = clock ?? DateTime.now;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final List<String> _indexUrls;
  final List<String> _rawLyricBaseUrls;
  final File _cacheFile;
  final bool enableDiskCache;
  final Duration cacheTtl;
  final Duration failureCooldown;
  final DateTime Function() _clock;

  static int _cacheWriteCounter = 0;
  static const int _isolateParseThresholdBytes = 65536;
  static const int _searchYieldCheckStride = 256;
  static const int _searchYieldSliceMs = 6;

  List<_AmllIndexEntry>? _cachedEntries;
  DateTime? _cachedAt;
  Future<List<_AmllIndexEntry>>? _inFlightIndexLoad;
  DateTime? _lastFailedAt;
  LyricSourceIssue? _lastIndexIssue;

  @override
  LyricSourceId get id => LyricSourceId.amll;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    return (await searchWithDiagnostics(query, limit: limit)).candidates;
  }

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (limit <= 0 || query.keyword.trim().isEmpty) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final entries = await _loadIndex();
    if (entries.isEmpty) {
      return (candidates: const <LyricCandidate>[], issue: _lastIndexIssue);
    }
    // Yield once out of microtasks so a warm-cache hit never blocks an active
    // frame/dialog transition synchronously before painting.
    await Future<void>.delayed(Duration.zero);

    final preparedQuery = PreparedLyricQuery.from(query);
    final queryTitle = preparedQuery.normalizedTitle;
    final queryTokens = preparedQuery.titleTokens
        .where((token) => token.length >= 2)
        .toList();
    final queryTitleChars = <int>{...queryTitle.runes}..remove(0x20);
    final matches = <({_AmllIndexEntry entry, double score})>[];
    final sliceWatch = Stopwatch()..start();

    for (var i = 0; i < entries.length; i++) {
      if (i > 0 &&
          (i & (_searchYieldCheckStride - 1)) == 0 &&
          sliceWatch.elapsedMilliseconds >= _searchYieldSliceMs) {
        await Future<void>.delayed(Duration.zero);
        sliceWatch.reset();
      }
      final entry = entries[i];
      if (queryTitle.isNotEmpty) {
        final normTitle = entry.prepared.normalizedTitle;
        if (normTitle.isEmpty) continue;
        if (queryTokens.isNotEmpty) {
          var tokenHit = false;
          for (final token in queryTokens) {
            if (normTitle.contains(token)) {
              tokenHit = true;
              break;
            }
          }
          if (!tokenHit) {
            // Fall back to multi-rune overlap for typos/CJK differences.
            var overlap = 0;
            final minOverlap = queryTitleChars.length >= 4 ? 2 : 1;
            for (final rune in normTitle.runes) {
              if (rune != 0x20 && queryTitleChars.contains(rune)) {
                overlap++;
                if (overlap >= minOverlap) break;
              }
            }
            if (overlap < minOverlap) continue;
          }
        } else if (queryTitleChars.isNotEmpty) {
          var hit = false;
          for (final rune in normTitle.runes) {
            if (rune != 0x20 && queryTitleChars.contains(rune)) {
              hit = true;
              break;
            }
          }
          if (!hit) continue;
        }
      }
      final score = LyricsMatcher.scorePrepared(
        preparedQuery,
        entry.prepared,
        minScore: AppConstants.amllMinSearchScore,
      );
      if (score >= AppConstants.amllMinSearchScore) {
        matches.add((entry: entry, score: score));
      }
    }
    matches.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byRevision = b.entry.timestampMs.compareTo(a.entry.timestampMs);
      return byRevision != 0
          ? byRevision
          : a.entry.rawLyricFile.compareTo(b.entry.rawLyricFile);
    });
    return (
      candidates: [
        for (final match in matches.take(limit)) match.entry.candidate,
      ],
      issue: null,
    );
  }

  Future<List<_AmllIndexEntry>> _loadIndex() {
    final cached = _cachedEntries;
    final cachedAt = _cachedAt;
    if (cached != null &&
        cachedAt != null &&
        _clock().difference(cachedAt) < cacheTtl) {
      return Future.value(cached);
    }
    final failedAt = _lastFailedAt;
    if (failedAt != null && _clock().difference(failedAt) < failureCooldown) {
      return Future.value(cached ?? const []);
    }
    final inFlight = _inFlightIndexLoad;
    if (inFlight != null) return inFlight;
    final load = _loadIndexUncached();
    late final Future<List<_AmllIndexEntry>> trackedLoad;
    trackedLoad = load.whenComplete(() {
      if (identical(_inFlightIndexLoad, trackedLoad)) {
        _inFlightIndexLoad = null;
      }
    });
    _inFlightIndexLoad = trackedLoad;
    return trackedLoad;
  }

  Future<List<_AmllIndexEntry>> _loadIndexUncached() async {
    if (enableDiskCache) {
      try {
        if (await _cacheFile.exists()) {
          final modified = await _cacheFile.lastModified();
          if (_clock().difference(modified) < cacheTtl) {
            final bytes = await _cacheFile.readAsBytes();
            final cached = await _parseIndexBytesAsync(bytes);
            if (cached.isNotEmpty) {
              _cachedEntries = cached;
              _cachedAt = modified;
              _lastFailedAt = null;
              _lastIndexIssue = null;
              return cached;
            }
          }
        }
      } on Object {
        // A missing or unreadable cache must never prevent network lookup.
      }
    }

    LyricSourceIssue? lastMirrorIssue;
    for (final indexUrl in _indexUrls) {
      try {
        final fetched = await _fetchIndexBytes(Uri.parse(indexUrl));
        if (fetched.statusCode != 200) {
          lastMirrorIssue = LyricSourceIssue(
            state: LyricSourceHealthState.httpError,
            statusCode: fetched.statusCode,
            message: 'AMLL-TTML-DB index HTTP ${fetched.statusCode}',
            retryAfterHeader: fetched.retryAfterHeader,
            retryable: false,
          );
          continue;
        }
        final bytes = fetched.bytes;
        final entries = await _parseIndexBytesAsync(bytes);
        if (entries.isEmpty) {
          lastMirrorIssue = const LyricSourceIssue(
            state: LyricSourceHealthState.parseError,
            message: 'AMLL-TTML-DB index returned invalid JSONL',
          );
          continue;
        }
        _cachedEntries = entries;
        _cachedAt = _clock();
        _lastFailedAt = null;
        _lastIndexIssue = null;
        if (enableDiskCache) await _writeDiskCache(bytes);
        return entries;
      } on TimeoutException catch (error) {
        lastMirrorIssue = LyricSourceIssue(
          state: LyricSourceHealthState.timeout,
          message: error.toString(),
        );
      } on FormatException catch (error) {
        lastMirrorIssue = LyricSourceIssue(
          state: LyricSourceHealthState.parseError,
          message: error.message,
        );
      } on Object catch (error) {
        lastMirrorIssue = LyricSourceIssue(
          state: LyricSourceHealthState.networkError,
          message: error.toString(),
          retryable: false,
        );
        // Try the next mirror before entering the failure cooldown.
      }
    }
    _lastFailedAt = _clock();
    _lastIndexIssue = lastMirrorIssue;
    if (_cachedEntries != null && _cachedEntries!.isNotEmpty) {
      return _cachedEntries!;
    }
    if (enableDiskCache) {
      try {
        if (await _cacheFile.exists()) {
          final bytes = await _cacheFile.readAsBytes();
          final stale = await _parseIndexBytesAsync(bytes);
          if (stale.isNotEmpty) {
            final modified = await _cacheFile.lastModified();
            _cachedEntries = stale;
            _cachedAt = modified;
            return stale;
          }
        }
      } on Object {
        // Best-effort stale disk cache fallback when all mirrors fail.
      }
    }
    return const [];
  }

  Future<List<_AmllIndexEntry>> _parseIndexBytesAsync(Uint8List bytes) async {
    if (bytes.length >= _isolateParseThresholdBytes) {
      return compute(_parseIndexBytes, bytes);
    }
    return _parseIndexBytes(bytes);
  }

  Future<({int statusCode, String? retryAfterHeader, Uint8List bytes})>
  _fetchIndexBytes(Uri initialUri) async {
    var currentUri = initialUri;
    final deadline = DateTime.now().add(_timeout);
    for (var hop = 0; hop <= AppConstants.metadataCoverMaxRedirects; hop++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException('AMLL-TTML-DB index request timed out');
      }
      final request = http.Request('GET', currentUri)..followRedirects = false;
      final streamed = await _client.send(request).timeout(remaining);
      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        await streamed.stream.drain<void>();
        final location = streamed.headers['location'];
        if (location == null || location.trim().isEmpty) {
          return (
            statusCode: streamed.statusCode,
            retryAfterHeader: streamed.headers['retry-after'],
            bytes: Uint8List(0),
          );
        }
        final nextUri = currentUri.resolve(location.trim());
        if (nextUri.scheme != 'https') {
          throw const FormatException(
            'AMLL-TTML-DB index redirect must use HTTPS',
          );
        }
        currentUri = nextUri;
        continue;
      }
      if (streamed.statusCode != 200) {
        await streamed.stream.drain<void>();
        return (
          statusCode: streamed.statusCode,
          retryAfterHeader: streamed.headers['retry-after'],
          bytes: Uint8List(0),
        );
      }
      final contentLength = streamed.contentLength;
      if (contentLength != null &&
          contentLength > AppConstants.amllMaxIndexBytes) {
        await streamed.stream.drain<void>();
        throw const FormatException('AMLL-TTML-DB index exceeds max size');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in streamed.stream.timeout(remaining)) {
        if (builder.length + chunk.length > AppConstants.amllMaxIndexBytes) {
          throw const FormatException('AMLL-TTML-DB index exceeds max size');
        }
        builder.add(chunk);
      }
      return (
        statusCode: 200,
        retryAfterHeader: streamed.headers['retry-after'],
        bytes: builder.takeBytes(),
      );
    }
    throw const FormatException('AMLL-TTML-DB index exceeded max redirects');
  }

  Future<void> _writeDiskCache(Uint8List bytes) async {
    final parent = _cacheFile.parent;
    final seq = ++_cacheWriteCounter;
    final tempFile = File('${_cacheFile.path}.$pid.$seq.tmp');
    try {
      if (!await parent.exists()) await parent.create(recursive: true);
      await tempFile.writeAsBytes(bytes, flush: true);
      await FileService.replaceFileAtomically(tempFile.path, _cacheFile.path);
    } on Object {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } on Object {
          // Best-effort temp cleanup.
        }
      }
      // Disk caching is best-effort only.
    }
  }

  static List<_AmllIndexEntry> _parseIndexBytes(Uint8List bytes) {
    final body = utf8.decode(bytes, allowMalformed: true);
    return _parseIndex(body);
  }

  static List<_AmllIndexEntry> _parseIndex(String body) {
    final entries = <_AmllIndexEntry>[];
    var nonEmptyLines = 0;
    for (final line in body.split('\n')) {
      final trimmedLine = line.trim();
      if (trimmedLine.isEmpty) continue;
      nonEmptyLines++;
      try {
        final decoded = jsonDecode(trimmedLine);
        if (decoded is! Map<String, dynamic>) continue;
        final rawValue = decoded['rawLyricFile'];
        if (rawValue is! String) continue;
        final rawLyricFile = rawValue.trim();
        if (!_isSafeFilename(rawLyricFile)) {
          continue;
        }
        final metadata = decoded['metadata'];
        final values = <String, List<String>>{};
        if (metadata is List) {
          for (final pair in metadata) {
            if (pair is! List || pair.length < 2 || pair.first is! String) {
              continue;
            }
            final rawValues = pair[1];
            if (rawValues is! List) continue;
            values[pair.first as String] = rawValues
                .whereType<String>()
                .map((value) => value.trim())
                .where((value) => value.isNotEmpty)
                .toList();
          }
        }
        final title = values['musicName']?.firstOrNull ?? '';
        if (title.isEmpty) continue;
        final artists = values['artists'] ?? const <String>[];
        final album = values['album']?.firstOrNull ?? '';
        final dash = rawLyricFile.indexOf('-');
        final timestampMs = dash > 0
            ? int.tryParse(rawLyricFile.substring(0, dash)) ?? 0
            : 0;
        final candidate = LyricCandidate(
          sourceId: LyricSourceId.amll,
          id: rawLyricFile,
          title: title,
          artists: List<String>.unmodifiable(artists),
          album: album,
          hasVerbatimHint: true,
          extra: {
            'rawLyricFile': rawLyricFile,
            'timestampMs': '$timestampMs',
            if (values['ttmlAuthorGithubLogin']?.isNotEmpty ?? false)
              'ttmlAuthor': values['ttmlAuthorGithubLogin']!.first,
          },
        );
        entries.add(
          _AmllIndexEntry(
            rawLyricFile: rawLyricFile,
            timestampMs: timestampMs,
            prepared: PreparedLyricCandidate.from(candidate),
            candidate: candidate,
          ),
        );
      } on Object {
        // Skip only this malformed JSONL record.
      }
    }
    // Reject heavily corrupted/truncated payloads rather than poisoning the cache.
    if (nonEmptyLines >= 4 && entries.length * 2 < nonEmptyLines) {
      return const [];
    }
    return entries;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final rawLyricFile = (candidate.extra['rawLyricFile'] ?? candidate.id)
        .trim();
    if (!_isSafeFilename(rawLyricFile)) return null;
    final allowedHosts = _rawLyricBaseUrls
        .map((url) => Uri.tryParse(url)?.host.toLowerCase() ?? '')
        .where((host) => host.isNotEmpty)
        .toSet();
    for (final base in _rawLyricBaseUrls) {
      try {
        final body = await LyricSourceHelpers.fetchTrustedText(
          _client,
          Uri.parse('$base${Uri.encodeComponent(rawLyricFile)}'),
          allowedHostSuffixes: allowedHosts,
          headers: const {},
          timeout: _timeout,
          sourceLabel: 'AMLL-TTML-DB',
        );
        if (body == null || body.trim().isEmpty) continue;
        final doc = LyricParser.parse(
          body,
          formatHint: LyricFormat.ttml,
          source: id.name,
        );
        if (doc.isNotEmpty) {
          return doc.copyWith(
            metadata: doc.metadata.copyWith(
              title: doc.metadata.title ?? candidate.title,
              artist:
                  doc.metadata.artist ??
                  (candidate.artists.isEmpty
                      ? null
                      : candidate.artists.join(' / ')),
              album:
                  doc.metadata.album ??
                  (candidate.album.isEmpty ? null : candidate.album),
              source: id.name,
            ),
          );
        }
      } on Object {
        // Try the next raw-lyrics mirror.
      }
    }
    return null;
  }

  static bool _isSafeFilename(String value) {
    return value.isNotEmpty &&
        value != '.' &&
        value != '..' &&
        !value.contains('/') &&
        !value.contains('\\') &&
        !value.contains('..');
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}

class _AmllIndexEntry {
  const _AmllIndexEntry({
    required this.rawLyricFile,
    required this.timestampMs,
    required this.prepared,
    required this.candidate,
  });

  final String rawLyricFile;
  final int timestampMs;
  final PreparedLyricCandidate prepared;
  final LyricCandidate candidate;
}
