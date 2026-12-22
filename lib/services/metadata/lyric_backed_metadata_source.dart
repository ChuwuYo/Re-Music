import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Adapts a lyrics provider's search results into metadata candidates.
class LyricBackedMetadataSource extends MetadataSource {
  LyricBackedMetadataSource({
    required this.id,
    required LyricsSource inner,
    bool ownsInner = true,
  }) : _inner = inner,
       _ownsInner = ownsInner;

  @override
  final MetadataSourceId id;

  final LyricsSource _inner;
  final bool _ownsInner;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async {
    if (query.keyword.isEmpty || limit <= 0) return const [];

    final result = await _inner.searchWithDiagnostics(
      query.toLyricQuery(),
      limit: limit,
    );
    if (result.candidates.isEmpty && result.issue != null) {
      final issue = result.issue!;
      if (issue.statusCode != null) {
        throw SourceHttpException(
          issue.statusCode!,
          issue.message ?? 'HTTP ${issue.statusCode}',
          null,
          issue.retryAfterHeader,
        );
      }
      if (issue.state == LyricSourceHealthState.timeout) {
        throw TimeoutException(issue.message ?? 'Metadata source timed out');
      }
      if (issue.state == LyricSourceHealthState.parseError) {
        throw FormatException(issue.message ?? 'Invalid response');
      }
      throw http.ClientException(issue.message ?? 'Metadata source failed');
    }

    return result.candidates
        .take(limit)
        .map(
          (candidate) => MetadataCandidate(
            sourceId: id,
            id: candidate.id,
            title: candidate.title,
            artists: List<String>.unmodifiable(candidate.artists),
            album: candidate.album,
            durationMs: candidate.durationMs,
            coverUrl: _nonEmpty(candidate.extra['coverUrl']),
            coverFallbackUrl: _nonEmpty(candidate.extra['coverFallbackUrl']),
            extra: Map<String, String>.unmodifiable(candidate.extra),
          ),
        )
        .toList(growable: false);
  }

  static String? _nonEmpty(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value;
  }

  @override
  void close() {
    if (_ownsInner) _inner.close();
  }
}
