import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// A single-track query for online metadata providers.
@immutable
class MetadataSearchQuery {
  const MetadataSearchQuery({
    required this.title,
    this.artists = const [],
    this.album = '',
    this.durationMs,
    this.customKeyword,
  });

  final String title;
  final List<String> artists;
  final String album;
  final int? durationMs;
  final String? customKeyword;

  bool get isCustomKeyword => (customKeyword ?? '').trim().isNotEmpty;

  bool get hasStructuredMetadata => !isCustomKeyword && title.trim().isNotEmpty;

  String get keyword {
    if (isCustomKeyword) return customKeyword!.trim();
    final parts = <String>[
      if (title.trim().isNotEmpty) title.trim(),
      ...artists
          .map((artist) => artist.trim())
          .where((artist) => artist.isNotEmpty)
          .take(2),
    ];
    return parts.join(' ');
  }

  LyricSearchQuery toLyricQuery() {
    if (isCustomKeyword) {
      return LyricSearchQuery(
        title: customKeyword!.trim(),
        durationMs: durationMs,
      );
    }
    return LyricSearchQuery(
      title: title,
      artists: artists,
      album: album,
      durationMs: durationMs,
    );
  }

  MetadataSearchQuery copyWith({
    String? title,
    List<String>? artists,
    String? album,
    int? durationMs,
    String? customKeyword,
  }) {
    return MetadataSearchQuery(
      title: title ?? this.title,
      artists: artists ?? this.artists,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      customKeyword: customKeyword ?? this.customKeyword,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MetadataSearchQuery &&
            other.title == title &&
            listEquals(other.artists, artists) &&
            other.album == album &&
            other.durationMs == durationMs &&
            other.customKeyword == customKeyword;
  }

  @override
  int get hashCode => Object.hash(
    title,
    Object.hashAll(artists),
    album,
    durationMs,
    customKeyword,
  );

  @override
  String toString() =>
      'MetadataSearchQuery(title: $title, artists: $artists, album: $album, '
      'durationMs: $durationMs, customKeyword: $customKeyword)';
}

/// A normalized track returned by an online metadata provider.
@immutable
class MetadataCandidate {
  const MetadataCandidate({
    required this.sourceId,
    required this.id,
    required this.title,
    this.artists = const [],
    this.album = '',
    this.durationMs,
    this.coverUrl,
    this.coverFallbackUrl,
    this.extra = const {},
  });

  final MetadataSourceId sourceId;
  final String id;
  final String title;
  final List<String> artists;
  final String album;
  final int? durationMs;
  final String? coverUrl;
  final String? coverFallbackUrl;
  final Map<String, String> extra;

  String get cacheKey => '${sourceId.name}:$id';

  bool get hasCoverSource =>
      (coverUrl?.trim().isNotEmpty ?? false) ||
      (coverFallbackUrl?.trim().isNotEmpty ?? false);

  MetadataCandidate copyWith({
    MetadataSourceId? sourceId,
    String? id,
    String? title,
    List<String>? artists,
    String? album,
    int? durationMs,
    String? coverUrl,
    String? coverFallbackUrl,
    Map<String, String>? extra,
  }) {
    return MetadataCandidate(
      sourceId: sourceId ?? this.sourceId,
      id: id ?? this.id,
      title: title ?? this.title,
      artists: artists ?? this.artists,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      coverUrl: coverUrl ?? this.coverUrl,
      coverFallbackUrl: coverFallbackUrl ?? this.coverFallbackUrl,
      extra: extra ?? this.extra,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MetadataCandidate &&
            other.sourceId == sourceId &&
            other.id == id &&
            other.title == title &&
            listEquals(other.artists, artists) &&
            other.album == album &&
            other.durationMs == durationMs &&
            other.coverUrl == coverUrl &&
            other.coverFallbackUrl == coverFallbackUrl &&
            mapEquals(other.extra, extra);
  }

  @override
  int get hashCode => Object.hash(
    sourceId,
    id,
    title,
    Object.hashAll(artists),
    album,
    durationMs,
    coverUrl,
    coverFallbackUrl,
    Object.hashAllUnordered(
      extra.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );

  @override
  String toString() =>
      'MetadataCandidate(sourceId: $sourceId, id: $id, title: $title, '
      'artists: $artists, album: $album, durationMs: $durationMs, '
      'coverUrl: $coverUrl, coverFallbackUrl: $coverFallbackUrl, extra: $extra)';
}

/// A metadata candidate and its matching confidence.
@immutable
class MetadataMatchResult {
  const MetadataMatchResult({required this.candidate, required this.score});

  final MetadataCandidate candidate;
  final double score;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MetadataMatchResult &&
            other.candidate == candidate &&
            other.score == score;
  }

  @override
  int get hashCode => Object.hash(candidate, score);

  @override
  String toString() =>
      'MetadataMatchResult(candidate: $candidate, score: $score)';
}

/// Aggregated results from a metadata search.
@immutable
class MetadataSearchOutcome {
  const MetadataSearchOutcome({
    required this.results,
    required this.totalSourceCount,
    required this.failedSourceCount,
  });

  final List<MetadataMatchResult> results;
  final int totalSourceCount;
  final int failedSourceCount;

  bool get allSourcesFailed =>
      totalSourceCount > 0 && failedSourceCount >= totalSourceCount;
}

/// Outcome of an on-demand online cover download attempt.
enum CoverFetchStatus { loaded, notFound, failed }

/// Typed cover fetch result so UI distinguishes missing artwork (HTTP 404/410)
/// from transient transport/decode failures that merit a retry button.
@immutable
class CoverFetchResult {
  const CoverFetchResult({required this.status, this.cover});

  const CoverFetchResult.loaded(CoverImageData this.cover)
    : status = CoverFetchStatus.loaded;

  const CoverFetchResult.notFound()
    : status = CoverFetchStatus.notFound,
      cover = null;

  const CoverFetchResult.failed()
    : status = CoverFetchStatus.failed,
      cover = null;

  final CoverFetchStatus status;
  final CoverImageData? cover;
}

class MetadataSourceHttpException extends http.ClientException {
  MetadataSourceHttpException(
    this.statusCode,
    super.message, [
    super.uri,
    this.retryAfterHeader,
  ]);

  final int statusCode;
  final String? retryAfterHeader;
}

/// Online metadata provider interface.
abstract class MetadataSource {
  MetadataSourceId get id;

  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  });

  Future<String?> resolveCoverUrl(MetadataCandidate candidate) async =>
      candidate.coverUrl;

  void close() {}
}
