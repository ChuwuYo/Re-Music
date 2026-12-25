import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';

/// Shared HTTP error thrown by online lyrics and metadata sources.
class SourceHttpException extends http.ClientException {
  SourceHttpException(
    this.statusCode,
    super.message, [
    super.uri,
    this.retryAfterHeader,
  ]);

  final int statusCode;
  final String? retryAfterHeader;
}

/// Failure reasons returned by [HttpSourceSupport.fetchBoundedHttps].
enum BoundedFetchFailure {
  unsafeUri,
  redirectFailed,
  tooManyRedirects,
  tooLarge,
  timeout,
  streamError,
}

/// Outcome of a bounded manual-redirect HTTPS GET request.
sealed class BoundedFetchResult {
  const BoundedFetchResult();
}

final class BoundedFetchSuccess extends BoundedFetchResult {
  const BoundedFetchSuccess(this.bytes, {this.retryAfterHeader});

  final Uint8List bytes;
  final String? retryAfterHeader;
}

final class BoundedFetchHttpError extends BoundedFetchResult {
  const BoundedFetchHttpError({
    required this.statusCode,
    required this.uri,
    this.retryAfterHeader,
  });

  final int statusCode;
  final Uri uri;
  final String? retryAfterHeader;
}

final class BoundedFetchRejected extends BoundedFetchResult {
  const BoundedFetchRejected(this.reason);

  final BoundedFetchFailure reason;
}

/// Shared HTTP status, JSON decoding, and bounded-redirect fetch helpers.
abstract final class HttpSourceSupport {
  static const Set<int> defaultRedirectStatusCodes = {301, 302, 303, 307, 308};

  /// Returns whether a non-200 status should surface as [SourceHttpException]
  /// in sources with fallback attempts (intentionally wider than
  /// [AppConstants.httpRetryStatusCodes], which governs actual retries).
  static bool isRetryableHttpStatus(int statusCode) =>
      statusCode == 408 || statusCode == 429 || statusCode >= 500;

  static void ensureOk(http.Response response, String message, Uri uri) {
    if (response.statusCode != 200) {
      throw SourceHttpException(
        response.statusCode,
        message,
        uri,
        response.headers['retry-after'],
      );
    }
  }

