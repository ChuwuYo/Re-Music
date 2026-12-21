import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/qrc_decryptor.dart';

/// QQ 音乐在线歌词源（支持逐字 QRC 3DES 解密、行级 LRC、翻译与罗马音）。
class QqMusicLyricsSource extends LyricsSource {
  QqMusicLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  static final Uri _musicuUri = Uri.parse(
    'https://u.y.qq.com/cgi-bin/musicu.fcg',
  );
  static final Uri _lyricDownloadUri = Uri.parse(
    'https://c.y.qq.com/qqmusic/fcgi-bin/lyric_download.fcg',
  );
  static final RegExp _artistSplit = RegExp(r'\s*[/／、]\s*');
  static final RegExp _cdataWrap = RegExp(r'^<!\[CDATA\[([\s\S]*)\]\]>$');
  static final RegExp _albumMidPattern = RegExp(r'^[A-Za-z0-9]+$');

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  @override
  LyricSourceId get id => LyricSourceId.qq;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final deadline = DateTime.now().add(_timeout);
    final primaryTimeoutMs = (_timeout.inMilliseconds * 0.6).round().clamp(
      1,
      _timeout.inMilliseconds > 0 ? _timeout.inMilliseconds : 1,
    );
    final primaryTimeout = Duration(milliseconds: primaryTimeoutMs);

