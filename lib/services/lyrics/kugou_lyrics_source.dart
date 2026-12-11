import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/krc_decryptor.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// Kugou online lyric source (song search, lyric search and KRC decryption).
class KugouLyricsSource extends LyricsSource {
  KugouLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
    bool allowLyricFallback = true,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _allowLyricFallback = allowLyricFallback;

  static final Uri _songSearchUri = Uri.parse(
    'http://mobilecdn.kugou.com/api/v3/search/song',
  );
  static final Uri _lyricSearchBaseUri = Uri.parse(
    'https://lyrics.kugou.com/search',
  );
  static final Uri _downloadUri = Uri.parse(
    'https://lyrics.kugou.com/download',
  );
  static final RegExp _artistSplit = RegExp(r'\s*、\s*');

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final bool _allowLyricFallback;

  @override
  LyricSourceId get id => LyricSourceId.kugou;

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
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    if (!_allowLyricFallback) {
      final primary = await _searchSongs(keyword, limit, throwOnError: true);
      return (candidates: primary, issue: null);
    }
    LyricSourceIssue? primaryIssue;
    try {
      final primary = await _searchSongs(keyword, limit, throwOnError: true);
      if (primary.isNotEmpty) {
        return (candidates: primary, issue: null);
      }
    } on LyricSourceHttpException catch (error) {
      primaryIssue = LyricSourceIssue(
        state: LyricSourceHealthState.httpError,
        statusCode: error.statusCode,
        message: error.message,
        retryAfterHeader: error.retryAfterHeader,
      );
    } on TimeoutException catch (error) {
      primaryIssue = LyricSourceIssue(
        state: LyricSourceHealthState.timeout,
        message: error.toString(),
      );
    } on FormatException catch (error) {
      primaryIssue = LyricSourceIssue(
        state: LyricSourceHealthState.parseError,
        message: error.message,
      );
    } on IOException catch (error) {
      primaryIssue = LyricSourceIssue(
        state: LyricSourceHealthState.networkError,
        message: error.toString(),
      );
    } on http.ClientException catch (error) {
      primaryIssue = LyricSourceIssue(
        state: LyricSourceHealthState.networkError,
        message: error.toString(),
      );
    } on Object {
      // The mobile CDN is occasionally unavailable; fall back below.
    }
    final fallback = await _searchLyrics(keyword, query.durationMs, limit);
    if (fallback.candidates.isNotEmpty || fallback.issue != null) {
      return fallback;
    }
    return (candidates: const <LyricCandidate>[], issue: primaryIssue);
  }

  Future<List<LyricCandidate>> _searchSongs(
    String keyword,
    int limit, {
    bool throwOnError = false,
  }) async {
    final uri = _songSearchUri.replace(
      queryParameters: {
        'format': 'json',
        'keyword': keyword,
        'page': '1',
        'pagesize': '$limit',
        'showtype': '1',
      },
    );
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      if (throwOnError) {
        throw LyricSourceHttpException(
          response.statusCode,
          'Kugou song search HTTP ${response.statusCode}',
          uri,
          response.headers['retry-after'],
        );
      }
      return const [];
    }
    final decoded = _tryDecodeJsonMap(response.bodyBytes);
    if (decoded == null) {
      if (throwOnError) {
        throw const FormatException('Kugou song search returned invalid JSON');
      }
      return const [];
    }
    final errcode = decoded['errcode'];
    if (errcode is num && errcode != 0) return const [];
    final status = decoded['status'];
    if (status is num && status != 1) return const [];
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) return const [];
    final info = data['info'];
    if (info is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in info) {
      if (item is! Map<String, dynamic>) continue;
      final title = _string(item['songname']);
      final hash = _idString(item['hash']);
      final albumAudioId = _idString(item['album_audio_id']);
      final audioId = _idString(item['audio_id']);
      final recordId = hash.isNotEmpty
          ? hash
          : albumAudioId.isNotEmpty
          ? albumAudioId
          : audioId;
      if (title.isEmpty || recordId.isEmpty) continue;
      final duration = item['duration'];
      final album = _string(item['album_name']);
      final artists = _string(item['singername'])
          .split(_artistSplit)
          .map((artist) => artist.trim())
          .where((artist) => artist.isNotEmpty)
          .toList();
      final cover = _extractCoverUrls(item);
      candidates.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: List<String>.unmodifiable(artists),
          album: album,
          durationMs: duration is num && duration > 0
              ? (duration * 1000).round()
              : null,
          hasVerbatimHint: true,
          extra: {
            if (hash.isNotEmpty) 'hash': hash,
            if (albumAudioId.isNotEmpty) 'album_audio_id': albumAudioId,
            if (audioId.isNotEmpty) 'audio_id': audioId,
            if (cover.primary.isNotEmpty) 'coverUrl': cover.primary,
            if (cover.fallback.isNotEmpty) 'coverFallbackUrl': cover.fallback,
          },
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  static ({String primary, String fallback}) _extractCoverUrls(
    Map<String, dynamic> item,
  ) {
    final transParam = item['trans_param'];
    final unionCover = transParam is Map<String, dynamic>
        ? _string(transParam['union_cover'])
        : '';
    final raw = unionCover.isNotEmpty
        ? unionCover
        : _string(item['sizable_cover']).isNotEmpty
        ? _string(item['sizable_cover'])
        : _string(item['img']).isNotEmpty
        ? _string(item['img'])
        : _string(item['cover']);
    if (raw.isEmpty) return (primary: '', fallback: '');
    final primary = _upgradeHttps(raw.replaceAll('{size}', '400'));
    if (primary.isEmpty) return (primary: '', fallback: '');
    final fallback = raw.contains('{size}')
        ? _upgradeHttps(raw.replaceAll('{size}', '240'))
        : '';
    return (primary: primary, fallback: fallback != primary ? fallback : '');
  }

  static String _upgradeHttps(String url) {
    if (url.startsWith('http://')) {
      return 'https://${url.substring(7)}';
    }
    return url.startsWith('https://') ? url : '';
  }

  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  _searchLyrics(String keyword, int? durationMs, int limit) async {
    final response = await _client
        .get(_buildLyricSearchUri(keyword, durationMs: durationMs))
        .timeout(_timeout);
    if (response.statusCode != 200) {
      return (
        candidates: const <LyricCandidate>[],
        issue: LyricSourceIssue(
          state: LyricSourceHealthState.httpError,
          statusCode: response.statusCode,
          message: 'Kugou search HTTP ${response.statusCode}',
          retryAfterHeader: response.headers['retry-after'],
        ),
      );
    }
    final decoded = _tryDecodeJsonMap(response.bodyBytes);
    if (decoded == null) {
      return (
        candidates: const <LyricCandidate>[],
        issue: const LyricSourceIssue(
          state: LyricSourceHealthState.parseError,
          message: 'Kugou search returned invalid JSON',
        ),
      );
    }
    final candidates = decoded['candidates'];
    if (candidates is! List) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }

    final results = <LyricCandidate>[];
    for (final item in candidates) {
      if (item is! Map<String, dynamic>) continue;
      final recordId = _idString(item['id']);
      final title = _string(item['song']);
      if (recordId.isEmpty || title.isEmpty) continue;
      final accessKey = _string(item['accesskey']);
      final album = _string(item['album']);
      final duration = item['duration'];
      results.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: _string(item['singer'])
              .split(_artistSplit)
              .map((artist) => artist.trim())
              .where((artist) => artist.isNotEmpty)
              .toList(),
          album: album,
          durationMs: duration is num && duration > 0 ? duration.round() : null,
          hasVerbatimHint: item['krctype'] == 2,
          extra: {'lyricId': recordId, 'accesskey': accessKey},
        ),
      );
      if (results.length >= limit) break;
    }
    return (candidates: results, issue: null);
  }

  Uri _buildLyricSearchUri(String keyword, {int? durationMs, String? hash}) {
    return _lyricSearchBaseUri.replace(
      queryParameters: {
        'ver': '1',
        'man': 'yes',
        'client': 'pc',
        'keyword': keyword,
        if (durationMs != null && durationMs > 0) 'duration': '$durationMs',
        if (hash != null && hash.isNotEmpty) 'hash': hash,
      },
    );
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    var lyricId = _idString(candidate.extra['lyricId']);
    var accessKey = _string(candidate.extra['accesskey']);
    Map<String, dynamic>? selected;
    if (lyricId.isEmpty || accessKey.isEmpty) {
      final artists = candidate.artists.join('、');
      final keyword = artists.isEmpty
          ? candidate.title
          : '$artists - ${candidate.title}';
      final searchUri = _buildLyricSearchUri(
        keyword,
        durationMs: candidate.durationMs,
        hash: _string(candidate.extra['hash']),
      );
      final response = await _client.get(searchUri).timeout(_timeout);
      if (response.statusCode != 200) {
        if (_isRetryableStatus(response.statusCode)) {
          throw LyricSourceHttpException(
            response.statusCode,
            'Kugou lyric search HTTP ${response.statusCode}',
            searchUri,
            response.headers['retry-after'],
          );
        }
        return null;
      }
      final decoded = _tryDecodeJsonMap(response.bodyBytes);
      if (decoded == null) return null;
      selected = _pickBestLyric(decoded);
      if (selected == null) return null;
      lyricId = _idString(selected['id']);
      accessKey = _string(selected['accesskey']);
    }
    if (lyricId.isEmpty || accessKey.isEmpty) return null;

    final downloadUri = _downloadUri.replace(
      queryParameters: {
        'ver': '1',
        'client': 'pc',
        'id': lyricId,
        'accesskey': accessKey,
        'fmt': 'krc',
        'charset': 'utf8',
      },
    );
    final response = await _client.get(downloadUri).timeout(_timeout);
    if (response.statusCode != 200) {
      if (_isRetryableStatus(response.statusCode)) {
        throw LyricSourceHttpException(
          response.statusCode,
          'Kugou lyric download HTTP ${response.statusCode}',
          downloadUri,
          response.headers['retry-after'],
        );
      }
      return null;
    }
    final decoded = _tryDecodeJsonMap(response.bodyBytes);
    if (decoded == null) return null;
    final content = _string(decoded['content']);
    if (content.isEmpty) return null;
    final List<int> bytes;
    try {
      bytes = base64.decode(
        base64.normalize(content.replaceAll(_whitespace, '')),
      );
    } on FormatException {
      return null;
    }
    final contentType = decoded['contenttype'] ?? selected?['contenttype'];
    final LyricDocument doc;
    try {
      doc = contentType == 2 || !KrcDecryptor.hasKrcHeader(bytes)
          ? LyricParser.parse(
              utf8.decode(bytes, allowMalformed: true),
              source: id.name,
            )
          : LyricParser.parse(
              KrcDecryptor.decryptBytes(bytes),
              formatHint: LyricFormat.krc,
              source: id.name,
            );
    } on FormatException {
      return null;
    }
    if (doc.isEmpty) return null;
    return doc.copyWith(
      metadata: doc.metadata.copyWith(
        title: doc.metadata.title ?? candidate.title,
        artist:
            doc.metadata.artist ??
            (candidate.artists.isEmpty ? null : candidate.artists.join(' / ')),
        album:
            doc.metadata.album ??
            (candidate.album.isEmpty ? null : candidate.album),
        source: id.name,
      ),
    );
  }

  static final RegExp _whitespace = RegExp(r'\s+');

  static Map<String, dynamic>? _pickBestLyric(Map<String, dynamic> decoded) {
    final candidates = decoded['candidates'];
    if (candidates is! List) return null;
    final proposalId = _idString(decoded['proposal']);
    Map<String, dynamic>? best;
    num? bestScore;
    var bestRank = -1;
    var bestProposalMatch = false;
    for (final item in candidates) {
      if (item is! Map<String, dynamic>) continue;
      final itemId = _idString(item['id']);
      if (itemId.isEmpty || _string(item['accesskey']).isEmpty) {
        continue;
      }
      final rank =
          (item['krctype'] == 2 ? 2 : 0) + (item['contenttype'] != 2 ? 1 : 0);
      final proposalMatch = proposalId.isNotEmpty && proposalId == itemId;
      final score = item['score'] is num ? item['score'] as num : null;
      final outranks =
          best == null ||
          rank > bestRank ||
          (rank == bestRank &&
              proposalMatch != bestProposalMatch &&
              proposalMatch) ||
          (rank == bestRank &&
              proposalMatch == bestProposalMatch &&
              (score ?? 0) > (bestScore ?? 0));
      if (outranks) {
        best = item;
        bestRank = rank;
        bestScore = score;
        bestProposalMatch = proposalMatch;
      }
    }
    return best;
  }

  static Map<String, dynamic>? _tryDecodeJsonMap(List<int> bodyBytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bodyBytes, allowMalformed: true));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static bool _isRetryableStatus(int statusCode) =>
      statusCode == 408 || statusCode == 429 || statusCode >= 500;

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String _idString(Object? value) {
    if (value is String) return value.trim();
    if (value is num) return value.toString();
    return '';
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
