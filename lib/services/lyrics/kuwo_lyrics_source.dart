import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/kuwo_lrcx_decryptor.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

class KuwoLyricsSource extends LyricsSource {
  KuwoLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  static final Uri _searchUri = Uri.parse(AppConstants.kuwoSearchEndpoint);
  static final RegExp _artistSplit = RegExp(r'\s*(?:&|、|/)\s*');

  @override
  LyricSourceId get id => LyricSourceId.kuwo;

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
    if (query.keyword.isEmpty || limit <= 0) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final response = await _client
        .get(
          _searchUri.replace(
            queryParameters: {
              'client': 'kt',
              'all': query.keyword,
              'pn': '0',
              'rn': '$limit',
              'uid': '794762570',
              'ver': 'kwplayer_ar_9.2.2.1',
              'vipver': '1',
              'show_copyright_off': '1',
              'newver': '1',
              'ft': 'music',
              'cluster': '0',
              'strategy': '2012',
              'encoding': 'utf8',
              'rformat': 'json',
              'vermerge': '1',
              'mobi': '1',
              'issubtitle': '1',
            },
          ),
          headers: {'User-Agent': AppConstants.kuwoUserAgent},
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      return (
        candidates: const <LyricCandidate>[],
        issue: LyricSourceIssue(
          state: LyricSourceHealthState.httpError,
          statusCode: response.statusCode,
          message: 'Kuwo search HTTP ${response.statusCode}',
          retryAfterHeader: response.headers['retry-after'],
        ),
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return (
        candidates: const <LyricCandidate>[],
        issue: const LyricSourceIssue(
          state: LyricSourceHealthState.parseError,
          message: 'Kuwo search returned invalid JSON',
        ),
      );
    }
    if (decoded is! Map<String, dynamic> || decoded['abslist'] is! List) {
      return (candidates: const <LyricCandidate>[], issue: null);
    }
    final results = <LyricCandidate>[];
    for (final item in decoded['abslist'] as List) {
      if (item is! Map<String, dynamic>) continue;
      final rid = _unescape(_string(item['MUSICRID'])).isNotEmpty
          ? _unescape(_string(item['MUSICRID']))
          : _unescape(_string(item['DC_TARGETID']));
      final recordId = rid.replaceFirst(RegExp(r'^MUSIC_'), '');
      final title = _unescape(_string(item['SONGNAME']));
      if (recordId.isEmpty || title.isEmpty) continue;
      final cover = _extractCoverUrls(item);
      results.add(
        LyricCandidate(
          sourceId: id,
          id: recordId,
          title: title,
          artists: _unescape(_string(item['ARTIST']))
              .split(_artistSplit)
              .map((artist) => artist.trim())
              .where((artist) => artist.isNotEmpty)
              .toList(),
          album: _unescape(_string(item['ALBUM'])),
          durationMs: _durationMs(item['DURATION']),
          hasVerbatimHint: true,
          extra: {
            'rid': rid,
            if (cover.primary.isNotEmpty) 'coverUrl': cover.primary,
            if (cover.fallback.isNotEmpty) 'coverFallbackUrl': cover.fallback,
          },
        ),
      );
      if (results.length >= limit) break;
    }
    return (candidates: results, issue: null);
  }

  static ({String primary, String fallback}) _extractCoverUrls(
    Map<String, dynamic> item,
  ) {
    final short = _unescape(_string(item['web_albumpic_short']));
    if (short.isNotEmpty) {
      if (short.startsWith('http://') || short.startsWith('https://')) {
        return (primary: _upgradeHttps(short), fallback: '');
      }
      final cleaned = short.startsWith('/') ? short.substring(1) : short;
      final base = 'https://img4.kuwo.cn/star/albumcover/';
      if (cleaned.startsWith('120/')) {
        return (
          primary: '${base}500/${cleaned.substring(4)}',
          fallback: '$base$cleaned',
        );
      }
      return (primary: '$base$cleaned', fallback: '');
    }
    final mvPic = _unescape(_string(item['hts_MVPIC']));
    if (mvPic.startsWith('http://') || mvPic.startsWith('https://')) {
      return (primary: _upgradeHttps(mvPic), fallback: '');
    }
    return (primary: '', fallback: '');
  }

  static String _upgradeHttps(String url) {
    if (url.startsWith('http://')) {
      return 'https://${url.substring(7)}';
    }
    return url;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final rid = (candidate.extra['rid'] ?? candidate.id).trim();
    if (rid.isEmpty) return null;
    Object? retryableError;
    StackTrace? retryableStack;
    for (final isLrcx in [true, false]) {
      final uri = Uri.parse(
        '${AppConstants.kuwoNewLyricEndpoint}?'
        '${KuwoLrcxDecryptor.buildNewLyricParams(rid, isLrcx: isLrcx)}',
      );
      try {
        final response = await _client
            .get(uri, headers: {'User-Agent': AppConstants.kuwoUserAgent})
            .timeout(_timeout);
        if (response.statusCode != 200) {
          if (response.statusCode == 408 ||
              response.statusCode == 429 ||
              response.statusCode >= 500) {
            retryableError = LyricSourceHttpException(
              response.statusCode,
              'Kuwo lyric fetch HTTP ${response.statusCode}',
              uri,
              response.headers['retry-after'],
            );
            retryableStack = StackTrace.current;
          }
          continue;
        }
        final decrypted = KuwoLrcxDecryptor.decryptResponseBytes(
          response.bodyBytes,
          expectLrcx: isLrcx,
        );
        final document = KuwoLrcxDecryptor.parseLrcx(
          decrypted.text,
          source: id.name,
        );
        if (document.isNotEmpty) {
          return document.copyWith(
            metadata: document.metadata.copyWith(
              title: document.metadata.title ?? candidate.title,
              artist:
                  document.metadata.artist ??
                  (candidate.artists.isEmpty
                      ? null
                      : candidate.artists.join(' / ')),
              album:
                  document.metadata.album ??
                  (candidate.album.isEmpty ? null : candidate.album),
            ),
          );
        }
      } on TimeoutException catch (error, stack) {
        retryableError = error;
        retryableStack = stack;
      } on IOException catch (error, stack) {
        retryableError = error;
        retryableStack = stack;
      } on http.ClientException catch (error, stack) {
        retryableError = error;
        retryableStack = stack;
      } on Object {
        // A failed LRCX request gets exactly one plain LRC fallback.
      }
    }
    if (retryableError != null) {
      Error.throwWithStackTrace(retryableError, retryableStack!);
    }
    return null;
  }

  static int? _durationMs(Object? value) {
    final num? seconds = switch (value) {
      num value => value,
      String value => num.tryParse(value.trim()),
      _ => null,
    };
    return seconds != null && seconds > 0 ? (seconds * 1000).round() : null;
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String _unescape(String value) => value
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
