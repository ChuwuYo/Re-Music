import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';

/// Metadata used to search for lyrics.
@immutable
class LyricSearchQuery {
  const LyricSearchQuery({
    required this.title,
    this.artists = const [],
    this.album = '',
    this.durationMs,
  });

  final String title;
  final List<String> artists;
  final String album;
  final int? durationMs;

  /// Includes at most two non-empty artists to keep searches focused.
  String get keyword {
    final trimmedTitle = title.trim();
    final parts = <String>[
      if (trimmedTitle.isNotEmpty) trimmedTitle,
      ...artists
          .map((artist) => artist.trim())
          .where((artist) => artist.isNotEmpty)
          .take(2),
    ];
    return parts.join(' ');
  }

  LyricSearchQuery copyWith({
    String? title,
    List<String>? artists,
    String? album,
    int? durationMs,
  }) {
    return LyricSearchQuery(
      title: title ?? this.title,
      artists: artists ?? this.artists,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricSearchQuery &&
            other.title == title &&
            listEquals(other.artists, artists) &&
            other.album == album &&
            other.durationMs == durationMs;
  }

  @override
  int get hashCode =>
      Object.hash(title, Object.hashAll(artists), album, durationMs);

  @override
  String toString() =>
      'LyricSearchQuery(title: $title, artists: $artists, album: $album, '
      'durationMs: $durationMs)';
}

/// A provider-independent lyric search result.
@immutable
class LyricCandidate {
  const LyricCandidate({
    required this.sourceId,
    required this.id,
    required this.title,
    this.artists = const [],
    this.album = '',
    this.durationMs,
    this.hasVerbatimHint = false,
    this.extra = const {},
  });

  final LyricSourceId sourceId;
  final String id;
  final String title;
  final List<String> artists;
  final String album;
  final int? durationMs;
  final bool hasVerbatimHint;

  /// Source-specific, JSON-safe metadata (for example a provider song hash).
  final Map<String, String> extra;

  LyricCandidate copyWith({
    LyricSourceId? sourceId,
    String? id,
    String? title,
    List<String>? artists,
    String? album,
    int? durationMs,
    bool? hasVerbatimHint,
    Map<String, String>? extra,
  }) {
    return LyricCandidate(
      sourceId: sourceId ?? this.sourceId,
      id: id ?? this.id,
      title: title ?? this.title,
      artists: artists ?? this.artists,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      hasVerbatimHint: hasVerbatimHint ?? this.hasVerbatimHint,
      extra: extra ?? this.extra,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricCandidate &&
            other.sourceId == sourceId &&
            other.id == id &&
            other.title == title &&
            listEquals(other.artists, artists) &&
            other.album == album &&
            other.durationMs == durationMs &&
            other.hasVerbatimHint == hasVerbatimHint &&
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
    hasVerbatimHint,
    Object.hashAllUnordered(
      extra.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );

  @override
  String toString() =>
      'LyricCandidate(sourceId: $sourceId, id: $id, title: $title, '
      'artists: $artists, album: $album, durationMs: $durationMs, '
      'hasVerbatimHint: $hasVerbatimHint, extra: $extra)';
}

/// A candidate together with its match confidence and optional loaded lyrics.
@immutable
class LyricMatchResult {
  const LyricMatchResult({
    required this.candidate,
    required this.score,
    this.document,
  });

  final LyricCandidate candidate;
  final double score;
  final LyricDocument? document;

  LyricMatchResult copyWith({
    LyricCandidate? candidate,
    double? score,
    LyricDocument? document,
  }) {
    return LyricMatchResult(
      candidate: candidate ?? this.candidate,
      score: score ?? this.score,
      document: document ?? this.document,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricMatchResult &&
            other.candidate == candidate &&
            other.score == score &&
            other.document == document;
  }

  @override
  int get hashCode => Object.hash(candidate, score, document);

  @override
  String toString() =>
      'LyricMatchResult(candidate: $candidate, score: $score, document: $document)';
}

enum LyricSourceHealthState {
  unknown,
  ok,
  empty,
  httpError,
  timeout,
  networkError,
  parseError,
}

@immutable
class LyricSourceIssue {
  const LyricSourceIssue({
    required this.state,
    this.statusCode,
    this.message,
    this.retryAfterHeader,
    this.retryable = true,
  });

  final LyricSourceHealthState state;
  final int? statusCode;
  final String? message;
  final String? retryAfterHeader;
  final bool retryable;
}

@immutable
class LyricSourceDiagnostic {
  const LyricSourceDiagnostic({
    required this.sourceId,
    required this.state,
    required this.statusCode,
    required this.latencyMs,
    required this.candidateCount,
    required this.errorMessage,
    required this.checkedAt,
  });

  final LyricSourceId sourceId;
  final LyricSourceHealthState state;
  final int? statusCode;
  final int latencyMs;
  final int candidateCount;
  final String? errorMessage;
  final DateTime checkedAt;
}

class LyricSourceHttpException extends http.ClientException {
  LyricSourceHttpException(
    this.statusCode,
    super.message, [
    super.uri,
    this.retryAfterHeader,
  ]);

  final int statusCode;
  final String? retryAfterHeader;
}

/// Online lyric provider interface.
abstract class LyricsSource {
  LyricSourceId get id;

  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  });

  /// Runs [search] and returns a per-call diagnostic [issue] without sharing
  /// mutable error state across concurrent searches.
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final candidates = await search(query, limit: limit);
    return (candidates: candidates, issue: null);
  }

  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate);

  void close() {}
}
