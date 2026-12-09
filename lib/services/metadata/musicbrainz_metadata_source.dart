import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Single-track metadata search backed by the MusicBrainz recording API.
class MusicBrainzMetadataSource extends MetadataSource {
  MusicBrainzMetadataSource({
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
    Duration minRequestInterval = AppConstants.musicBrainzMinRequestInterval,
    DateTime Function()? now,
    Future<void> Function(Duration duration)? delay,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout,
       _minRequestInterval = minRequestInterval,
       _now = now ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  final Duration _minRequestInterval;
  final DateTime Function() _now;
  final Future<void> Function(Duration duration) _delay;
  bool _closed = false;
  DateTime? _lastRequestAt;
  Future<void> _throttleQueue = Future<void>.value();

  @override
  MetadataSourceId get id => MetadataSourceId.musicbrainz;

  /// Escapes every Lucene reserved operator before embedding user text.
  @visibleForTesting
  static String escapeLucene(String input) {
    const special = r'+-&&||!(){}[]^"~*?:\/';
    final out = StringBuffer();
    for (final rune in input.runes) {
      if (special.contains(String.fromCharCode(rune))) out.write(r'\');
      out.writeCharCode(rune);
    }
    return out.toString();
  }

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async {
    if (query.keyword.trim().isEmpty || limit <= 0) return const [];

    final luceneQuery = query.hasStructuredMetadata && query.artists.isNotEmpty
        ? 'recording:"${escapeLucene(query.title.trim())}" AND '
              'artist:"${escapeLucene(query.artists.first.trim())}"'
        : escapeLucene(query.keyword);
    final uri = Uri.parse(AppConstants.musicBrainzRecordingEndpoint).replace(
      queryParameters: {'query': luceneQuery, 'fmt': 'json', 'limit': '$limit'},
    );

    await _throttle();
    if (_closed) {
      throw http.ClientException('MusicBrainz client is closed', uri);
    }
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw MetadataSourceHttpException(
        response.statusCode,
        'MusicBrainz search failed with status ${response.statusCode}',
        uri,
        response.headers['retry-after'],
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) return const [];
    final recordings = decoded['recordings'];
    if (recordings is! List) return const [];

    final candidates = <MetadataCandidate>[];
    for (final item in recordings) {
      if (item is! Map<String, dynamic>) continue;
      final recordingId = _nonEmpty(item['id']);
      final title = _nonEmpty(item['title']);
      if (recordingId == null || title == null) continue;
      final release = _selectRelease(item['releases']);
      final releaseId = release == null ? null : _nonEmpty(release['id']);
      final releaseGroup = release?['release-group'];
      final releaseGroupId = releaseGroup is Map
          ? _nonEmpty(releaseGroup['id'])
          : null;
      final album = release == null ? '' : (_nonEmpty(release['title']) ?? '');
      final length = item['length'];
      final releaseCoverUrl = releaseId == null
          ? null
          : '${AppConstants.coverArtArchiveReleaseBaseUrl}$releaseId/front-500';
      final groupCoverUrl = releaseGroupId == null
          ? null
          : '${AppConstants.coverArtArchiveReleaseGroupBaseUrl}$releaseGroupId/front-500';
      candidates.add(
        MetadataCandidate(
          sourceId: id,
          id: recordingId,
          title: title,
          artists: _artistCredit(item['artist-credit']),
          album: album,
          durationMs: length is num && length > 0 ? length.round() : null,
          coverUrl: releaseCoverUrl ?? groupCoverUrl,
          coverFallbackUrl: releaseCoverUrl != null ? groupCoverUrl : null,
          extra: {'releaseId': ?releaseId, 'releaseGroupId': ?releaseGroupId},
        ),
      );
      if (candidates.length >= limit) break;
    }
    return candidates;
  }

  static const Map<String, String> _headers = {
    'User-Agent': AppConstants.musicBrainzUserAgent,
    'Accept': 'application/json',
  };

  Future<void> _throttle() {
    if (_minRequestInterval <= Duration.zero) return Future<void>.value();
    final next = _throttleQueue.then((_) async {
      if (_closed) return;
      final previous = _lastRequestAt;
      if (previous != null) {
        final remaining = _minRequestInterval - _now().difference(previous);
        if (remaining > Duration.zero) await _delay(remaining);
      }
      if (!_closed) _lastRequestAt = _now();
    });
    _throttleQueue = next.catchError((_) {});
    return next;
  }

  static List<String> _artistCredit(Object? value) {
    if (value is! List) return const [];
    final artists = <String>[];
    for (final entry in value) {
      if (entry is! Map) continue;
      final artist = entry['artist'];
      final name = _nonEmpty(
        entry['name'] ?? (artist is Map ? artist['name'] : null),
      );
      if (name != null && !artists.contains(name)) artists.add(name);
    }
    return List<String>.unmodifiable(artists);
  }

  static Map<String, dynamic>? _selectRelease(Object? value) {
    if (value is! List) return null;
    Map<String, dynamic>? best;
    int bestScore = -1;
    for (final item in value) {
      if (item is! Map<String, dynamic>) continue;
      var score = 0;
      if (item['status'] == 'Official') score += 4;
      final group = item['release-group'];
      if (group is Map) {
        final type = group['primary-type'];
        if (type == 'Album' || type == 'Single') {
          score += 2;
        } else if (type != 'Compilation' && type != 'Bootleg') {
          score += 1;
        }
        if (_nonEmpty(group['id']) != null) score += 1;
      }
      if (_nonEmpty(item['id']) != null) score += 1;
      if (_nonEmpty(item['title']) != null) score += 1;
      if (score > bestScore) {
        best = item;
        bestScore = score;
      }
    }
    return best;
  }

  static String? _nonEmpty(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsClient) _client.close();
  }
}
