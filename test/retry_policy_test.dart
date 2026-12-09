import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/itunes_metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_repository.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/services/metadata/musicbrainz_metadata_source.dart';
import 'package:bragimint/services/retry_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FlakyLyricsSource extends LyricsSource {
  _FlakyLyricsSource({required this.id, required this.onSearch, this.onFetch});

  @override
  final LyricSourceId id;
  final Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  Function(int attempt)
  onSearch;
  final Future<LyricDocument?> Function(int attempt)? onFetch;

  int searchAttempts = 0;
  int fetchAttempts = 0;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => (await searchWithDiagnostics(query, limit: limit)).candidates;

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) => onSearch(++searchAttempts);

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    final handler = onFetch;
    if (handler == null) return null;
    return handler(++fetchAttempts);
  }
}

void main() {
  group('RetryPolicy', () {
    test('uses exponential backoff and honors Retry-After headers', () async {
      var now = DateTime.utc(2026, 1, 1, 0, 0, 0);
      final delays = <Duration>[];
      var attempts = 0;
      final policy = RetryPolicy(
        maxRetries: 2,
        baseDelay: const Duration(milliseconds: 500),
        maxDelay: const Duration(seconds: 3),
        now: () => now,
        delay: (duration) async {
          delays.add(duration);
          now = now.add(duration);
        },
      );

      final result = await policy.run<String>(() async {
        attempts++;
        if (attempts == 1) {
          throw MetadataSourceHttpException(503, 'busy', null, '1');
        }
        if (attempts == 2) {
          throw MetadataSourceHttpException(
            429,
            'rate limited',
            null,
            HttpDate.format(now.add(const Duration(seconds: 2))),
          );
        }
        return 'ok';
      });

      expect(result, 'ok');
      expect(attempts, 3);
      expect(delays, const [Duration(seconds: 1), Duration(seconds: 2)]);
    });

    test(
      'fails fast when Retry-After exceeds maxDelay or overflows int64',
      () async {
        final delays = <Duration>[];
        final policy = RetryPolicy(
          maxDelay: const Duration(seconds: 3),
          delay: (duration) async => delays.add(duration),
        );

        for (final header in const ['60', '9223372036854775807']) {
          var attempts = 0;
          await expectLater(
            policy.run<void>(() async {
              attempts++;
              throw MetadataSourceHttpException(503, 'busy', null, header);
            }),
            throwsA(isA<MetadataSourceHttpException>()),
          );
          expect(attempts, 1);
        }
        expect(delays, isEmpty);
      },
    );

    test(
      'does not retry non-transient HTTP 400, FormatException, or TimeoutException',
      () async {
        final policy = RetryPolicy(delay: (_) async {});
        for (final error in <Object>[
          MetadataSourceHttpException(400, 'bad request'),
          LyricSourceHttpException(404, 'not found'),
          const FormatException('bad json'),
          TimeoutException('timed out'),
          http.RequestAbortedException(),
        ]) {
          var attempts = 0;
          await expectLater(
            policy.run<void>(() async {
              attempts++;
              throw error;
            }),
            throwsA(same(error)),
          );
          expect(attempts, 1, reason: 'must not retry ${error.runtimeType}');
        }
      },
    );

    test(
      'skips retry when remaining totalTimeout budget is too small',
      () async {
        var now = DateTime.utc(2026, 1, 1, 0, 0, 0);
        var attempts = 0;
        final policy = RetryPolicy(
          baseDelay: const Duration(milliseconds: 500),
          now: () => now,
          delay: (duration) async => now = now.add(duration),
        );

        await expectLater(
          policy.run<void>(() async {
            attempts++;
            now = now.add(const Duration(milliseconds: 1700));
            throw MetadataSourceHttpException(503, 'busy', null, '1');
          }, totalTimeout: const Duration(seconds: 2)),
          throwsA(isA<MetadataSourceHttpException>()),
        );
        expect(attempts, 1);
      },
    );
  });

  group('Repository-wide unified retry integration', () {
    test(
      'MetadataRepository retries transient 503 and ClientException across all sources',
      () async {
        var now = DateTime.utc(2026, 1, 1, 0, 0, 0);
        final delays = <Duration>[];
        var mbAttempts = 0;
        var itunesAttempts = 0;

        Future<void> fakeDelay(Duration duration) async {
          delays.add(duration);
          now = now.add(duration);
        }

        final client = MockClient((request) async {
          if (request.url.host == 'musicbrainz.org') {
            mbAttempts++;
            if (mbAttempts == 1) {
              return http.Response(
                '{"error":"busy"}',
                503,
                headers: const {'retry-after': '1'},
              );
            }
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'recordings': [
                    {'id': 'mb-1', 'title': '晴天'},
                  ],
                }),
              ),
              200,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          if (request.url.host == 'itunes.apple.com') {
            itunesAttempts++;
            if (itunesAttempts == 1) {
              throw http.ClientException('Connection reset by peer');
            }
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'results': [
                    {
                      'trackId': 99,
                      'trackName': '晴天',
                      'artistName': '周杰伦',
                      'collectionName': '叶惠美',
                    },
                  ],
                }),
              ),
              200,
              headers: const {
                'content-type': 'application/json; charset=utf-8',
              },
            );
          }
          return http.Response('unexpected', 404);
        });

        final repository = MetadataRepository(
          retryPolicy: RetryPolicy(now: () => now, delay: fakeDelay),
          sources: [
            MusicBrainzMetadataSource(
              client: client,
              minRequestInterval: const Duration(milliseconds: 1100),
              now: () => now,
              delay: fakeDelay,
            ),
            ItunesMetadataSource(client: client),
          ],
        );
        addTearDown(repository.close);

        final outcome = await repository.searchAll(
          const MetadataSearchQuery(title: '晴天', artists: ['周杰伦']),
          enabledSources: const {
            MetadataSourceId.musicbrainz,
            MetadataSourceId.itunes,
          },
        );

        expect(mbAttempts, 2);
        expect(itunesAttempts, 2);
        expect(outcome.failedSourceCount, 0);
        expect(outcome.results.map((r) => r.candidate.sourceId).toSet(), const {
          MetadataSourceId.musicbrainz,
          MetadataSourceId.itunes,
        });
        expect(delays, contains(const Duration(seconds: 1)));
      },
    );

    test(
      'LyricsRepository retries searchAll and fetchLyrics but probes health once',
      () async {
        final flakySource = _FlakyLyricsSource(
          id: LyricSourceId.lrclib,
          onSearch: (attempt) async {
            if (attempt == 1) {
              return (
                candidates: const <LyricCandidate>[],
                issue: const LyricSourceIssue(
                  state: LyricSourceHealthState.httpError,
                  statusCode: 503,
                  message: 'HTTP 503',
                  retryAfterHeader: '1',
                ),
              );
            }
            return (
              candidates: const [
                LyricCandidate(
                  sourceId: LyricSourceId.lrclib,
                  id: 'lrc-1',
                  title: '晴天',
                  artists: ['周杰伦'],
                ),
              ],
              issue: null,
            );
          },
          onFetch: (attempt) async {
            if (attempt == 1) {
              throw const SocketException('Connection reset');
            }
            return const LyricDocument(lines: []);
          },
        );

        final repository = LyricsRepository(
          retryPolicy: RetryPolicy(delay: (_) async {}),
          sources: [flakySource],
        );
        addTearDown(repository.close);

        final searchResults = await repository.searchAll(
          const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
          enabledSources: const [LyricSourceId.lrclib],
        );
        expect(flakySource.searchAttempts, 2);
        expect(searchResults, hasLength(1));

        final doc = await repository.fetchLyrics(
          searchResults.single.candidate,
        );
        expect(flakySource.fetchAttempts, 2);
        expect(doc, isNotNull);

        // Health checks must remain single-probe (no silent retry masking).
        final failingHealthSource = _FlakyLyricsSource(
          id: LyricSourceId.kuwo,
          onSearch: (_) async => (
            candidates: const <LyricCandidate>[],
            issue: const LyricSourceIssue(
              state: LyricSourceHealthState.httpError,
              statusCode: 503,
              message: 'HTTP 503',
            ),
          ),
        );
        final healthRepo = LyricsRepository(
          retryPolicy: RetryPolicy(delay: (_) async {}),
          sources: [failingHealthSource],
        );
        addTearDown(healthRepo.close);

        final diagnostics = await healthRepo.checkSourcesHealth();
        expect(failingHealthSource.searchAttempts, 1);
        expect(diagnostics[LyricSourceId.kuwo]?.statusCode, 503);
      },
    );

    test(
      'MetadataRepository retries transient cover 503 and re-checks DNS per retry',
      () async {
        final pngBytes = <int>[
          0x89,
          0x50,
          0x4e,
          0x47,
          0x0d,
          0x0a,
          0x1a,
          0x0a,
          0x00,
          0x00,
          0x00,
          0x0d,
          0x49,
          0x48,
          0x44,
          0x52,
          0x00,
          0x00,
          0x00,
          0x01,
          0x00,
          0x00,
          0x00,
          0x01,
          0x08,
          0x02,
          0x00,
          0x00,
          0x00,
          0x90,
          0x77,
          0x53,
          0xde,
          0x00,
          0x00,
          0x00,
          0x0c,
          0x49,
          0x44,
          0x41,
          0x54,
          0x08,
          0xd7,
          0x63,
          0xf8,
          0xcf,
          0xc0,
          0x00,
          0x00,
          0x03,
          0x01,
          0x01,
          0x00,
          0x18,
          0xdd,
          0x8d,
          0xb0,
          0x00,
          0x00,
          0x00,
          0x00,
          0x49,
          0x45,
          0x4e,
          0x44,
          0xae,
          0x42,
          0x60,
          0x82,
        ];
        var now = DateTime.utc(2026, 1, 1, 0, 0, 0);
        var dnsCalls = 0;
        var httpCalls = 0;
        final delays = <Duration>[];

        final repository = MetadataRepository(
          sources: const [],
          retryPolicy: RetryPolicy(
            now: () => now,
            delay: (duration) async {
              delays.add(duration);
              now = now.add(duration);
            },
          ),
          dnsLookup: (_) async {
            dnsCalls++;
            return [InternetAddress('93.184.216.34')];
          },
          client: MockClient((_) async {
            httpCalls++;
            if (httpCalls == 1) {
              return http.Response(
                'busy',
                503,
                headers: const {'retry-after': '1'},
              );
            }
            return http.Response.bytes(
              pngBytes,
              200,
              headers: const {'content-type': 'image/png'},
            );
          }),
        );
        addTearDown(repository.close);

        final result = await repository.fetchCandidateCoverResult(
          const MetadataCandidate(
            sourceId: MetadataSourceId.musicbrainz,
            id: 'cover-retry',
            title: '晴天',
            coverUrl: 'https://coverartarchive.org/release/abc/front-500',
          ),
        );

        expect(result.status, CoverFetchStatus.loaded);
        expect(result.cover, isNotNull);
        expect(httpCalls, 2);
        expect(dnsCalls, 2);
        expect(delays, const [Duration(seconds: 1)]);
      },
    );

    test(
      'LyricsRepository does not waste retries after AMLL exhausts mirrors and enters cooldown',
      () async {
        var mirrorCalls = 0;
        final delays = <Duration>[];
        final amll = AmllTtmlDbSource(
          enableDiskCache: false,
          indexUrls: const [
            'https://mirror1.example.com/index.jsonl',
            'https://mirror2.example.com/index.jsonl',
          ],
          client: MockClient((_) async {
            mirrorCalls++;
            return http.Response('busy', 503);
          }),
        );
        final repository = LyricsRepository(
          retryPolicy: RetryPolicy(delay: (d) async => delays.add(d)),
          sources: [amll],
        );
        addTearDown(repository.close);

        final results = await repository.searchAll(
          const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
          enabledSources: const [LyricSourceId.amll],
        );

        expect(results, isEmpty);
        expect(mirrorCalls, 2);
        expect(delays, isEmpty);
      },
    );
  });
}
