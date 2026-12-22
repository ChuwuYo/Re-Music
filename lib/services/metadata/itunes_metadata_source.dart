import 'package:bragimint/constants.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Single-track metadata search backed by the iTunes Search API.
class ItunesMetadataSource extends HttpMetadataSource {
  ItunesMetadataSource({super.client, super.timeout});

  static final RegExp _artworkSize = RegExp(r'\d+x\d+(?=bb[.-])');

  @override
  MetadataSourceId get id => MetadataSourceId.itunes;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final uri = Uri.parse(AppConstants.itunesSearchEndpoint).replace(
      queryParameters: {
        'term': keyword,
        'media': 'music',
        'entity': 'song',
        'limit': '$limit',
      },
    );
    final response = await client.get(uri).timeout(timeout);
    HttpSourceSupport.ensureOk(
      response,
      'iTunes search failed with status ${response.statusCode}',
      uri,
    );

    final decoded = HttpSourceSupport.decodeJsonObject(response.bodyBytes);
    if (decoded == null) return const [];
    final results = decoded['results'];
    if (results is! List) return const [];

    final candidates = <MetadataCandidate>[];
    for (final item in results) {
      if (item is! Map<String, dynamic>) continue;
      final trackId = item['trackId'];
      if (trackId is! int && trackId is! String) continue;
      final title = _nonEmpty(item['trackName']);
      if (title == null) continue;

      final rawArtist = _nonEmpty(item['artistName']);
      final artists = rawArtist == null ? const <String>[] : [rawArtist];
      final duration = item['trackTimeMillis'];
      final originalCover = _toHttps(
        _nonEmpty(item['artworkUrl100']) ?? _nonEmpty(item['artworkUrl60']),
      );
      final coverUrl = originalCover?.replaceAll(_artworkSize, '600x600');
      final fallbackUrl = originalCover != null && originalCover != coverUrl
          ? originalCover
          : null;

      candidates.add(
        MetadataCandidate(
          sourceId: id,
          id: '$trackId',
          title: title,
          artists: List<String>.unmodifiable(artists),
          album: _nonEmpty(item['collectionName']) ?? '',
          durationMs: duration is num && duration > 0 ? duration.round() : null,
          coverUrl: coverUrl,
          coverFallbackUrl: fallbackUrl,
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  static String? _nonEmpty(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _toHttps(String? value) {
    if (value == null) return null;
    if (value.startsWith('http://')) {
      return 'https://${value.substring(7)}';
    }
    return value.startsWith('https://') ? value : null;
  }
}
