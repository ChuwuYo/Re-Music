import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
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

  List<_AmllIndexEntry>? _cachedEntries;
  DateTime? _cachedAt;
  Future<List<_AmllIndexEntry>>? _inFlightIndexLoad;
  DateTime? _lastFailedAt;

  @override
  LyricSourceId get id => LyricSourceId.amll;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (limit <= 0 || query.keyword.trim().isEmpty) return const [];
    final entries = await _loadIndex();
    final queryTitle = LyricsMatcher.normalizeText(query.title);
    final queryKeyword = LyricsMatcher.normalizeText(query.keyword);
    final queryCharacters = <int>{...queryTitle.runes, ...queryKeyword.runes}
      ..remove(0x20);
    final matches = <({_AmllIndexEntry entry, double score})>[];

    for (final entry in entries) {
      if (queryCharacters.isNotEmpty &&
          entry.searchableRunes.isNotEmpty &&
          !entry.searchableRunes.any(queryCharacters.contains)) {
        continue;
      }
      final candidate = entry.candidate;
      final score = LyricsMatcher.score(query, candidate);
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
    return [for (final match in matches.take(limit)) match.entry.candidate];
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
            final cached = _parseIndex(await _cacheFile.readAsString());
            if (cached.isNotEmpty) {
              _cachedEntries = cached;
              _cachedAt = modified;
              return cached;
            }
          }
        }
      } on Object {
        // A missing or unreadable cache must never prevent network lookup.
      }
    }

    for (final indexUrl in _indexUrls) {
      try {
        final response = await _client
            .get(Uri.parse(indexUrl))
            .timeout(_timeout);
        if (response.statusCode != 200) continue;
        final body = utf8.decode(response.bodyBytes, allowMalformed: true);
        final entries = _parseIndex(body);
        if (entries.isEmpty) continue;
        _cachedEntries = entries;
        _cachedAt = _clock();
        _lastFailedAt = null;
        if (enableDiskCache) await _writeDiskCache(body);
        return entries;
      } on Object {
        // Try the next mirror before entering the failure cooldown.
      }
    }
    _lastFailedAt = _clock();
    return _cachedEntries ?? const [];
  }

  Future<void> _writeDiskCache(String body) async {
    try {
      final parent = _cacheFile.parent;
      if (!await parent.exists()) await parent.create(recursive: true);
      await _cacheFile.writeAsString(body, flush: true);
    } on Object {
      // Disk caching is best-effort only.
    }
  }

  static List<_AmllIndexEntry> _parseIndex(String body) {
    final entries = <_AmllIndexEntry>[];
    for (final line in body.split('\n')) {
      if (line.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is! Map<String, dynamic>) continue;
        final rawLyricFile = decoded['rawLyricFile'];
        if (rawLyricFile is! String || !_isSafeFilename(rawLyricFile)) {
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
        final searchable = LyricsMatcher.normalizeText(
          '$title ${artists.join(' ')}',
        );
        final searchableRunes = <int>{...searchable.runes}..remove(0x20);
        entries.add(
          _AmllIndexEntry(
            rawLyricFile: rawLyricFile,
            timestampMs: timestampMs,
            searchableRunes: searchableRunes,
            candidate: LyricCandidate(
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
            ),
          ),
        );
      } on Object {
        // Skip only this malformed JSONL record.
      }
    }
    return entries;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final rawLyricFile = (candidate.extra['rawLyricFile'] ?? candidate.id)
        .trim();
    if (!_isSafeFilename(rawLyricFile)) return null;
    for (final base in _rawLyricBaseUrls) {
      try {
        final response = await _client
            .get(Uri.parse('$base${Uri.encodeComponent(rawLyricFile)}'))
            .timeout(_timeout);
        if (response.statusCode != 200) continue;
        final body = utf8.decode(response.bodyBytes, allowMalformed: true);
        if (body.trim().isEmpty) continue;
        final doc = LyricParser.parse(
          body,
          formatHint: LyricFormat.ttml,
          source: id.name,
        );
        if (doc.isNotEmpty) return doc;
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
    required this.searchableRunes,
    required this.candidate,
  });

  final String rawLyricFile;
  final int timestampMs;
  final Set<int> searchableRunes;
  final LyricCandidate candidate;
}
