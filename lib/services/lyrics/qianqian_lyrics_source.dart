import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/md5_digest.dart';

/// Qianqian's public music search and track-link lyric endpoints.
class QianqianLyricsSource extends LyricsSource {
  QianqianLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _clock = clock ?? DateTime.now;

  static final Uri _searchUri = Uri.parse(AppConstants.qianqianSearchEndpoint);
  static final Uri _trackLinkUri = Uri.parse(
    AppConstants.qianqianTrackLinkEndpoint,
  );
  static const Map<String, String> _headers = {
    'User-Agent': AppConstants.desktopBrowserUserAgent,
    'Accept': 'application/json, text/plain, */*',
    'Referer': AppConstants.qianqianReferer,
    'from': 'web',
  };

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final DateTime Function() _clock;

  @override
  LyricSourceId get id => LyricSourceId.qianqian;

  static Map<String, String> signParams(
    Map<String, String> params, {
    required int timestampSec,
    String secret = AppConstants.qianqianSignSecret,
  }) {
    final copy = Map<String, String>.of(params)
      ..['timestamp'] = '$timestampSec';
    final keys = List.of(copy.keys)..sort();
    final joined = '${keys.map((key) => '$key=${copy[key]}').join('&')}$secret';
    copy['sign'] = md5Hex(joined);
    return copy;
  }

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
      queryParameters: signParams({
        'appid': AppConstants.qianqianAppId,
        'pageNo': '1',
        'pageSize': '$limit',
        'type': '1',
        'word': query.keyword,
      }, timestampSec: _clock().millisecondsSinceEpoch ~/ 1000),
    );
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(_timeout);
    final parsed = LyricSourceHelpers.decodeSearchJsonResponse(
      response,
      sourceLabel: 'Qianqian',
    );
    if (parsed.issue != null) {
      return (candidates: const <LyricCandidate>[], issue: parsed.issue);
    }
    final decoded = parsed.json;
    if (decoded == null) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final data = decoded['data'];
    final tracks = data is Map<String, dynamic> ? data['typeTrack'] : null;
    if (tracks is! List) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }

    final candidates = <LyricCandidate>[];
    for (final item in tracks) {
      if (item is! Map<String, dynamic>) continue;
      final tsid = LyricSourceHelpers.firstNonEmptyString(
        item['TSID'],
        item['assetId'],
      );
      final recordId = tsid.isNotEmpty
          ? tsid
          : LyricSourceHelpers.nonEmptyString(item['id']);
      final title = LyricSourceHelpers.nonEmptyString(item['title']);
      if (recordId.isEmpty || title.isEmpty) continue;
      final coverUrl = LyricSourceHelpers.resolveHttpsUrl(
        LyricSourceHelpers.nonEmptyString(item['pic']),
      );
      final lyricUrl = LyricSourceHelpers.resolveHttpsUrl(
        LyricSourceHelpers.nonEmptyString(item['lyric']),
      );
      candidates.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: LyricSourceHelpers.extractArtistNames(item['artist']),
          album: LyricSourceHelpers.nonEmptyString(item['albumTitle']),
          durationMs: LyricSourceHelpers.parseDurationMs(item['duration']),
          extra: {
            if (lyricUrl.isNotEmpty) 'lyricUrl': lyricUrl,
            if (tsid.isNotEmpty) 'tsid': tsid,
            if (coverUrl.isNotEmpty) 'coverUrl': coverUrl,
          },
        ),
      );
      if (candidates.length >= limit) break;
    }
    return (candidates: candidates, issue: null);
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    var lyricUrl = LyricSourceHelpers.nonEmptyString(
      candidate.extra['lyricUrl'],
    );
    final tsid = LyricSourceHelpers.nonEmptyString(candidate.extra['tsid']);
    if (lyricUrl.isEmpty && tsid.isNotEmpty) {
      try {
        final uri = _trackLinkUri.replace(
          queryParameters: signParams({
            'appid': AppConstants.qianqianAppId,
            'TSID': tsid,
          }, timestampSec: _clock().millisecondsSinceEpoch ~/ 1000),
        );
        final response = await _client
            .get(uri, headers: _headers)
            .timeout(_timeout);
        if (response.statusCode != 200) return null;
        final decoded = jsonDecode(
          utf8.decode(response.bodyBytes, allowMalformed: true),
        );
        if (decoded is! Map<String, dynamic>) return null;
        final data = decoded['data'];
        if (data is! Map<String, dynamic>) return null;
        lyricUrl = LyricSourceHelpers.resolveHttpsUrl(
          LyricSourceHelpers.nonEmptyString(data['lyric']),
        );
      } on Object {
        return null;
      }
    }
    final uri = LyricSourceHelpers.trustedHttpUri(
      lyricUrl,
      allowedHostSuffixes: AppConstants.qianqianLyricHostSuffixes,
    );
    if (uri == null) return null;
    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final document = LyricParser.parse(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        formatHint: LyricFormat.lineLrc,
        source: id.name,
      );
      return document.isEmpty
          ? null
          : LyricSourceHelpers.enrichDocumentMetadata(document, candidate);
    } on Object {
      return null;
    }
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