    Object? primaryError;
    StackTrace? primaryStack;
    try {
      final primary = await _searchMusicu(
        keyword,
        limit,
        timeout: primaryTimeout,
      );
      if (primary.isNotEmpty) return primary;
    } on Object catch (error, stack) {
      // 主接口受限或异常时回退至 smartbox 搜索，若回退无结果则保留主接口错误
      primaryError = error;
      primaryStack = stack;
    }

    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      if (primaryError != null) {
        Error.throwWithStackTrace(primaryError, primaryStack!);
      }
      throw TimeoutException('QQ Music search timed out', _timeout);
    }
    final fallback = await _searchSmartbox(keyword, limit, timeout: remaining);
    if (fallback.isNotEmpty) return fallback;
    if (primaryError != null) {
      Error.throwWithStackTrace(primaryError, primaryStack!);
    }
    return const [];
  }

  Future<List<LyricCandidate>> _searchMusicu(
    String keyword,
    int limit, {
    required Duration timeout,
  }) async {
    final payload = jsonEncode({
      'comm': {
        'ct': 20,
        'cv': 1859,
        'uin': '0',
        'format': 'json',
        'platform': 'yqq',
      },
      'req_1': {
        'method': 'DoSearchForQQMusicDesktop',
        'module': 'music.search.SearchCgiService',
        'param': {
          'num_per_page': limit,
          'page_num': 1,
          'query': keyword,
          'search_type': 0,
        },
      },
    });

    final response = await _client
        .post(
          _musicuUri,
          headers: const {
            'Referer': 'https://c.y.qq.com/',
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: utf8.encode(payload),
        )
        .timeout(timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'QQ Music musicu search failed with status ${response.statusCode}',
        _musicuUri,
        response.headers['retry-after'],
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return const [];
    }
    if (decoded is! Map<String, dynamic>) return const [];
    final req1 = decoded['req_1'];
    if (req1 is! Map<String, dynamic> || req1['code'] != 0) return const [];
    final data = req1['data'];
    if (data is! Map<String, dynamic>) return const [];
    final body = data['body'];
    if (body is! Map<String, dynamic>) return const [];

    final songList =
        (body['song'] is Map<String, dynamic>
            ? (body['song'] as Map<String, dynamic>)['list']
            : null) ??
        body['item_song'];
    if (songList is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in songList) {
      if (item is! Map<String, dynamic>) continue;
      final songId = item['id'];
      final rawTitle = item['name'] ?? item['title'];
      final title = rawTitle is String ? rawTitle : '';
      if (songId == null || title.trim().isEmpty) continue;

      final artists = <String>[];
      final singers = item['singer'];
      if (singers is List) {
        for (final singer in singers) {
          if (singer is Map<String, dynamic>) {
            final rawName = singer['name'];
            final name = rawName is String ? rawName.trim() : '';
            if (name.isNotEmpty) artists.add(name);
          }
        }
      }

      final rawAlbum = item['album'];
      final albumName = rawAlbum is Map<String, dynamic>
          ? (rawAlbum['name'] ?? rawAlbum['title'])
          : null;
      final album = albumName is String ? albumName.trim() : '';
      final rawAlbumPmid = rawAlbum is Map<String, dynamic>
          ? rawAlbum['pmid']
          : null;
      final rawAlbumMid = rawAlbum is Map<String, dynamic>
          ? rawAlbum['mid']
          : null;
      final albumPmid = rawAlbumPmid is String ? rawAlbumPmid.trim() : '';
      final albumMid = rawAlbumMid is String ? rawAlbumMid.trim() : '';
      final photoId =
          albumPmid.isNotEmpty && _albumMidPattern.hasMatch(albumPmid)
          ? albumPmid
          : (albumMid.isNotEmpty && _albumMidPattern.hasMatch(albumMid)
                ? albumMid
                : '');
      final coverUrl = photoId.isNotEmpty
          ? 'https://y.gtimg.cn/music/photo_new/T002R800x800M000$photoId.jpg'
          : '';
      final coverFallbackUrl = photoId.isNotEmpty
          ? 'https://y.gtimg.cn/music/photo_new/T002R500x500M000$photoId.jpg'
          : '';
      final interval = item['interval'];
      final durationMs = interval is num && interval > 0
          ? (interval * 1000).round()
          : null;
      final rawMid = item['mid'];
      final mid = rawMid is String ? rawMid.trim() : '';
      final extra = <String, String>{
        if (mid.isNotEmpty) 'mid': mid,
        if (coverUrl.isNotEmpty) 'coverUrl': coverUrl,
        if (coverFallbackUrl.isNotEmpty) 'coverFallbackUrl': coverFallbackUrl,
      };

      candidates.add(
        LyricCandidate(
          sourceId: LyricSourceId.qq,
          id: '$songId',
          title: title.trim(),
          artists: List<String>.unmodifiable(artists),
          album: album,
          durationMs: durationMs,
          hasVerbatimHint: true,
          extra: extra.isEmpty ? const {} : extra,
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  Future<List<LyricCandidate>> _searchSmartbox(
    String keyword,
    int limit, {
    required Duration timeout,
  }) async {
    final uri = Uri.https('c.y.qq.com', '/splcloud/fcgi-bin/smartbox_new.fcg', {
      'key': keyword,
      'format': 'json',
    });
    final response = await _client
        .get(uri, headers: const {'Referer': 'https://y.qq.com/'})
        .timeout(timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'QQ Music smartbox search failed with status ${response.statusCode}',
        uri,
        response.headers['retry-after'],
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return const [];
    }
    if (decoded is! Map<String, dynamic>) return const [];
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) return const [];
    final song = data['song'];
    if (song is! Map<String, dynamic>) return const [];
    final items = song['itemlist'];
    if (items is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in items) {
      if (item is! Map<String, dynamic>) continue;
      final songId = item['id'];
      final rawTitle = item['name'];
      final title = rawTitle is String ? rawTitle : '';
      if (songId == null || title.trim().isEmpty) continue;

      final rawSinger = item['singer'];
      final singerText = rawSinger is String ? rawSinger.trim() : '';
      final artists = singerText.isEmpty
          ? const <String>[]
          : singerText
                .split(_artistSplit)
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
      final rawMid = item['mid'];
      final mid = rawMid is String ? rawMid.trim() : '';

      candidates.add(
        LyricCandidate(
          sourceId: LyricSourceId.qq,
          id: '$songId',
          title: title.trim(),
          artists: List<String>.unmodifiable(artists),
          hasVerbatimHint: true,
          extra: mid.isEmpty ? const {} : {'mid': mid},
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final response = await _client
        .post(
          _lyricDownloadUri,
          headers: const {'Referer': 'https://c.y.qq.com/'},
          body: {
            'version': '15',
            'miniversion': '82',
            'lrctype': '4',
            'musicid': candidate.id,
          },
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'QQ Music lyric fetch failed with status ${response.statusCode}',
        _lyricDownloadUri,
        response.headers['retry-after'],
      );
    }

    final rawXml = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .replaceAll('<!--', '')
        .replaceAll('-->', '');

    final origText = _decodeTagPayload(rawXml, 'content');
    if (origText == null) return null;

    final origDoc = LyricParser.parse(origText, source: 'qq');
    if (origDoc.isEmpty) return null;

    final transText = _decodeTagPayload(rawXml, 'contentts');
    final romaText = _decodeTagPayload(rawXml, 'contentroma');

    final transDoc = transText != null
        ? LyricParser.parse(transText, splitInlineTranslation: false)
        : null;
    final romaDoc = romaText != null
        ? LyricParser.parse(romaText, splitInlineTranslation: false)
        : null;

    final merged = LyricParser.mergeTracks(
      original: origDoc,
      translation: transDoc,
      romanization: romaDoc,
    );

    return merged.copyWith(
      metadata: merged.metadata.copyWith(
        title: merged.metadata.title ?? candidate.title,
        artist:
            merged.metadata.artist ??
            (candidate.artists.isEmpty ? null : candidate.artists.join(' / ')),
        album:
            merged.metadata.album ??
            (candidate.album.isEmpty ? null : candidate.album),
        source: 'qq',
      ),
    );
  }

  static String? _decodeTagPayload(String xml, String tagName) {
    final pattern = RegExp(
      '<$tagName\\b[^>]*>([\\s\\S]*?)</$tagName>',
      caseSensitive: false,
    );
    final match = pattern.firstMatch(xml);
    if (match == null) return null;
    var inner = match.group(1)!.trim();
    final cdata = _cdataWrap.firstMatch(inner);
    if (cdata != null) {
      inner = cdata.group(1)!.trim();
    }
    if (inner.isEmpty) return null;
    if (QrcDecryptor.isHex(inner)) {
      try {
        return QrcDecryptor.decryptHex(inner);
      } on FormatException {
        return null;
      }
    }
    return inner;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
