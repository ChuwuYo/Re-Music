import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';

/// Unified bounded retry policy for read-only online search and fetch calls.
///
/// Applied at the repository orchestration boundary so every provider benefits
/// consistently from transient HTTP (`429`/`502`/`503`/`504`, `Retry-After`)
/// and transport-reset recovery without retry amplification across nested
/// fallback requests.
class RetryPolicy {
  const RetryPolicy({
    this.maxRetries = AppConstants.httpMaxRetries,
    this.baseDelay = AppConstants.httpBaseRetryDelay,
    this.maxDelay = AppConstants.httpMaxRetryDelay,
    this.retryStatusCodes = AppConstants.httpRetryStatusCodes,
    this.now,
    this.delay,
  });

  /// Disables automatic retries (useful for single-probe health checks and
  /// isolated failure-counting tests).
  static const RetryPolicy none = RetryPolicy(maxRetries: 0);

  final int maxRetries;
  final Duration baseDelay;
  final Duration maxDelay;
  final Set<int> retryStatusCodes;
  final DateTime Function()? now;
  final Future<void> Function(Duration duration)? delay;

  bool isRetryableStatusCode(int statusCode) =>
      retryStatusCodes.contains(statusCode);

  /// Returns whether [error] represents a transient transport or gateway error.
  bool isTransientError(Object error) {
    if (error is MetadataSourceHttpException) {
      return isRetryableStatusCode(error.statusCode);
    }
    if (error is LyricSourceHttpException) {
      return isRetryableStatusCode(error.statusCode);
    }
    if (error is http.RequestAbortedException ||
        error is TimeoutException ||
        error is FormatException) {
      return false;
    }
    return error is SocketException ||
        error is HandshakeException ||
        error is HttpException ||
        error is http.ClientException;
  }

  /// Extracts a raw `Retry-After` header from supported HTTP exceptions.
  static String? retryAfterHeaderFromError(Object error) {
    if (error is MetadataSourceHttpException) return error.retryAfterHeader;
    if (error is LyricSourceHttpException) return error.retryAfterHeader;
    return null;
  }

  /// Executes [action] with bounded exponential backoff and `Retry-After`
  /// handling under a single optional [totalTimeout] deadline.
  Future<T> run<T>(
    Future<T> Function() action, {
    Duration? totalTimeout,
    bool Function()? isCancelled,
    bool Function(Object error)? shouldRetryError,
    String? Function(Object error)? retryAfterHeaderOfError,
    bool Function(T result)? shouldRetryResult,
    String? Function(T result)? retryAfterHeaderOfResult,
  }) async {
    final effectiveMaxRetries = maxRetries < 0 ? 0 : maxRetries;
    final clock = now ?? DateTime.now;
    final sleep = delay ?? Future<void>.delayed;
    final deadline = totalTimeout != null ? clock().add(totalTimeout) : null;

    for (var attempt = 0; ; attempt++) {
      try {
        final T result;
        if (deadline != null) {
          final remaining = deadline.difference(clock());
          if (remaining <= Duration.zero) {
            throw TimeoutException('Operation timed out', totalTimeout);
          }
          result = await action().timeout(remaining);
        } else {
          result = await action();
        }
        if (shouldRetryResult == null || !shouldRetryResult(result)) {
          return result;
        }
        final waitDelay = _computeWaitDelay(
          attempt: attempt,
          effectiveMaxRetries: effectiveMaxRetries,
          deadline: deadline,
          isCancelled: isCancelled,
          retryAfterHeader: retryAfterHeaderOfResult?.call(result),
          clock: clock,
        );
        if (waitDelay == null) return result;
        await sleep(waitDelay);
        if (isCancelled?.call() == true) return result;
      } on Object catch (error) {
        final canRetry = (shouldRetryError ?? isTransientError)(error);
        final waitDelay = canRetry
            ? _computeWaitDelay(
                attempt: attempt,
                effectiveMaxRetries: effectiveMaxRetries,
                deadline: deadline,
                isCancelled: isCancelled,
                retryAfterHeader:
                    (retryAfterHeaderOfError ?? retryAfterHeaderFromError)(
                      error,
                    ),
                clock: clock,
              )
            : null;
        if (waitDelay == null) rethrow;
        await sleep(waitDelay);
        if (isCancelled?.call() == true) rethrow;
      }
    }
  }

  Duration? _computeWaitDelay({
    required int attempt,
    required int effectiveMaxRetries,
    required DateTime? deadline,
    required bool Function()? isCancelled,
    required String? retryAfterHeader,
    required DateTime Function() clock,
  }) {
    if (attempt >= effectiveMaxRetries || isCancelled?.call() == true) {
      return null;
    }

    final parsedRetryAfter = _parseRetryAfter(retryAfterHeader, clock);
    if (parsedRetryAfter.exceededMax) {
      return null;
    }

    final shift = attempt < 10 ? attempt : 10;
    var waitDelay = baseDelay * (1 << shift);
    if (parsedRetryAfter.delay != null && parsedRetryAfter.delay! > waitDelay) {
      waitDelay = parsedRetryAfter.delay!;
    }
    if (waitDelay > maxDelay) {
      waitDelay = maxDelay;
    }
    if (waitDelay < Duration.zero) {
      waitDelay = Duration.zero;
    }
    if (deadline != null && deadline.difference(clock()) <= waitDelay) {
      return null;
    }
    return waitDelay;
  }

  ({Duration? delay, bool exceededMax}) _parseRetryAfter(
    String? raw,
    DateTime Function() clock,
  ) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return (delay: null, exceededMax: false);
    }

    final seconds = int.tryParse(trimmed);
    if (seconds != null) {
      if (seconds <= 0) return (delay: Duration.zero, exceededMax: false);
      // Guard before constructing Duration to avoid 64-bit microsecond overflow.
      if (seconds > maxDelay.inSeconds + 1) {
        return (delay: null, exceededMax: true);
      }
      final parsed = Duration(seconds: seconds);
      if (parsed > maxDelay) {
        return (delay: null, exceededMax: true);
      }
      return (delay: parsed, exceededMax: false);
    }

    try {
      final target = HttpDate.parse(trimmed);
      final delta = target.difference(clock());
      if (delta <= Duration.zero) {
        return (delay: Duration.zero, exceededMax: false);
      }
      if (delta > maxDelay) {
        return (delay: null, exceededMax: true);
      }
      return (delay: delta, exceededMax: false);
    } on HttpException {
      return (delay: null, exceededMax: false);
    }
  }
}
