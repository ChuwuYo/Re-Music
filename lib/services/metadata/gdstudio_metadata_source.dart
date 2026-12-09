import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/artist_name_service.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Single-track metadata search backed by the GDStudio music API.
class GdStudioMetadataSource extends MetadataSource {
  GdStudioMetadataSource({
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
    String subSource = AppConstants.gdStudioDefaultSubSource,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _subSource = subSource;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final String _subSource;

  @override
  MetadataSourceId get id => MetadataSourceId.gdstudio;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async {
    final keyword = query.keyword;
    if (keyword.isEmpty || limit <= 0) return const [];

    final uri = Uri.parse(AppConstants.gdStudioApiEndpoint).replace(
      queryParameters: {
        'types': 'search',
        'source': _subSource,
        'name': keyword,
        'count': '$limit',
        'pages': '1',
      },
    );
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw MetadataSourceHttpException(
        response.statusCode,
        'GDStudio search failed with status ${response.statusCode}',
        uri,
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    final Object? items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map && decoded['data'] is List) {
      items = decoded['data'];
    } else {
      return const [];
    }

    final candidates = <MetadataCandidate>[];
    for (final item in items as List) {
      if (item is! Map) continue;
      final rawId = item['id'];
      if (rawId == null || rawId is Map || rawId is List) continue;
      final title = _nonEmpty(item['name']);
      if (title == null) continue;
      final rawPicId = item['pic_id'];
      final picId = rawPicId is String
          ? rawPicId.trim()
          : (rawPicId is num ? '$rawPicId' : '');
      final itemSource = _nonEmpty(item['source']) ?? _subSource;

      candidates.add(
        MetadataCandidate(
          sourceId: id,
          id: '$rawId',
          title: title,
          artists: List<String>.unmodifiable(_artistNames(item['artist'])),
          album: _nonEmpty(item['album']) ?? '',
          extra: {if (picId.isNotEmpty) 'picId': picId, 'gdSource': itemSource},
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  static List<String> _artistNames(Object? value) {
    if (value is String) {
      return ArtistNameService.splitArtists(value);
    }
    if (value is! List) return const [];

    final names = <String>[];
    for (final entry in value) {
      final Iterable<String> parsed;
      if (entry is String) {
        parsed = ArtistNameService.splitArtists(entry);
      } else if (entry is Map) {
        parsed = ArtistNameService.splitArtists(_nonEmpty(entry['name']));
      } else {
        continue;
      }
      for (final name in parsed) {
        if (!names.contains(name)) names.add(name);
      }
    }
    return names;
  }

  @override
  Future<String?> resolveCoverUrl(MetadataCandidate candidate) async {
    final direct = candidate.coverUrl;
    if (direct != null && direct.isNotEmpty) return direct;
    final picId = candidate.extra['picId']?.trim() ?? '';
    if (picId.isEmpty) return null;
    var gdSource = candidate.extra['gdSource']?.trim() ?? _subSource;
    if (gdSource.isEmpty) gdSource = _subSource;

    final uri = Uri.parse(AppConstants.gdStudioApiEndpoint).replace(
      queryParameters: {
        'types': 'pic',
        'source': gdSource,
        'id': picId,
        'size': '500',
      },
    );
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode == 404 || response.statusCode == 410) {
      return null;
    }
    if (response.statusCode != 200) {
      throw MetadataSourceHttpException(
        response.statusCode,
        'GDStudio cover lookup failed with status ${response.statusCode}',
        uri,
      );
    }
    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map) {
      throw const FormatException('GDStudio cover response is not a JSON map');
    }
    return _normalizedHttpUrl(decoded['url']);
  }

  static String? _normalizedHttpUrl(Object? value) {
    final raw = _nonEmpty(value);
    if (raw == null) return null;
    final upgraded = raw.startsWith('http://')
        ? 'https://${raw.substring(7)}'
        : raw;
    final uri = Uri.tryParse(upgraded);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }

  static String? _nonEmpty(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}
