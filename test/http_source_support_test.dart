import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragimint/constants.dart';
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
  void close() {
    closed = true;
  }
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
  Future<NothingLyricDocument?> fetchLyrics(LyricCandidate candidate) async =>
      null;
}

typedef NothingLyricDocument = Never;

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
  group('HttpSourceSupport', () {
    test(
      'decodeJsonObject propagates FormatException while tryDecode returns null',
      () {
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
      },
    );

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
      final client = MockClient((request) async {
        hops++;
        return http.Response(
          '',
          302,
          headers: {'location': 'https://example.test/hop/$hops'},
        );
      });
      addTearDown(client.close);

      final result = await HttpSourceSupport.fetchBoundedHttps(
        client,
        Uri.parse('https://example.test/start'),
        maxBytes: 1024,
        timeout: const Duration(seconds: 5),
        maxRedirects: 2,
      );
      expect(result, isA<BoundedFetchRejected>());
      expect(
        (result as BoundedFetchRejected).reason,
        BoundedFetchFailure.tooManyRedirects,
      );
      expect(hops, 3);
    });

    test(
      'fetchBoundedHttps handles missing/whitespace Location per flag',
      () async {
        final client = MockClient(
          (_) async => http.Response(
            '',
            302,
            headers: {'location': '   ', 'retry-after': '2'},
          ),
        );
        addTearDown(client.close);

        final rejected = await HttpSourceSupport.fetchBoundedHttps(
          client,
          Uri.parse('https://example.test/start'),
          maxBytes: 1024,
          timeout: const Duration(seconds: 5),
        );
        expect(
          (rejected as BoundedFetchRejected).reason,
          BoundedFetchFailure.redirectFailed,
        );

        final asHttpError = await HttpSourceSupport.fetchBoundedHttps(
          client,
          Uri.parse('https://example.test/start'),
          maxBytes: 1024,
          timeout: const Duration(seconds: 5),
          returnRedirectWithoutLocationAsHttpError: true,
        );
        expect(
          asHttpError,
          isA<BoundedFetchHttpError>()
              .having((e) => e.statusCode, 'statusCode', 302)
              .having((e) => e.retryAfterHeader, 'retryAfterHeader', '2'),
        );
      },
    );

    test('fetchBoundedHttps rejects malformed redirect Location', () async {
      final client = MockClient(
        (_) async =>
            http.Response('', 302, headers: {'location': 'http://[::1'}),
      );
      addTearDown(client.close);

      final result = await HttpSourceSupport.fetchBoundedHttps(
        client,
        Uri.parse('https://example.test/start'),
        maxBytes: 1024,
        timeout: const Duration(seconds: 5),
      );
      expect(
        (result as BoundedFetchRejected).reason,
        BoundedFetchFailure.redirectFailed,
      );
    });

    test(
      'fetchBoundedHttps rejects oversized streamed body and cancels',
      () async {
        var cancelled = false;
        final client = MockClient.streaming((request, _) async {
          final controller = StreamController<List<int>>(
            onCancel: () {
              cancelled = true;
            },
          );
          controller.add([1, 2, 3, 4]);
          controller.add([5, 6, 7, 8]);
          return http.StreamedResponse(controller.stream, 200);
        });
        addTearDown(client.close);

        final result = await HttpSourceSupport.fetchBoundedHttps(
          client,
          Uri.parse('https://example.test/big'),
          maxBytes: 5,
          timeout: const Duration(seconds: 5),
        );
        expect(
          (result as BoundedFetchRejected).reason,
          BoundedFetchFailure.tooLarge,
        );
        expect(cancelled, isTrue);
      },
    );

    test('fetchBoundedHttps returns timeout on stalled body read', () async {
      var cancelled = false;
      final client = MockClient.streaming((request, _) async {
        final controller = StreamController<List<int>>(
          onCancel: () {
            cancelled = true;
          },
        );
        return http.StreamedResponse(controller.stream, 200);
      });
      addTearDown(client.close);

      final result = await HttpSourceSupport.fetchBoundedHttps(
        client,
        Uri.parse('https://example.test/slow'),
        maxBytes: 1024,
        timeout: const Duration(milliseconds: 30),
      );
      expect(
        (result as BoundedFetchRejected).reason,
        BoundedFetchFailure.timeout,
      );
      expect(cancelled, isTrue);
    });

    test(
      'fetchBoundedHttps honors fake clock deadline during streaming',
      () async {
        var now = DateTime(2026, 1, 1);
        final client = MockClient.streaming((request, _) async {
          Stream<List<int>> body() async* {
            yield [1, 2];
            now = now.add(const Duration(seconds: 10));
            yield [3, 4];
          }

          return http.StreamedResponse(body(), 200);
        });
        addTearDown(client.close);

        final result = await HttpSourceSupport.fetchBoundedHttps(
          client,
          Uri.parse('https://example.test/clock'),
          maxBytes: 1024,
          timeout: const Duration(seconds: 5),
          clock: () => now,
        );
        expect(
          (result as BoundedFetchRejected).reason,
          BoundedFetchFailure.timeout,
        );
      },
    );

    test('fetchBoundedHttps respects swallowStreamErrors flag', () async {
      final client = MockClient.streaming((request, _) async {
        return http.StreamedResponse(
          Stream<List<int>>.error(const SocketException('reset')),
          200,
        );
      });
      addTearDown(client.close);

      await expectLater(
        HttpSourceSupport.fetchBoundedHttps(
          client,
          Uri.parse('https://example.test/err'),
          maxBytes: 1024,
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<SocketException>()),
      );

      final swallowed = await HttpSourceSupport.fetchBoundedHttps(
        client,
        Uri.parse('https://example.test/err'),
        maxBytes: 1024,
        timeout: const Duration(seconds: 5),
        swallowStreamErrors: true,
      );
      expect(
        (swallowed as BoundedFetchRejected).reason,
        BoundedFetchFailure.streamError,
      );
    });

    test('cancelStream swallows stream errors and onCancel failures', () async {
      final controller = StreamController<List<int>>(
        onCancel: () => Future<void>.error(StateError('cancel failed')),
      );
      controller.addError(const SocketException('broken'));
      await HttpSourceSupport.cancelStream(http.ByteStream(controller.stream));
    });

    test(
      'fetchBoundedHttps rethrows sync listen error without leaking timer',
      () async {
        final raw = StreamController<List<int>>().stream;
        raw.listen((_) {});
        final client = MockClient.streaming(
          (_, _) async => http.StreamedResponse(raw, 200),
        );
        addTearDown(client.close);

        await expectLater(
          HttpSourceSupport.fetchBoundedHttps(
            client,
            Uri.parse('https://example.test/reused-stream'),
            maxBytes: 1024,
            timeout: const Duration(milliseconds: 20),
          ),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('HTTP source client ownership', () {
    test(
      'HttpLyricsSource and HttpMetadataSource do not close injected clients',
      () {
        final lyricsClient = _TrackingClient();
        final metadataClient = _TrackingClient();
        _TestLyricsSource(client: lyricsClient).close();
        _TestMetadataSource(client: metadataClient).close();
        expect(lyricsClient.closed, isFalse);
        expect(metadataClient.closed, isFalse);
      },
    );
  });
}
