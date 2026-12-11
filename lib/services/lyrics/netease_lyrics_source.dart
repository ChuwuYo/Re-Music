import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// 网易云音乐在线歌词源（支持逐字 YRC、行级 LRC、翻译与罗马音）。
class NeteaseLyricsSource extends LyricsSource {
  NeteaseLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  static final Uri _searchUri = Uri.parse(
    'https://music.163.com/api/cloudsearch/pc',
  );
  static final Uri _lyricUri = Uri.parse(
    'https://music.163.com/api/song/lyric/v1',
  );
  static const Map<String, String> _headers = {
    'Referer': 'https://music.163.com/',
    'Accept': 'application/json',
  };

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final response = await _client
        .post(
          _searchUri,
          headers: _headers,
          body: {'s': keyword, 'type': '1', 'limit': '$limit', 'offset': '0'},
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'NetEase search failed with status ${response.statusCode}',
        _searchUri,
        response.headers['retry-after'],
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) return const [];
    final code = decoded['code'];
    if (code is num && code != 200) {
      final msg = decoded['msg'] ?? decoded['message'];
      throw LyricSourceHttpException(
        code.toInt(),
        msg is String && msg.trim().isNotEmpty
            ? 'NetEase search API error $code: ${msg.trim()}'
            : 'NetEase search API error $code',
        _searchUri,
        response.headers['retry-after'],
      );
    }
    final result = decoded['result'];
    if (result is! Map<String, dynamic>) return const [];
    final songs = result['songs'];
    if (songs is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in songs) {
      if (item is! Map<String, dynamic>) continue;
      final songId = item['id'];
      final rawTitle = item['name'];
      final title = rawTitle is String ? rawTitle : '';
      if (songId == null || title.trim().isEmpty) continue;

      final rawArtists = item['ar'] ?? item['artists'];
      final artists = <String>[];
      if (rawArtists is List) {
        for (final artist in rawArtists) {
          if (artist is Map<String, dynamic>) {
            final rawName = artist['name'];
            final name = rawName is String ? rawName.trim() : '';
            if (name.isNotEmpty) artists.add(name);
          }
        }
      }

      final rawAlbum = item['al'] ?? item['album'];
      final albumName = rawAlbum is Map<String, dynamic>
          ? rawAlbum['name']
          : null;
      final album = albumName is String ? albumName.trim() : '';
      final rawPicUrl = rawAlbum is Map<String, dynamic>
          ? rawAlbum['picUrl']
          : null;
      final rawCoverUrl = _normalizeCoverUrl(rawPicUrl);
      final coverUrl = rawCoverUrl.isNotEmpty && !rawCoverUrl.contains('?')
          ? '$rawCoverUrl?param=800y800'
          : rawCoverUrl;
      final durationNum = item['dt'] ?? item['duration'];
      final durationMs = durationNum is num ? durationNum.round() : null;

      candidates.add(
        LyricCandidate(
          sourceId: LyricSourceId.netease,
          id: '$songId',
          title: title.trim(),
          artists: List<String>.unmodifiable(artists),
          album: album,
          durationMs: durationMs,
          hasVerbatimHint: true,
          extra: {
            if (coverUrl.isNotEmpty) 'coverUrl': coverUrl,
            if (rawCoverUrl.isNotEmpty && rawCoverUrl != coverUrl)
              'coverFallbackUrl': rawCoverUrl,
          },
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  static String _normalizeCoverUrl(Object? raw) {
    if (raw is! String) return '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://')) {
      return 'https://${trimmed.substring(7)}';
    }
    return trimmed.startsWith('https://') ? trimmed : '';
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final response = await _client
        .post(
          _lyricUri,
          headers: _headers,
          body: {
            'id': candidate.id,
            'cp': 'false',
            'tv': '0',
            'lv': '0',
            'rv': '0',
            'kv': '0',
            'yv': '0',
            'ytv': '0',
            'yrv': '0',
          },
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'NetEase lyric fetch failed with status ${response.statusCode}',
        _lyricUri,
        response.headers['retry-after'],
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) return null;

    final yrcText = _extractLyricField(decoded, 'yrc');
    final lrcText = _extractLyricField(decoded, 'lrc');

    var useYrc = false;
    LyricDocument? originalDoc;
    if (yrcText != null) {
      final parsedYrc = LyricParser.parse(
        yrcText,
        formatHint: LyricFormat.yrc,
        source: 'netease',
      );
      if (parsedYrc.isNotEmpty) {
        originalDoc = parsedYrc;
        useYrc = true;
      }
    }
    if (originalDoc == null && lrcText != null) {
      originalDoc = LyricParser.parse(lrcText, source: 'netease');
    }

    if (originalDoc == null || originalDoc.isEmpty) return null;

    final transRaw =
        (useYrc ? _extractLyricField(decoded, 'ytlrc') : null) ??
        _extractLyricField(decoded, 'tlyric');
    final romaRaw =
        (useYrc ? _extractLyricField(decoded, 'yromalrc') : null) ??
        _extractLyricField(decoded, 'romalrc');

    final transDoc = transRaw != null
        ? LyricParser.parse(transRaw, splitInlineTranslation: false)
        : null;
    final romaDoc = romaRaw != null
        ? LyricParser.parse(romaRaw, splitInlineTranslation: false)
        : null;

    final merged = LyricParser.mergeTracks(
      original: originalDoc,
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
        source: 'netease',
      ),
    );
  }

  static String? _extractLyricField(Map<String, dynamic> json, String key) {
    final container = json[key];
    if (container is! Map<String, dynamic>) return null;
    final lyric = container['lyric'];
    if (lyric is! String || lyric.trim().isEmpty) return null;
    return lyric;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
