import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// JOOX's public search and JSONP lyric endpoints.
class JooxLyricsSource extends LyricsSource {
  JooxLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  static final Uri _searchUri = Uri.parse(AppConstants.jooxSearchEndpoint);
  static final Uri _lyricUri = Uri.parse(AppConstants.jooxLyricEndpoint);
  static final RegExp _jsonpWrapper = RegExp(
    r'^\s*(?:MusicJsonCallback|musicJsonCallback)\s*\(([\s\S]*)\)\s*;?\s*$',
  );
  static final RegExp _whitespace = RegExp(r'\s+');
  static const Map<String, String> _headers = {
    'User-Agent': AppConstants.desktopBrowserUserAgent,
    'Accept': 'application/json, text/plain, */*',
    'Origin': AppConstants.jooxOrigin,
    'Referer': AppConstants.jooxReferer,
    'X-Forwarded-For': AppConstants.jooxForwardedForIp,
  };

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  @override
  LyricSourceId get id => LyricSourceId.joox;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => (await searchWithDiagnostics(query, limit: limit)).candidates;

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (query.keyword.isEmpty || limit <= 0) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final uri = _searchUri.replace(
      queryParameters: {
        'country': AppConstants.jooxCountry,
        'lang': AppConstants.jooxLanguage,
        'key': query.keyword,
        'type': '0',
      },
    );
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(_timeout);
    final parsed = LyricSourceHelpers.decodeSearchJsonResponse(
      response,
      sourceLabel: 'JOOX',
    );
    if (parsed.issue != null) {
      return (candidates: const <LyricCandidate>[], issue: parsed.issue);
    }
    final decoded = parsed.json;
    if (decoded == null) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final tracks = decoded['tracks'];
    if (tracks is! List) {
      final code = decoded['code'] ?? decoded['retcode'];
      if (code is num && code != 0) {
        final msg = LyricSourceHelpers.nonEmptyString(
          decoded['msg'] ?? decoded['message'],
        );
        return (
          candidates: const <LyricCandidate>[],
          issue: LyricSourceIssue(
            state: LyricSourceHealthState.parseError,
            message: msg.isNotEmpty
                ? 'JOOX API error $code: $msg'
                : 'JOOX API error $code',
            retryable: false,
          ),
        );
      }
      return (candidates: const <LyricCandidate>[], issue: null);
    }

    final candidates = <LyricCandidate>[];
    for (final entry in tracks) {
      final Map<String, dynamic>? item;
      if (entry is Map<String, dynamic>) {
        item = entry;
      } else if (entry is List && entry.isNotEmpty) {
        final first = entry.first;
        item = first is Map<String, dynamic> ? first : null;
      } else {
        item = null;
      }
      if (item == null) continue;
      final recordId = LyricSourceHelpers.nonEmptyString(item['id']);
      final title = LyricSourceHelpers.nonEmptyString(item['name']);
      if (recordId.isEmpty || title.isEmpty) continue;
      final cover = _extractCoverUrls(item);
      candidates.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: LyricSourceHelpers.extractArtistNames(item['artist_list']),
          album: LyricSourceHelpers.nonEmptyString(item['album_name']),
          durationMs: LyricSourceHelpers.parseDurationMs(item['play_duration']),
          extra: {
            if (cover.primary.isNotEmpty) 'coverUrl': cover.primary,
            if (cover.fallback.isNotEmpty) 'coverFallbackUrl': cover.fallback,
          },
        ),
      );
      if (candidates.length >= limit) break;
    }
    return (candidates: candidates, issue: null);
  }

  static ({String primary, String fallback}) _extractCoverUrls(
    Map<String, dynamic> item,
  ) {
    final images = <({String url, num width, int order})>[];
    final rawImages = item['images'];
    final values = rawImages is List
        ? rawImages
        : rawImages is Map<String, dynamic>
        ? rawImages.values
        : const <Object?>[];
    var order = 0;
    for (final value in values) {
      if (value is! Map<String, dynamic>) continue;
      final url = LyricSourceHelpers.resolveHttpsUrl(
        LyricSourceHelpers.firstNonEmptyString(
          value['url'],
          LyricSourceHelpers.firstNonEmptyString(value['pic'], value['image']),
        ),
      );
      if (url.isEmpty) continue;
      final rawWidth = value['width'];
      final width = rawWidth is num ? rawWidth : num.tryParse('$rawWidth') ?? 0;
      images.add((url: url, width: width, order: order++));
    }
    images.sort((a, b) {
      final byWidth = b.width.compareTo(a.width);
      return byWidth != 0 ? byWidth : a.order.compareTo(b.order);
    });
    final primary = images.isEmpty ? '' : images.first.url;
    final fallback = images.isEmpty
        ? ''
        : images
              .skip(1)
              .map((image) => image.url)
              .firstWhere((url) => url != primary, orElse: () => '');
    return (primary: primary, fallback: fallback);
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    if (candidate.id.trim().isEmpty) return null;
    final uri = _lyricUri.replace(
      queryParameters: {
        'musicid': candidate.id,
        'country': AppConstants.jooxCountry,
        'lang': AppConstants.jooxLanguage,
      },
    );
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(_timeout);
    if (response.statusCode != 200) {
      if (response.statusCode == 404 || response.statusCode == 410) {
        return null;
      }
      throw LyricSourceHttpException(
        response.statusCode,
        'JOOX lyric fetch failed with status ${response.statusCode}',
        uri,
        response.headers['retry-after'],
      );
    }
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    final Object? decoded;
    try {
      decoded = jsonDecode(_stripJsonpWrapper(text));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final code = decoded['code'];
    if (code != null && (code is! num || code != 0)) return null;
    final lrcText = _decodeBase64Text(decoded['lyric']);
    if (lrcText == null) return null;
    final original = LyricParser.parse(
      lrcText,
      formatHint: LyricFormat.lineLrc,
      source: id.name,
    );
    if (original.isEmpty) return null;
    final transText = _decodeBase64Text(
      decoded['translate'] ?? decoded['trans'],
    );
    final translation = transText == null
        ? null
        : LyricParser.parse(transText, splitInlineTranslation: false);
    final document = translation == null || translation.isEmpty
        ? original
        : LyricParser.mergeTracks(original: original, translation: translation);
    return LyricSourceHelpers.enrichDocumentMetadata(document, candidate);
  }

  static String _stripJsonpWrapper(String raw) {
    final text = raw.trim();
    final match = _jsonpWrapper.firstMatch(text);
    return match == null ? text : match.group(1)!.trim();
  }

  static String? _decodeBase64Text(Object? value) {
    if (value is! String) return null;
    final normalized = value.replaceAll(_whitespace, '');
    if (normalized.isEmpty ||
        normalized == 'NULL' ||
        normalized.toLowerCase() == 'null') {
      return null;
    }
    try {
      return utf8.decode(
        base64.decode(base64.normalize(normalized)),
        allowMalformed: true,
      );
    } on FormatException {
      return null;
    }
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
