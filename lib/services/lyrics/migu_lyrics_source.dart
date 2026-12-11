import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// Migu's public H5 search and listen-strategy lyric endpoints.
class MiguLyricsSource extends LyricsSource {
  MiguLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  static final Uri _searchUri = Uri.parse(AppConstants.miguSearchEndpoint);
  static final Uri _strategyUri = Uri.parse(
    AppConstants.miguListenStrategyEndpoint,
  );
  static const Map<String, String> _apiHeaders = {
    'User-Agent': AppConstants.desktopBrowserUserAgent,
    'Accept': 'application/json, text/plain, */*',
    'Origin': AppConstants.miguOrigin,
    'Referer': AppConstants.miguReferer,
    'ua': AppConstants.miguUserAgent,
    'version': AppConstants.miguVersion,
    'channel': AppConstants.miguChannel,
    'subchannel': AppConstants.miguChannel,
  };
  static const Map<String, String> _lyricHeaders = {
    'User-Agent': AppConstants.desktopBrowserUserAgent,
    'Accept': 'application/json, text/plain, */*',
    'Referer': 'https://y.migu.cn/',
  };

  @override
  LyricSourceId get id => LyricSourceId.migu;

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
    final response = await _client
        .get(
          _searchUri.replace(
            queryParameters: {
              'text': query.keyword,
              'pageNo': '1',
              'pageSize': '$limit',
              'isCopyright': '1',
              'sort': '1',
              'searchSwitch': AppConstants.miguSearchSwitchJson,
            },
          ),
          headers: _apiHeaders,
        )
        .timeout(_timeout);
    final parsed = LyricSourceHelpers.decodeSearchJsonResponse(
      response,
      sourceLabel: 'Migu',
    );
    if (parsed.issue != null) {
      return (candidates: const <LyricCandidate>[], issue: parsed.issue);
    }
    final decoded = parsed.json;
    if (decoded == null) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final songResultData = decoded['songResultData'];
    final results = songResultData is Map<String, dynamic>
        ? songResultData['result']
        : null;
    if (results is! List) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }

    final candidates = <LyricCandidate>[];
    for (final item in results) {
      if (item is! Map<String, dynamic>) continue;
      final contentId = LyricSourceHelpers.nonEmptyString(item['contentId']);
      final copyrightId = LyricSourceHelpers.nonEmptyString(
        item['copyrightId'],
      );
      final recordId = contentId.isNotEmpty
          ? contentId
          : copyrightId.isNotEmpty
          ? copyrightId
          : LyricSourceHelpers.nonEmptyString(item['id']);
      final title = LyricSourceHelpers.firstNonEmptyString(
        item['name'],
        item['songName'],
      );
      if (recordId.isEmpty || title.isEmpty) continue;
      final cover = _extractCoverUrls(item);
      final lyricUrl = _resolveHttps(
        LyricSourceHelpers.firstNonEmptyString(
          item['lyricUrl'],
          item['lrcUrl'],
        ),
      );
      candidates.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: _artistNames(item),
          album: _albumName(item),
          durationMs: LyricSourceHelpers.parseDurationMs(
            item['duration'] ?? item['length'],
          ),
          extra: {
            if (lyricUrl.isNotEmpty) 'lyricUrl': lyricUrl,
            if (contentId.isNotEmpty) 'contentId': contentId,
            if (copyrightId.isNotEmpty) 'copyrightId': copyrightId,
            if (cover.primary.isNotEmpty) 'coverUrl': cover.primary,
            if (cover.fallback.isNotEmpty) 'coverFallbackUrl': cover.fallback,
          },
        ),
      );
      if (candidates.length >= limit) break;
    }
    return (candidates: candidates, issue: null);
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    var lyricUrl = _resolveHttps(
      LyricSourceHelpers.nonEmptyString(candidate.extra['lyricUrl']),
    );
    final contentId = LyricSourceHelpers.nonEmptyString(
      candidate.extra['contentId'],
    );
    final copyrightId = LyricSourceHelpers.nonEmptyString(
      candidate.extra['copyrightId'],
    );
    if (lyricUrl.isEmpty && contentId.isNotEmpty && copyrightId.isNotEmpty) {
      final response = await _client
          .get(
            _strategyUri.replace(
              queryParameters: {
                'scene': '',
                'netType': '01',
                'resourceType': '2',
                'copyrightId': copyrightId,
                'contentId': contentId,
                'toneFlag': 'PQ',
              },
            ),
            headers: _apiHeaders,
          )
          .timeout(_timeout);
      if (response.statusCode != 200) {
        if (response.statusCode == 404 || response.statusCode == 410) {
          return null;
        }
        throw LyricSourceHttpException(
          response.statusCode,
          'Migu listen strategy HTTP ${response.statusCode}',
          _strategyUri,
          response.headers['retry-after'],
        );
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(
          utf8.decode(response.bodyBytes, allowMalformed: true),
        );
      } on FormatException {
        return null;
      }
      if (decoded is! Map<String, dynamic>) return null;
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) return null;
      lyricUrl = _resolveHttps(
        LyricSourceHelpers.nonEmptyString(data['lrcUrl']),
      );
    }
    final uri = _trustedLyricUri(lyricUrl);
    if (uri == null) return null;
    final rawLyrics = await LyricSourceHelpers.fetchTrustedText(
      _client,
      uri,
      allowedHostSuffixes: const ['migu.cn'],
      headers: _lyricHeaders,
      timeout: _timeout,
      sourceLabel: 'Migu',
    );
    if (rawLyrics == null) return null;
    final document = LyricParser.parse(
      rawLyrics,
      formatHint: LyricFormat.lineLrc,
      source: id.name,
    );
    return document.isEmpty
        ? null
        : LyricSourceHelpers.enrichDocumentMetadata(document, candidate);
  }

  static Uri? _trustedLyricUri(String value) =>
      LyricSourceHelpers.trustedHttpUri(
        value,
        allowedHostSuffixes: const ['migu.cn'],
      );

  static String _resolveHttps(String value) =>
      LyricSourceHelpers.resolveHttpsUrl(
        value,
        baseUri: Uri.parse(AppConstants.miguResourceBaseUrl),
      );

  static ({String primary, String fallback}) _extractCoverUrls(
    Map<String, dynamic> item,
  ) {
    String? primary;
    String? fallback;
    String? thumbnail;
    final imgItems = item['imgItems'];
    if (imgItems is List) {
      for (final image in imgItems) {
        if (image is! Map<String, dynamic>) continue;
        final url = _resolveHttps(
          LyricSourceHelpers.nonEmptyString(image['img']),
        );
        if (url.isEmpty) continue;
        switch (LyricSourceHelpers.nonEmptyString(image['imgSizeType'])) {
          case '03':
            primary ??= url;
          case '02':
            fallback ??= url;
          case '01':
            thumbnail ??= url;
        }
      }
    }
    final img3 = _resolveHttps(LyricSourceHelpers.nonEmptyString(item['img3']));
    final img2 = _resolveHttps(LyricSourceHelpers.nonEmptyString(item['img2']));
    final img1 = _resolveHttps(LyricSourceHelpers.nonEmptyString(item['img1']));
    final candidates = <String>[
      ?primary,
      if (img3.isNotEmpty) img3,
      ?fallback,
      if (img2.isNotEmpty) img2,
      if (img1.isNotEmpty) img1,
      ?thumbnail,
    ];
    final resolvedPrimary = candidates.isEmpty ? '' : candidates.first;
    final resolvedFallback = candidates.firstWhere(
      (url) => url != resolvedPrimary,
      orElse: () => '',
    );
    return (primary: resolvedPrimary, fallback: resolvedFallback);
  }

  static List<String> _artistNames(Map<String, dynamic> item) {
    final seen = <String>{};
    return List<String>.unmodifiable([
      for (final name in [
        ...LyricSourceHelpers.extractArtistNames(item['singers']),
        ...LyricSourceHelpers.extractArtistNames(item['singerList']),
      ])
        if (seen.add(name)) name,
    ]);
  }

  static String _albumName(Map<String, dynamic> item) {
    for (final key in const ['albums', 'album']) {
      final value = item[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map<String, dynamic>) {
        final name = LyricSourceHelpers.firstNonEmptyString(
          value['name'],
          value['title'],
        );
        if (name.isNotEmpty) return name;
      }
      if (value is List) {
        for (final entry in value) {
          if (entry is Map<String, dynamic>) {
            final name = LyricSourceHelpers.firstNonEmptyString(
              entry['name'],
              entry['title'],
            );
            if (name.isNotEmpty) return name;
          }
        }
      }
    }
    return '';
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
