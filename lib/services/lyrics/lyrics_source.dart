import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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

/// Shared parsing and URL utilities for online lyric providers.
class LyricSourceHelpers {
  LyricSourceHelpers._();

  static final RegExp _mmSsDuration = RegExp(
    r'^(\d+):(\d{1,2})(?:\.(\d{1,3}))?$',
  );

  static ({Map<String, dynamic>? json, LyricSourceIssue? issue})
  decodeSearchJsonResponse(
    http.Response response, {
    required String sourceLabel,
  }) {
    if (response.statusCode != 200) {
      return (
        json: null,
        issue: LyricSourceIssue(
          state: LyricSourceHealthState.httpError,
          statusCode: response.statusCode,
          message: '$sourceLabel search HTTP ${response.statusCode}',
          retryAfterHeader: response.headers['retry-after'],
        ),
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on FormatException {
      return (
        json: null,
        issue: LyricSourceIssue(
          state: LyricSourceHealthState.parseError,
          message: '$sourceLabel search returned invalid JSON',
        ),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return (
        json: null,
        issue: LyricSourceIssue(
          state: LyricSourceHealthState.parseError,
          message: '$sourceLabel search returned non-object JSON',
        ),
      );
    }
    return (json: decoded, issue: null);
  }

  static Uri? trustedHttpUri(
    String raw, {
    required Iterable<String> allowedHostSuffixes,
  }) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
      return null;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return null;
    for (final suffix in allowedHostSuffixes) {
      final normalized = suffix.trim().toLowerCase();
      if (normalized.isEmpty) continue;
      if (host == normalized || host.endsWith('.$normalized')) return uri;
    }
    return null;
  }

  /// Fetches UTF-8 text from [initialUri] using manual bounded redirects,
  /// re-validating every redirect target against [allowedHostSuffixes].
  static Future<String?> fetchTrustedText(
    http.Client client,
    Uri initialUri, {
    required Iterable<String> allowedHostSuffixes,
    required Map<String, String> headers,
    required Duration timeout,
    required String sourceLabel,
    int maxRedirects = AppConstants.metadataCoverMaxRedirects,
    int maxBytes = AppConstants.lyricTextMaxBytes,
  }) async {
    final initial = trustedHttpUri(
      initialUri.toString(),
      allowedHostSuffixes: allowedHostSuffixes,
    );
    if (initial == null) return null;
    var currentUri = initial;
    final deadline = DateTime.now().add(timeout);

    for (var redirects = 0; redirects <= maxRedirects; redirects++) {
      final sendRemaining = deadline.difference(DateTime.now());
      if (sendRemaining <= Duration.zero) {
        throw TimeoutException('$sourceLabel lyric fetch timed out', timeout);
      }
      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers.addAll(headers);
      final response = await client.send(request).timeout(sendRemaining);
      if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers['location'];
        await _cancelStream(response.stream);
        if (location == null || redirects == maxRedirects) return null;
        final Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          return null;
        }
        final validated = trustedHttpUri(
          nextUri.toString(),
          allowedHostSuffixes: allowedHostSuffixes,
        );
        if (validated == null) return null;
        currentUri = validated;
        continue;
      }
      if (response.statusCode == 404 || response.statusCode == 410) {
        await _cancelStream(response.stream);
        return null;
      }
      if (response.statusCode != 200) {
        final retryAfter = response.headers['retry-after'];
        await _cancelStream(response.stream);
        throw LyricSourceHttpException(
          response.statusCode,
          '$sourceLabel lyric fetch failed with status ${response.statusCode}',
          currentUri,
          retryAfter,
        );
      }
      if (response.contentLength != null &&
          response.contentLength! > maxBytes) {
        await _cancelStream(response.stream);
        return null;
      }
      final bodyRemaining = deadline.difference(DateTime.now());
      if (bodyRemaining <= Duration.zero) {
        await _cancelStream(response.stream);
        throw TimeoutException('$sourceLabel lyric read timed out', timeout);
      }
      final bytes = await _collectBytes(
        response.stream,
        maxBytes: maxBytes,
        timeout: bodyRemaining,
        timeoutMessage: '$sourceLabel lyric read timed out',
      );
      if (bytes == null) return null;
      return utf8.decode(bytes, allowMalformed: true);
    }
    return null;
  }

  static Future<void> _cancelStream(http.ByteStream stream) async {
    try {
      await stream.listen((_) {}).cancel();
    } on Object {
      // Best-effort cancellation of aborted HTTP response streams.
    }
  }

