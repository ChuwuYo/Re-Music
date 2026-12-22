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
    bool returnRedirectWithoutLocationAsHttpError = false,
    bool swallowStreamErrors = false,
  }) {
    addTearDown(client.close);
    return HttpSourceSupport.fetchBoundedHttps(
      client,
      Uri.parse(url),
      maxBytes: maxBytes,
      timeout: timeout,
      maxRedirects: maxRedirects,
      clock: clock,
      returnRedirectWithoutLocationAsHttpError:
          returnRedirectWithoutLocationAsHttpError,
      swallowStreamErrors: swallowStreamErrors,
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

    test('fetchBoundedHttps cancels oversized and stalled streams', () async {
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
        final raw = StreamController<List<int>>().stream..listen((_) {});
        final client = MockClient.streaming(
          (_, _) async => http.StreamedResponse(raw, 200),
        );
        await expectLater(
          fetch(client, timeout: const Duration(milliseconds: 20)),
          throwsA(isA<StateError>()),
        );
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
