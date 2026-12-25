import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// 网易云音乐在线歌词源（支持逐字 YRC、行级 LRC、翻译与罗马音）。
class NeteaseLyricsSource extends HttpLyricsSource {
  NeteaseLyricsSource({super.client, super.timeout});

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

  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final response = await client
        .post(
          _searchUri,
          headers: _headers,
          body: {'s': keyword, 'type': '1', 'limit': '$limit', 'offset': '0'},
        )
        .timeout(timeout);

    HttpSourceSupport.ensureOk(
      response,
      'NetEase search failed with status ${response.statusCode}',
      _searchUri,
    );

    final decoded = HttpSourceSupport.decodeJsonObject(response.bodyBytes);
    if (decoded == null) return const [];
    final code = decoded['code'];
    if (code is num && code != 200) {
      final msg = decoded['msg'] ?? decoded['message'];
      throw SourceHttpException(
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
    final response = await client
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
        .timeout(timeout);

    HttpSourceSupport.ensureOk(
      response,
      'NetEase lyric fetch failed with status ${response.statusCode}',
      _lyricUri,
    );

    final decoded = HttpSourceSupport.decodeJsonObject(response.bodyBytes);
    if (decoded == null) return null;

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

    final ytlrcRaw = useYrc ? _extractLyricField(decoded, 'ytlrc') : null;
    final yromalrcRaw = useYrc ? _extractLyricField(decoded, 'yromalrc') : null;
    final tlyricRaw = ytlrcRaw == null
        ? _extractLyricField(decoded, 'tlyric')
        : null;
    final romalrcRaw = yromalrcRaw == null
        ? _extractLyricField(decoded, 'romalrc')
        : null;

    LyricDocument? parseAux(String? raw) => raw != null
        ? LyricParser.parse(raw, splitInlineTranslation: false)
        : null;

    var merged = originalDoc;
    if (ytlrcRaw != null || yromalrcRaw != null) {
      merged = LyricParser.mergeTracks(
        original: merged,
        translation: parseAux(ytlrcRaw),
        romanization: parseAux(yromalrcRaw),
      );
    }
    if (tlyricRaw != null || romalrcRaw != null) {
      final lrcRef = useYrc && lrcText != null
          ? LyricParser.parse(
              lrcText,
              source: 'netease',
              splitInlineTranslation: false,
            )
          : null;
      merged = LyricParser.mergeTracks(
        original: merged,
        translation: parseAux(tlyricRaw),
        romanization: parseAux(romalrcRaw),
        referenceOriginal: lrcRef,
      );
    }

    return LyricSourceHelpers.enrichDocumentMetadata(
      merged,
      candidate,
      source: 'netease',
    );
  }

  static String? _extractLyricField(Map<String, dynamic> json, String key) {
    final container = json[key];
    if (container is! Map<String, dynamic>) return null;
    final lyric = container['lyric'];
    if (lyric is! String || lyric.trim().isEmpty) return null;
    return lyric;
  }
}