  /// Decodes UTF-8 JSON bytes into an object map, allowing [FormatException]
  /// to propagate to callers that distinguish parse failures.
  static Map<String, dynamic>? decodeJsonObject(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes, allowMalformed: true));
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  /// Best-effort variant of [decodeJsonObject] returning `null` on invalid JSON.
  static Map<String, dynamic>? tryDecodeJsonObject(List<int> bodyBytes) {
    try {
      return decodeJsonObject(bodyBytes);
    } on FormatException {
      return null;
    }
  }

  /// Executes an HTTPS GET with manual bounded redirects, per-hop [validateUri]
  /// checks (for allowlists/SSRF/DNS validation), byte caps, and a single deadline.
  static Future<BoundedFetchResult> fetchBoundedHttps(
    http.Client client,
    Uri initialUri, {
    required int maxBytes,
    required Duration timeout,
    DateTime? deadline,
    DateTime Function()? clock,
    Map<String, String> headers = const {},
    int maxRedirects = AppConstants.metadataCoverMaxRedirects,
    Set<int> redirectStatusCodes = defaultRedirectStatusCodes,
    bool returnRedirectWithoutLocationAsHttpError = false,
    bool swallowStreamErrors = false,
    FutureOr<bool> Function(
      Uri uri,
      DateTime deadline,
      DateTime Function() clock,
    )?
    validateUri,
  }) async {
    final now = clock ?? DateTime.now;
    final effectiveDeadline = deadline ?? now().add(timeout);
    var currentUri = initialUri;

    for (var redirects = 0; redirects <= maxRedirects; redirects++) {
      final preCheckRemaining = effectiveDeadline.difference(now());
      if (preCheckRemaining <= Duration.zero) {
        return const BoundedFetchRejected(BoundedFetchFailure.timeout);
      }
      if (currentUri.scheme.toLowerCase() != 'https') {
        return const BoundedFetchRejected(BoundedFetchFailure.unsafeUri);
      }
      if (validateUri != null &&
          !await validateUri(currentUri, effectiveDeadline, now)) {
        return const BoundedFetchRejected(BoundedFetchFailure.unsafeUri);
      }
      final sendRemaining = effectiveDeadline.difference(now());
      if (sendRemaining <= Duration.zero) {
        return const BoundedFetchRejected(BoundedFetchFailure.timeout);
      }
      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers.addAll(headers);
      final sendFuture = client.send(request);
      final http.StreamedResponse response;
      try {
        response = await sendFuture.timeout(sendRemaining);
      } on TimeoutException {
        unawaited(
          sendFuture.then(
            (lateResponse) => cancelStream(lateResponse.stream),
            onError: (Object _, StackTrace _) {},
          ),
        );
        return const BoundedFetchRejected(BoundedFetchFailure.timeout);
      }
      if (redirectStatusCodes.contains(response.statusCode)) {
        final location = response.headers['location']?.trim();
        final retryAfter = response.headers['retry-after'];
        await cancelStream(response.stream);
        if (location == null || location.isEmpty) {
          if (returnRedirectWithoutLocationAsHttpError) {
            return BoundedFetchHttpError(
              statusCode: response.statusCode,
              uri: currentUri,
              retryAfterHeader: retryAfter,
            );
          }
          return const BoundedFetchRejected(BoundedFetchFailure.redirectFailed);
        }
        if (redirects == maxRedirects) {
          return const BoundedFetchRejected(
            BoundedFetchFailure.tooManyRedirects,
          );
        }
        final Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          return const BoundedFetchRejected(BoundedFetchFailure.redirectFailed);
        }
        currentUri = nextUri;
        continue;
      }
      final retryAfter = response.headers['retry-after'];
      if (response.statusCode != 200) {
        await cancelStream(response.stream);
        return BoundedFetchHttpError(
          statusCode: response.statusCode,
          uri: currentUri,
          retryAfterHeader: retryAfter,
        );
      }
      if (response.contentLength != null &&
          response.contentLength! > maxBytes) {
        await cancelStream(response.stream);
        return const BoundedFetchRejected(BoundedFetchFailure.tooLarge);
      }
      final bodyRemaining = effectiveDeadline.difference(now());
      if (bodyRemaining <= Duration.zero) {
        await cancelStream(response.stream);
        return const BoundedFetchRejected(BoundedFetchFailure.timeout);
      }
      try {
        final bytes = await _collectBytes(
          response.stream,
          maxBytes: maxBytes,
          timeout: bodyRemaining,
          deadline: effectiveDeadline,
          clock: clock,
        );
        if (bytes == null) {
          return const BoundedFetchRejected(BoundedFetchFailure.tooLarge);
        }
        return BoundedFetchSuccess(bytes, retryAfterHeader: retryAfter);
      } on TimeoutException {
        return const BoundedFetchRejected(BoundedFetchFailure.timeout);
      } on Object {
        if (swallowStreamErrors) {
          return const BoundedFetchRejected(BoundedFetchFailure.streamError);
        }
        rethrow;
      }
    }
    return const BoundedFetchRejected(BoundedFetchFailure.tooManyRedirects);
  }

  /// Best-effort cancellation of an aborted or rejected HTTP response stream.
  static Future<void> cancelStream(http.ByteStream stream) async {
    try {
      await stream
          .listen(
            null,
            onError: (Object _, StackTrace _) {},
            cancelOnError: true,
          )
          .cancel();
    } on Object {
      // The stream may already be closed after a timeout or cancellation.
    }
  }

  static void _cancelSubscription(StreamSubscription<List<int>>? sub) {
    if (sub == null) return;
    unawaited(sub.cancel().catchError((Object _) {}));
  }

  static Future<Uint8List?> _collectBytes(
    http.ByteStream stream, {
    required int maxBytes,
    required Duration timeout,
    required DateTime deadline,
    DateTime Function()? clock,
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
      _cancelSubscription(sub);
      finishError(
        TimeoutException('HTTP response read timed out', timeout),
        StackTrace.current,
      );
    });

    try {
      sub = stream.listen(
        (chunk) {
          total += chunk.length;
          if (total > maxBytes) {
            _cancelSubscription(sub);
            finishValue(null);
            return;
          }
          if (clock != null && clock().isAfter(deadline)) {
            _cancelSubscription(sub);
            finishError(
              TimeoutException('HTTP response read timed out', timeout),
              StackTrace.current,
            );
            return;
          }
          builder.add(chunk);
        },
        onError: finishError,
        onDone: () => finishValue(builder.takeBytes()),
        cancelOnError: true,
      );
    } on Object {
      timer.cancel();
      rethrow;
    }
    if (completer.isCompleted) {
      _cancelSubscription(sub);
    }

    return completer.future;
  }
}
