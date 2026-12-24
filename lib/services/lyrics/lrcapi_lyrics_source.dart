import 'dart:convert';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// HisAtri/LrcApi (`https://api.lrc.cx`) community open-source lyric & cover
/// API source (no API key required; default disabled to respect public rate
/// limits).
class LrcApiLyricsSource extends HttpLyricsSource {
  LrcApiLyricsSource({super.client, super.timeout});

  static const Map<String, String> _headers = {
    'User-Agent': AppConstants.appUserAgent,
    'Accept': 'application/json',
  };
  static final RegExp _artistSplit = RegExp(r'\s*[/、;,]\s*');
  static final RegExp _ttmlWordSpan = RegExp(
    r'<\s*span\b[^>]*\bbegin\s*=',
    caseSensitive: false,
  );
  static final RegExp _plainTextPrefix = RegExp(
    r'^\s*\[!text\]\s*',
    caseSensitive: false,
  );

  @override
  LyricSourceId get id => LyricSourceId.lrcapi;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (limit <= 0) return const [];
    final title = query.title.trim().isNotEmpty
        ? query.title.trim()
        : query.keyword;
    if (title.isEmpty) return const [];

    final artist = query.artists
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .join(' ');
    final album = query.album.trim();
    final params = <String, String>{
      'title': title,
      if (artist.isNotEmpty) 'artist': artist,
      if (album.isNotEmpty) 'album': album,
    };

    final uri = Uri.parse(
      AppConstants.lrcApiJsonEndpoint,
    ).replace(queryParameters: params);
    final response = await client.get(uri, headers: _headers).timeout(timeout);

    HttpSourceSupport.ensureOk(
      response,
      'LrcApi search failed with status ${response.statusCode}',
      uri,
    );

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! List) return const [];

    final candidates = <LyricCandidate>[];
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      final itemTitle = _nonEmpty(item['title']);
      if (itemTitle == null) continue;

      final lrcTtml = _nonEmpty(item['lrc_ttml']);
      final lrc = _nonEmpty(item['lrc']) ?? _nonEmpty(item['lyrics']);
      if (lrcTtml == null && lrc == null) continue;

      final recordId =
          _stringifyId(item['id']) ??
          _stringifyId(item['object_id']) ??
          _stringifyId(item['hash']);
      if (recordId == null) continue;

      final artists = _parseArtists(item);
      final itemAlbum = _nonEmpty(item['album']) ?? '';
      final rawDuration = item['duration'];
      final durationMs = rawDuration is num && rawDuration > 0
          ? (rawDuration * 1000).round()
          : null;

      var coverUrl = _normalizeCoverUrl(item['cover']);
      final formattedCover = _buildFormattedCoverUrl(item['cover_format']);
      var coverFallbackUrl = '';
      if (coverUrl.isEmpty && formattedCover.isNotEmpty) {
        coverUrl = formattedCover;
      } else if (formattedCover.isNotEmpty && formattedCover != coverUrl) {
        coverFallbackUrl = formattedCover;
      }

      final extra = <String, String>{
        'lrcTtml': ?lrcTtml,
        'lrc': ?lrc,
        if (coverUrl.isNotEmpty) 'coverUrl': coverUrl,
        if (coverFallbackUrl.isNotEmpty) 'coverFallbackUrl': coverFallbackUrl,
      };

      candidates.add(
        LyricCandidate(
          sourceId: LyricSourceId.lrcapi,
          id: recordId,
          title: itemTitle,
          artists: List<String>.unmodifiable(artists),
          album: itemAlbum,
          durationMs: durationMs,
          hasVerbatimHint: lrcTtml != null && _hasTimedTtml(lrcTtml),
          extra: Map<String, String>.unmodifiable(extra),
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final ttml = _nonEmpty(candidate.extra['lrcTtml']);
    if (ttml != null) {
      final doc = LyricParser.parse(
        ttml,
        formatHint: LyricFormat.ttml,
        source: id.name,
      );
      if (doc.isNotEmpty) {
        return LyricSourceHelpers.enrichDocumentMetadata(
          doc,
          candidate,
          source: id.name,
        );
      }
    }

    final lrc = _nonEmpty(candidate.extra['lrc']);
    if (lrc != null) {
      final cleaned = lrc.replaceFirst(_plainTextPrefix, '');
      final doc = LyricParser.parse(cleaned, source: id.name);
      if (doc.isNotEmpty) {
        return LyricSourceHelpers.enrichDocumentMetadata(
          doc,
          candidate,
          source: id.name,
        );
      }
    }
    return null;
  }

  static bool _hasTimedTtml(String ttml) {
    if (ttml.contains('itunes:timing="None"')) return false;
    return _ttmlWordSpan.hasMatch(ttml);
  }

  static List<String> _parseArtists(Map<String, dynamic> item) {
    final rawArtist = _nonEmpty(item['artist']);
    if (rawArtist != null) {
      return rawArtist
          .split(_artistSplit)
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    final rawArtists = item['artists'];
    if (rawArtists is List) {
      return rawArtists
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [];
  }

  static String? _nonEmpty(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _stringifyId(Object? value) {
    if (value == null) return null;
    final trimmed = '$value'.trim();
    return trimmed.isEmpty ? null : trimmed;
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

  static String _buildFormattedCoverUrl(Object? raw) {
    final normalized = _normalizeCoverUrl(raw);
    if (normalized.isEmpty) return '';
    if (!normalized.contains('{w}') || !normalized.contains('{h}')) return '';
    return normalized.replaceAll('{w}', '600').replaceAll('{h}', '600');
  }
}