  static Future<Uint8List?> _collectBytes(
    http.ByteStream stream, {
    required int maxBytes,
    required Duration timeout,
    required String timeoutMessage,
  }) async {
    final completer = Completer<Uint8List?>();
    final builder = BytesBuilder(copy: false);
    var total = 0;
    StreamSubscription<List<int>>? sub;
    Timer? timer;

    void finishValue(Uint8List? value) {
      if (completer.isCompleted) return;
      timer?.cancel();
      completer.complete(value);
    }

    void finishError(Object error, StackTrace stack) {
      if (completer.isCompleted) return;
      timer?.cancel();
      completer.completeError(error, stack);
    }

    timer = Timer(timeout, () {
      unawaited(sub?.cancel());
      finishError(
        TimeoutException(timeoutMessage, timeout),
        StackTrace.current,
      );
    });

    sub = stream.listen(
      (chunk) {
        total += chunk.length;
        if (total > maxBytes) {
          unawaited(sub?.cancel());
          finishValue(null);
          return;
        }
        builder.add(chunk);
      },
      onError: finishError,
      onDone: () => finishValue(builder.takeBytes()),
      cancelOnError: true,
    );
    if (completer.isCompleted) {
      unawaited(sub.cancel());
    }

    return completer.future;
  }

  static String resolveHttpsUrl(String raw, {Uri? baseUri}) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    final normalized = value.startsWith('//') && baseUri == null
        ? 'https:$value'
        : value;
    final parsed = Uri.tryParse(normalized);
    if (parsed == null) return '';
    final Uri resolved;
    try {
      resolved = baseUri != null && !parsed.hasScheme
          ? baseUri.resolve(normalized)
          : parsed;
    } on FormatException {
      return '';
    }
    if (!const {'http', 'https'}.contains(resolved.scheme.toLowerCase()) ||
        resolved.host.isEmpty ||
        resolved.userInfo.isNotEmpty ||
        (resolved.hasPort && (resolved.port < 1 || resolved.port > 65535))) {
      return '';
    }
    return (resolved.scheme.toLowerCase() == 'http'
            ? resolved.replace(scheme: 'https')
            : resolved)
        .toString();
  }

  static LyricDocument enrichDocumentMetadata(
    LyricDocument document,
    LyricCandidate candidate, {
    String? source,
  }) => document.copyWith(
    metadata: document.metadata.copyWith(
      title: document.metadata.title ?? candidate.title,
      artist:
          document.metadata.artist ??
          (candidate.artists.isEmpty ? null : candidate.artists.join(' / ')),
      album:
          document.metadata.album ??
          (candidate.album.isEmpty ? null : candidate.album),
      source: source,
    ),
  );

  static String nonEmptyString(Object? value) =>
      value is String ? value.trim() : '';

  static String firstNonEmptyString(Object? a, Object? b) {
    final first = nonEmptyString(a);
    return first.isNotEmpty ? first : nonEmptyString(b);
  }

  static List<String> extractArtistNames(
    Object? raw, {
    Iterable<String> keys = const ['name'],
  }) {
    final names = <String>[];
    final seen = <String>{};
    void addMap(Map<dynamic, dynamic> value) {
      for (final key in keys) {
        final name = nonEmptyString(value[key]);
        if (name.isNotEmpty && seen.add(name)) {
          names.add(name);
          break;
        }
      }
    }

    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) addMap(entry);
      }
    } else if (raw is Map) {
      addMap(raw);
    }
    return List<String>.unmodifiable(names);
  }

  static int? parseDurationMs(Object? value) {
    final num? seconds;
    if (value is num) {
      seconds = value;
    } else if (value is String) {
      final text = value.trim();
      seconds = num.tryParse(text);
      if (seconds == null) {
        final match = _mmSsDuration.firstMatch(text);
        if (match == null) return null;
        final minutes = int.tryParse(match.group(1)!);
        final secs = int.tryParse(match.group(2)!);
        final millis = int.tryParse((match.group(3) ?? '').padRight(3, '0'));
        if (minutes == null || secs == null || millis == null || secs >= 60) {
          return null;
        }
        // Guard against 64-bit overflow when converting minutes to milliseconds.
        if (minutes > 100000000) return null;
        return minutes * 60000 + secs * 1000 + millis;
      }
    } else {
      return null;
    }
    if (!seconds.isFinite || seconds <= 0) return null;
    final ms = seconds * 1000;
    if (!ms.isFinite || ms > 9007199254740991) return null;
    return ms.round();
  }
}
