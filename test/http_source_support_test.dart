import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _TrackingClient extends http.BaseClient {
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(const Stream.empty(), 200);

  @override
  void close() => closed = true;
}

class _TestLyricsSource extends HttpLyricsSource {
  _TestLyricsSource({super.client});

  @override
  LyricSourceId get id => LyricSourceId.lrclib;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => const [];

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async => null;
}

class _TestMetadataSource extends HttpMetadataSource {
  _TestMetadataSource({super.client});

  @override
  MetadataSourceId get id => MetadataSourceId.itunes;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) async => const [];
}

void main() {
  Future<BoundedFetchResult> fetch(
    http.Client client, {
    String url = 'https://example.test/start',
    int maxBytes = 1024,
    Duration timeout = const Duration(seconds: 5),
    int maxRedirects = AppConstants.metadataCoverMaxRedirects,
    DateTime Function()? clock,
    DateTime? deadline,
    bool returnRedirectWithoutLocationAsHttpError = false,
    bool swallowStreamErrors = false,
    FutureOr<bool> Function(Uri, DateTime, DateTime Function())? validateUri,
  }) {
    addTearDown(client.close);
    return HttpSourceSupport.fetchBoundedHttps(
      client,
      Uri.parse(url),
      maxBytes: maxBytes,
      timeout: timeout,
      maxRedirects: maxRedirects,
      clock: clock,
      deadline: deadline,
      returnRedirectWithoutLocationAsHttpError:
          returnRedirectWithoutLocationAsHttpError,
      swallowStreamErrors: swallowStreamErrors,
      validateUri: validateUri,
    );
  }

  void expectRejected(BoundedFetchResult result, BoundedFetchFailure reason) {
    expect(
      result,
      isA<BoundedFetchRejected>().having((r) => r.reason, 'reason', reason),
    );
  }

  group('HttpSourceSupport', () {
    test('JSON helpers preserve FormatException semantics', () {
      final invalid = utf8.encode('{bad');
      expect(
        () => HttpSourceSupport.decodeJsonObject(invalid),
        throwsA(isA<FormatException>()),
      );
      expect(HttpSourceSupport.tryDecodeJsonObject(invalid), isNull);
      expect(HttpSourceSupport.decodeJsonObject(utf8.encode('[]')), isNull);
      expect(HttpSourceSupport.decodeJsonObject(utf8.encode('{"ok":1}')), {
        'ok': 1,
      });
    });

    test('ensureOk throws SourceHttpException with retry-after header', () {
      final uri = Uri.parse('https://example.test/api');
      expect(
        () => HttpSourceSupport.ensureOk(
          http.Response('busy', 503, headers: {'retry-after': '4'}),
          'boom',
          uri,
        ),
        throwsA(
          isA<SourceHttpException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message', 'boom')
              .having((e) => e.uri, 'uri', uri)
              .having((e) => e.retryAfterHeader, 'retryAfterHeader', '4'),
        ),
      );
    });

    test('fetchBoundedHttps enforces maxRedirects', () async {
      var hops = 0;
      final client = MockClient((_) async {
        hops++;
        return http.Response(
          '',
          302,
          headers: {'location': 'https://example.test/hop/$hops'},
        );
      });
      expectRejected(
        await fetch(client, maxRedirects: 2),
        BoundedFetchFailure.tooManyRedirects,
      );
      expect(hops, 3);
    });

    test(
      'fetchBoundedHttps handles blank and malformed Location headers',
      () async {
        http.Response blankRedirect() => http.Response(
          '',
          302,
          headers: const {'location': '   ', 'retry-after': '2'},
        );
        expectRejected(
          await fetch(MockClient((_) async => blankRedirect())),
          BoundedFetchFailure.redirectFailed,
        );
        expect(
          await fetch(
            MockClient((_) async => blankRedirect()),
            returnRedirectWithoutLocationAsHttpError: true,
          ),
          isA<BoundedFetchHttpError>()
              .having((e) => e.statusCode, 'statusCode', 302)
              .having((e) => e.retryAfterHeader, 'retryAfterHeader', '2'),
        );
        expectRejected(
          await fetch(
            MockClient(
              (_) async =>
                  http.Response('', 302, headers: {'location': 'http://[::1'}),
            ),
          ),
          BoundedFetchFailure.redirectFailed,
        );
      },
    );

    test('isRetryableHttpStatus covers 408, 429, and 5xx', () {
      for (final code in const [408, 429, 500, 503, 505]) {
        expect(HttpSourceSupport.isRetryableHttpStatus(code), isTrue);
      }
      for (final code in const [200, 400, 403, 404, 410]) {
        expect(HttpSourceSupport.isRetryableHttpStatus(code), isFalse);
      }
    });

    test(
      'fetchBoundedHttps rejects non-HTTPS, unsafeUri, and non-200',
      () async {
        var sent = false;
        final neverCalled = MockClient((_) async {
          sent = true;
          return http.Response('ok', 200);
        });
        expectRejected(
          await fetch(neverCalled, url: 'http://example.test/insecure'),
          BoundedFetchFailure.unsafeUri,
        );
        expectRejected(
          await fetch(neverCalled, validateUri: (_, _, _) => false),
          BoundedFetchFailure.unsafeUri,
        );
        expectRejected(
          await fetch(
            neverCalled,
            deadline: DateTime.now().subtract(const Duration(seconds: 1)),
          ),
          BoundedFetchFailure.timeout,
        );
        expect(sent, isFalse);

        expectRejected(
          await fetch(
            MockClient(
              (_) async => http.Response(
                '',
                302,
                headers: const {'location': 'http://example.test/downgrade'},
              ),
            ),
          ),
          BoundedFetchFailure.unsafeUri,
        );

        expect(
          await fetch(
            MockClient(
              (_) async => http.Response(
                'busy',
                503,
                headers: const {'retry-after': '9'},
              ),
            ),
          ),
          isA<BoundedFetchHttpError>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.retryAfterHeader, 'retryAfterHeader', '9'),
        );

        final slowSend = MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return http.Response('late', 200);
        });
        expectRejected(
          await fetch(slowSend, timeout: const Duration(milliseconds: 20)),
          BoundedFetchFailure.timeout,
        );

        // Late StreamedResponse arriving after send timeout must be cancelled.
        var lateCancelled = false;
        final lateSendGate = Completer<http.StreamedResponse>();
        final lateClient = MockClient.streaming((_, _) => lateSendGate.future);
        expectRejected(
          await fetch(lateClient, timeout: const Duration(milliseconds: 20)),
          BoundedFetchFailure.timeout,
        );
        final lateController = StreamController<List<int>>(
          onCancel: () => lateCancelled = true,
        );
        lateSendGate.complete(
          http.StreamedResponse(lateController.stream, 200),
        );
        await Future<void>.delayed(Duration.zero);
        expect(lateCancelled, isTrue);

        // Late send error after timeout must not leak an unhandled exception.
        final lateErrorGate = Completer<http.StreamedResponse>();
        final lateErrorClient = MockClient.streaming(
          (_, _) => lateErrorGate.future,
        );
        expectRejected(
          await fetch(
            lateErrorClient,
            timeout: const Duration(milliseconds: 20),
          ),
          BoundedFetchFailure.timeout,
        );
        lateErrorGate.completeError(const SocketException('late failure'));
        await Future<void>.delayed(Duration.zero);
      },
    );

    test('fetchBoundedHttps cancels oversized and stalled streams', () async {
      var headerCancelled = false;
      final tooLongHeader = MockClient.streaming((_, _) async {
        final controller = StreamController<List<int>>(
          onCancel: () => headerCancelled = true,
        );
        return http.StreamedResponse(controller.stream, 200, contentLength: 10);
      });
      expectRejected(
        await fetch(tooLongHeader, maxBytes: 5),
        BoundedFetchFailure.tooLarge,
      );
      expect(headerCancelled, isTrue);

      var oversizedCancelled = false;
      final oversized = MockClient.streaming((_, _) async {
        final controller =
            StreamController<List<int>>(
                onCancel: () => oversizedCancelled = true,
              )
              ..add([1, 2, 3, 4])
              ..add([5, 6, 7, 8]);
        return http.StreamedResponse(controller.stream, 200);
      });
      expectRejected(
        await fetch(oversized, maxBytes: 5),
        BoundedFetchFailure.tooLarge,
      );
      expect(oversizedCancelled, isTrue);

      var stalledCancelled = false;
      final stalled = MockClient.streaming((_, _) async {
        final controller = StreamController<List<int>>(
          onCancel: () => stalledCancelled = true,
        );
        return http.StreamedResponse(controller.stream, 200);
      });
      expectRejected(
        await fetch(stalled, timeout: const Duration(milliseconds: 30)),
        BoundedFetchFailure.timeout,
      );
      expect(stalledCancelled, isTrue);
    });

    test(
      'fetchBoundedHttps honors fake clock deadline during streaming',
      () async {
        var now = DateTime(2026, 1, 1);
        final client = MockClient.streaming((_, _) async {
          Stream<List<int>> body() async* {
            yield [1, 2];
            now = now.add(const Duration(seconds: 10));
            yield [3, 4];
          }

          return http.StreamedResponse(body(), 200);
        });
        expectRejected(
          await fetch(client, clock: () => now),
          BoundedFetchFailure.timeout,
        );
      },
    );

    test('fetchBoundedHttps respects swallowStreamErrors flag', () async {
      http.Client errorClient() => MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          Stream<List<int>>.error(const SocketException('reset')),
          200,
        ),
      );
      await expectLater(fetch(errorClient()), throwsA(isA<SocketException>()));
      expectRejected(
        await fetch(errorClient(), swallowStreamErrors: true),
        BoundedFetchFailure.streamError,
      );
    });

    test('cancelStream swallows stream errors and onCancel failures', () async {
      final controller = StreamController<List<int>>(
        onCancel: () => Future<void>.error(StateError('cancel failed')),
      )..addError(const SocketException('broken'));
      await HttpSourceSupport.cancelStream(http.ByteStream(controller.stream));
    });

    test(
      'fetchBoundedHttps rethrows sync listen error without leaking timer',
      () async {
        final rawController = StreamController<List<int>>();
        addTearDown(rawController.close);
        final raw = rawController.stream..listen((_) {});
        final client = MockClient.streaming(
          (_, _) async => http.StreamedResponse(raw, 200),
        );
        final createdTimers = <Timer>[];
        await runZoned(
          () => expectLater(
            fetch(client, timeout: const Duration(milliseconds: 20)),
            throwsA(isA<StateError>()),
          ),
          zoneSpecification: ZoneSpecification(
            createTimer: (self, parent, zone, duration, callback) {
              final timer = parent.createTimer(zone, duration, callback);
              createdTimers.add(timer);
              return timer;
            },
          ),
        );
        expect(createdTimers, isNotEmpty);
        expect(createdTimers.every((t) => !t.isActive), isTrue);
      },
    );
  });

  test(
    'HttpLyricsSource and HttpMetadataSource keep injected clients open',
    () {
      final lyricsClient = _TrackingClient();
      final metadataClient = _TrackingClient();
      _TestLyricsSource(client: lyricsClient).close();
      _TestMetadataSource(client: metadataClient).close();
      expect(lyricsClient.closed, isFalse);
      expect(metadataClient.closed, isFalse);
    },
  );
}
