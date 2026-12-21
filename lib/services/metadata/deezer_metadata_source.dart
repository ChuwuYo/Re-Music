import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Single-track metadata search backed by the Deezer Search API.
class DeezerMetadataSource extends MetadataSource {
  DeezerMetadataSource({
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;

  @override
  MetadataSourceId get id => MetadataSourceId.deezer;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final uri = Uri.parse(
      AppConstants.deezerSearchEndpoint,
    ).replace(queryParameters: {'q': keyword, 'limit': '$limit'});
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw MetadataSourceHttpException(
        response.statusCode,
        'Deezer search failed with status ${response.statusCode}',
        uri,
        response.headers['retry-after'],
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) return const [];
    final error = decoded['error'];
    if (error != null) {
      final isQuotaError =
          error is Map<String, dynamic> &&
          (error['code'] == 4 || error['type'] == 'QuotaException');
      throw MetadataSourceHttpException(
        isQuotaError ? 429 : response.statusCode,
        'Deezer API error: $error',
        uri,
        response.headers['retry-after'],
      );
    }
    final data = decoded['data'];
    if (data is! List) return const [];

    final candidates = <MetadataCandidate>[];
    for (final item in data) {
      if (item is! Map<String, dynamic>) continue;
      final trackId = item['id'];
      if (trackId is! int && trackId is! String) continue;
      final title = _nonEmpty(item['title']);
      if (title == null) continue;

      final artist = item['artist'];
      final rawArtist = artist is Map<String, dynamic>
          ? _nonEmpty(artist['name'])
          : null;
      final artists = <String>[];
      final contributors = item['contributors'];
      if (contributors is List) {
        for (final contributor in contributors) {
          if (contributor is! Map<String, dynamic>) continue;
          final name = _nonEmpty(contributor['name']);
          if (name != null) artists.add(name);
        }
      }
      if (artists.isEmpty && rawArtist != null) artists.add(rawArtist);
      final uniqueArtists = <String>[];
      for (final name in artists) {
        if (!uniqueArtists.contains(name)) uniqueArtists.add(name);
      }

      final albumData = item['album'];
      final album = albumData is Map<String, dynamic>
          ? albumData['title']
          : null;
      final duration = item['duration'];
      final covers = <String>[];
      if (albumData is Map<String, dynamic>) {
        for (final key in const ['cover_xl', 'cover_big', 'cover_medium']) {
          final cover = _toHttps(_nonEmpty(albumData[key]));
          if (cover != null &&
              !_isPlaceholderCover(cover) &&
              !covers.contains(cover)) {
            covers.add(cover);
          }
        }
      }

      candidates.add(
        MetadataCandidate(
          sourceId: id,
          id: '$trackId',
          title: title,
          artists: List<String>.unmodifiable(uniqueArtists),
          album: album is String ? album.trim() : '',
          durationMs: duration is num && duration > 0
              ? (duration * 1000).round()
              : null,
          coverUrl: covers.isEmpty ? null : covers.first,
          coverFallbackUrl: covers.length > 1 ? covers[1] : null,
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

  static bool _isPlaceholderCover(String url) =>
      url.contains('/images/cover//') ||
      url.contains('/images/cover/d41d8cd98f00b204e9800998ecf8427e/');

  static String? _toHttps(String? value) {
    if (value == null) return null;
    if (value.startsWith('http://')) {
      return 'https://${value.substring(7)}';
    }
    return value.startsWith('https://') ? value : null;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
