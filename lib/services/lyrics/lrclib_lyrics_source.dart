import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// LRCLIB 开放社区歌词源（免登录、欧美与国际曲库稳定兜底）。
class LrclibLyricsSource extends LyricsSource {
  LrclibLyricsSource({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  static const Map<String, String> _headers = {
    'User-Agent': AppConstants.lrclibUserAgent,
    'Accept': 'application/json',
  };
  static final RegExp _artistSplit = RegExp(r'\s*[/、;]\s*');

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  @override
  LyricSourceId get id => LyricSourceId.lrclib;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final uri = Uri.https('lrclib.net', '/api/search', {'q': keyword});
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw LyricSourceHttpException(
        response.statusCode,
        'LRCLIB search failed with status ${response.statusCode}',
        uri,
        response.headers['retry-after'],
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      if (item['instrumental'] == true) continue;
      final rawSynced = item['syncedLyrics'];
      final rawPlain = item['plainLyrics'];
      final synced = rawSynced is String ? rawSynced.trim() : '';
      final plain = rawPlain is String ? rawPlain.trim() : '';
      if (synced.isEmpty && plain.isEmpty) continue;

      final recordId = item['id'];
      final rawTitle = item['trackName'] ?? item['name'];
      final title = rawTitle is String ? rawTitle.trim() : '';
      if (recordId == null || title.isEmpty) continue;

      final rawArtist = item['artistName'];
      final artistName = rawArtist is String ? rawArtist.trim() : '';
      final artists = artistName.isEmpty
          ? const <String>[]
          : artistName
                .split(_artistSplit)
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
      final rawAlbum = item['albumName'];
      final album = rawAlbum is String ? rawAlbum.trim() : '';
      final durationSec = item['duration'];
      final durationMs = durationSec is num && durationSec > 0
          ? (durationSec * 1000).round()
          : null;

      final extra = <String, String>{};
      if (synced.isNotEmpty) extra['syncedLyrics'] = synced;
      if (plain.isNotEmpty) extra['plainLyrics'] = plain;

      candidates.add(
        LyricCandidate(
          sourceId: LyricSourceId.lrclib,
          id: '$recordId',
          title: title,
          artists: List<String>.unmodifiable(artists),
          album: album,
          durationMs: durationMs,
          hasVerbatimHint: item['hasWordSync'] == true,
          extra: Map<String, String>.unmodifiable(extra),
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    var raw =
        _nonEmpty(candidate.extra['syncedLyrics']) ??
        _nonEmpty(candidate.extra['plainLyrics']);

    if (raw == null) {
      final uri = Uri(
        scheme: 'https',
        host: 'lrclib.net',
        pathSegments: ['api', 'get', candidate.id],
      );
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(_timeout);
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw LyricSourceHttpException(
          response.statusCode,
          'LRCLIB get failed with status ${response.statusCode}',
          uri,
          response.headers['retry-after'],
        );
      }
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['instrumental'] == true) return null;
      final rawSynced = decoded['syncedLyrics'];
      final rawPlain = decoded['plainLyrics'];
      raw =
          _nonEmpty(rawSynced is String ? rawSynced : null) ??
          _nonEmpty(rawPlain is String ? rawPlain : null);
    }

    if (raw == null) return null;
    final parsed = LyricParser.parse(raw, source: 'lrclib');
    if (parsed.isEmpty) return null;

    return parsed.copyWith(
      metadata: parsed.metadata.copyWith(
        title: parsed.metadata.title ?? candidate.title,
        artist:
            parsed.metadata.artist ??
            (candidate.artists.isEmpty ? null : candidate.artists.join(' / ')),
        album:
            parsed.metadata.album ??
            (candidate.album.isEmpty ? null : candidate.album),
        source: 'lrclib',
      ),
    );
  }

  static String? _nonEmpty(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
