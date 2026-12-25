import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/bounded_zlib.dart';
import 'package:bragimint/services/lyrics/krc_decryptor.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

import 'support/http_fixtures.dart';

String _encryptKrc(String text) {
  final compressed = zlib.encode(utf8.encode(text));
  final bytes = [...'krc1'.codeUnits];
  for (var i = 0; i < compressed.length; i++) {
    bytes.add(
      compressed[i] ^
          AppConstants.krcDecryptKey[i % AppConstants.krcDecryptKey.length],
    );
  }
  return base64.encode(bytes);
}

String _languagePayload() {
  return base64.encode(
    utf8.encode(
      jsonEncode({
        'content': [
          {
            'type': 1,
            'lyricContent': [
              [' translation '],
            ],
          },
          {
            'type': 0,
            'lyricContent': [
              [' ro ', '', 'man '],
            ],
          },
        ],
      }),
    ),
  );
}

const _krcText =
    '[ti:Encrypted]\n[language:LANGUAGE]\n'
    '[1000,2000]<0,500,0>Hel<500,700,0>lo';

const _ttml =
    '<tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>'
    '<p begin="1s" end="3s">'
    '<span begin="1s" end="1.5s">Hel</span><span begin="1.5s" end="2s">lo</span>'
    '<span ttm:role="x-bg" begin="1.2s" end="2s">'
    '<span begin="1.2s" end="1.5s">Back</span>'
    '<span ttm:role="x-translation">背景</span></span>'
    '<span ttm:role="x-translation">Hello translation</span>'
    '<span ttm:role="x-roman">hello roman</span>'
    '</p></div></body></tt>';

String _indexEntry(
  String file, {
  String title = 'Hello',
  String artist = 'Artist',
}) {
  return jsonEncode({
    'metadata': [
      [
        'album',
        ['Album'],
      ],
      [
        'artists',
        [artist],
      ],
      [
        'musicName',
        [title],
      ],
    ],
    'rawLyricFile': file,
  });
}

void main() {
  group('KrcDecryptor', () {
    test('round-trips synthesized krc1 payload and strips UTF-8 BOM', () {
      final encoded = _encryptKrc('\uFEFF[ti:测试]\n[1000,2000]你好');
      expect(KrcDecryptor.hasKrcHeader(base64.decode(encoded)), isTrue);
      expect(
        KrcDecryptor.decryptBase64(' \n$encoded\t'),
        '[ti:测试]\n[1000,2000]你好',
      );
      expect(
        KrcDecryptor.decryptBytes(base64.decode(encoded)),
        '[ti:测试]\n[1000,2000]你好',
      );
    });

    test('rejects invalid magic, empty payload and corrupt zlib', () {
      expect(KrcDecryptor.hasKrcHeader('krc'.codeUnits), isFalse);
      expect(
        () => KrcDecryptor.decryptBytes('nope'.codeUnits),
        throwsFormatException,
      );
      expect(
        () => KrcDecryptor.decryptBytes('krc1'.codeUnits),
        throwsFormatException,
      );
      expect(
        () => KrcDecryptor.decryptBytes([...'krc1'.codeUnits, 1, 2, 3]),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('Failed to decompress KRC payload'),
          ),
        ),
      );
    });

    test('boundedZlibDecode enforces maxOutputBytes and blocks KRC bombs', () {
      expect(
        () => boundedZlibDecode(const [], maxOutputBytes: 0),
        throwsArgumentError,
      );
      final exact = zlib.encode(List<int>.filled(64, 0x41));
      expect(boundedZlibDecode(exact, maxOutputBytes: 64).length, 64);
      expect(
        () => boundedZlibDecode(exact, maxOutputBytes: 63),
        throwsFormatException,
      );

      final bombCompressed = zlib.encode(
        List<int>.filled(AppConstants.lyricTextMaxBytes + 1024, 0),
      );
      final xored = <int>[
        for (var i = 0; i < bombCompressed.length; i++)
          bombCompressed[i] ^
              AppConstants.krcDecryptKey[i % AppConstants.krcDecryptKey.length],
      ];
      expect(
        () => KrcDecryptor.decryptBytes([...'krc1'.codeUnits, ...xored]),
        throwsFormatException,
      );
    });
  });

  group('KugouLyricsSource', () {
    test(
      'searches songs, selects verbatim highest score and decrypts KRC',
      () async {
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          if (request.url.host == 'mobilecdn.kugou.com') {
            expect(request.url.scheme, 'http');
            expect(request.url.queryParameters, {
              'format': 'json',
              'keyword': 'Hello Artist',
              'page': '1',
              'pagesize': '5',
              'showtype': '1',
            });
            return jsonHttpResponse({
              'status': 1,
              'errcode': 0,
              'data': {
                'info': [
                  {
                    'songname': ' Hello ',
                    'singername': ' Artist 、 Duet 、 ',
                    'album_name': ' Album ',
                    'duration': 123,
                    'hash': 'song-hash',
                    'album_audio_id': 32100650,
                  },
                ],
              },
            });
          }
          if (request.url.host == 'lyrics.kugou.com') {
            if (request.url.path == '/search') {
              expect(
                request.url.queryParameters['keyword'],
                'Artist、Duet - Hello',
              );
              expect(request.url.queryParameters['duration'], '123000');
              expect(request.url.queryParameters['hash'], 'song-hash');
              return jsonHttpResponse({
                'proposal': 'plain-best',
                'candidates': [
                  {
                    'id': 'verbatim-low',
                    'accesskey': 'a',
                    'krctype': 2,
                    'contenttype': 1,
                    'score': 1,
                  },
                  {
                    'id': 'verbatim-high',
                    'accesskey': 'b',
                    'krctype': 2,
                    'contenttype': 1,
                    'score': 99,
                  },
                  {
                    'id': 'plain-best',
                    'accesskey': 'c',
                    'krctype': 1,
                    'contenttype': 2,
                    'score': 999,
                  },
                  {
                    'id': 'proposal',
                    'accesskey': 'd',
                    'krctype': 2,
                    'contenttype': 1,
                    'score': 99,
                  },
                ],
              });
            }
            expect(request.url.path, '/download');
            expect(request.url.queryParameters['id'], 'verbatim-high');
            expect(request.url.queryParameters['accesskey'], 'b');
            expect(request.url.queryParameters['fmt'], 'krc');
            return jsonHttpResponse({
              'content': _encryptKrc(
                _krcText.replaceFirst('LANGUAGE', _languagePayload()),
              ),
              'contenttype': 1,
            });
          }
          throw StateError('Unexpected host ${request.url.host}');
        });
        final source = KugouLyricsSource(client: client);
        final results = await source.search(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Artist'],
            durationMs: 123000,
          ),
          limit: 5,
        );
        expect(results.single.id, 'song-hash');
        expect(results.single.artists, ['Artist', 'Duet']);
        expect(results.single.album, 'Album');
        expect(results.single.durationMs, 123000);
        expect(results.single.extra['album_audio_id'], '32100650');
        final doc = await source.fetchLyrics(results.single);
        expect(doc, isNotNull);
        expect(doc!.metadata.rawFormat, LyricFormat.krc);
        expect(doc.lines.single.originalText, 'Hello');
        expect(doc.lines.single.translationText, 'translation');
        expect(doc.lines.single.romanizationText, 'ro man');
        expect(requests, hasLength(3));
      },
    );

    test('handles plain contenttype 2 without KRC decryption', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/download') {
          return jsonHttpResponse({
            'content': base64.encode(utf8.encode('[00:01.00]plain text')),
            'contenttype': 2,
          });
        }
        return jsonHttpResponse({
          'candidates': [
            {'id': 'lyric', 'accesskey': 'key', 'krctype': 2, 'contenttype': 2},
          ],
        });
      });
      final source = KugouLyricsSource(client: client);
      final doc = await source.fetchLyrics(
        const LyricCandidate(
          sourceId: LyricSourceId.kugou,
          id: 'song',
          title: 'Title',
          extra: {'lyricId': 'lyric', 'accesskey': 'key'},
        ),
      );
      expect(doc!.metadata.rawFormat, LyricFormat.lineLrc);
      expect(doc.lines.single.originalText, 'plain text');
    });

    test('falls back to lyric search when mobile CDN fails', () async {
      final hosts = <String>[];
      final source = KugouLyricsSource(
        client: MockClient((request) async {
          hosts.add(request.url.host);
          if (request.url.host == 'mobilecdn.kugou.com') {
            return http.Response('unavailable', 503);
          }
          expect(request.url.queryParameters['ver'], '1');
          expect(request.url.queryParameters['man'], 'yes');
          expect(request.url.queryParameters['client'], 'pc');
          return jsonHttpResponse({
            'candidates': [
              {
                'id': '42',
                'song': 'Hello',
                'singer': 'Artist、Duet',
                'accesskey': 'key',
                'duration': 269000,
                'krctype': 2,
              },
            ],
          });
        }),
      );
      final results = await source.search(
        const LyricSearchQuery(
          title: 'Hello',
          artists: ['Artist'],
          durationMs: 269000,
        ),
      );
      expect(hosts, ['mobilecdn.kugou.com', 'lyrics.kugou.com']);
      expect(results.single.id, '42');
      expect(results.single.durationMs, 269000);
      expect(results.single.extra, {'lyricId': '42', 'accesskey': 'key'});
      expect(results.single.hasVerbatimHint, isTrue);
    });

    test('returns null for malformed or error responses', () async {
      final malformed = KugouLyricsSource(
        client: MockClient((_) async => http.Response('{bad json', 200)),
      );
      expect(
        await malformed.search(const LyricSearchQuery(title: 'Hello')),
        isEmpty,
      );
      final missing = KugouLyricsSource(
        client: MockClient((request) async {
          if (request.url.path == '/search') {
            return jsonHttpResponse({
              'candidates': [
                {'id': '1', 'accesskey': 'a'},
              ],
            });
          }
          return jsonHttpResponse({'content': ''});
        }),
      );
      expect(
        await missing.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.kugou,
            id: '1',
            title: 'Hello',
          ),
        ),
        isNull,
      );
      final notFound = KugouLyricsSource(
        client: MockClient((_) async => http.Response('missing', 404)),
      );
      expect(
        await notFound.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.kugou,
            id: '1',
            title: 'Hello',
          ),
        ),
        isNull,
      );
      final retryableError = KugouLyricsSource(
        client: MockClient(
          (_) async =>
              http.Response('error', 500, headers: {'retry-after': '3'}),
        ),
      );
      await expectLater(
        retryableError.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.kugou,
            id: '1',
            title: 'Hello',
          ),
        ),
        throwsA(
          isA<SourceHttpException>()
              .having((e) => e.statusCode, 'statusCode', 500)
              .having((e) => e.retryAfterHeader, 'retryAfterHeader', '3'),
        ),
      );
    });

    test(
      'preserves primary mobile CDN HTTP error when lyric search fallback returns empty',
      () async {
        final source = KugouLyricsSource(
          client: MockClient((request) async {
            if (request.url.host.contains('mobilecdn')) {
              return http.Response(
                'rate limited',
                429,
                headers: {'retry-after': '5'},
              );
            }
            return jsonHttpResponse({'candidates': []});
          }),
        );
        final result = await source.searchWithDiagnostics(
          const LyricSearchQuery(title: 'Hello'),
        );
        expect(result.candidates, isEmpty);
        expect(result.issue?.state, LyricSourceHealthState.httpError);
        expect(result.issue?.statusCode, 429);
        expect(result.issue?.retryAfterHeader, '5');
      },
    );

    test(
      'fetchLyrics throws SourceHttpException when download stage returns 503',
      () async {
        final source = KugouLyricsSource(
          client: MockClient(
            (_) async =>
                http.Response('busy', 503, headers: {'retry-after': '7'}),
          ),
        );
        await expectLater(
          source.fetchLyrics(
            const LyricCandidate(
              sourceId: LyricSourceId.kugou,
              id: '1',
              title: 'Hello',
              extra: {'lyricId': '10', 'accesskey': 'abc'},
            ),
          ),
          throwsA(
            isA<SourceHttpException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having((e) => e.retryAfterHeader, 'retryAfterHeader', '7'),
          ),
        );
      },
    );
  });

  group('AmllTtmlDbSource', () {
    test(
      'skips malformed records, scores matches and prefers newest revisions',
      () async {
        final body = [
          'not json',
          _indexEntry('100-old.ttml'),
          _indexEntry('300-new.ttml'),
          _indexEntry('200-new.ttml'),
          _indexEntry('../unsafe.ttml'),
          jsonEncode({'metadata': [], 'rawLyricFile': 'bad/name.ttml'}),
          _indexEntry('400-other.ttml', title: 'Unrelated', artist: 'Other'),
        ].join('\n');
        final source = AmllTtmlDbSource(
          client: MockClient((_) async => http.Response(body, 200)),
          indexUrls: ['https://primary.test/index.jsonl'],
          rawLyricBaseUrls: ['https://raw.test/'],
          enableDiskCache: false,
        );
        final results = await source.search(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Artist'],
            album: 'Album',
            durationMs: 3000,
          ),
          limit: 2,
        );
        expect(results.map((candidate) => candidate.id), [
          '300-new.ttml',
          '200-new.ttml',
        ]);
        expect(results.first.extra['timestampMs'], '300');
        expect(results.first.hasVerbatimHint, isTrue);
      },
    );

    test('falls back across index and raw TTML mirrors', () async {
      final requested = <String>[];
      final source = AmllTtmlDbSource(
        client: MockClient((request) async {
          requested.add(request.url.toString());
          if (request.url.host == 'index-primary.test') {
            return http.Response('bad', 503);
          }
          if (request.url.host == 'index-mirror.test') {
            return http.Response(_indexEntry('100-song.ttml'), 200);
          }
          if (request.url.host == 'raw-primary.test') {
            return http.Response('missing', 404);
          }
          expect(request.url.path, '/100-song.ttml');
          return http.Response.bytes(utf8.encode(_ttml), 200);
        }),
        indexUrls: [
          'https://index-primary.test/index',
          'https://index-mirror.test/index',
        ],
        rawLyricBaseUrls: [
          'https://raw-primary.test/',
          'https://raw-mirror.test/',
        ],
        enableDiskCache: false,
      );
      final candidates = await source.search(
        const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
      );
      final doc = await source.fetchLyrics(candidates.single);
      expect(doc, isNotNull);
      expect(doc!.metadata.rawFormat, LyricFormat.ttml);
      expect(doc.lines, hasLength(2));
      expect(doc.lines.first.originalText, 'Hello');
      expect(doc.lines.first.translationText, 'Hello translation');
      expect(doc.lines.first.romanizationText, 'hello roman');
      expect(doc.lines.last.isBackgroundVocal, isTrue);
      expect(doc.lines.last.originalText, 'Back');
      expect(doc.lines.last.translationText, '背景');
      expect(requested.where((url) => url.contains('index')), hasLength(2));
      expect(requested.where((url) => url.contains('raw-')), hasLength(2));
    });

    test(
      'deduplicates concurrent index loads and honors in-memory TTL',
      () async {
        var requestCount = 0;
        final completer = Completer<String>();
        final source = AmllTtmlDbSource(
          client: MockClient((_) async {
            requestCount++;
            return http.Response(await completer.future, 200);
          }),
          indexUrls: ['https://index.test/index'],
          rawLyricBaseUrls: ['https://raw.test/'],
          enableDiskCache: false,
        );
        final first = source.search(const LyricSearchQuery(title: 'Hello'));
        final second = source.search(const LyricSearchQuery(title: 'Hello'));
        await Future<void>.delayed(Duration.zero);
        expect(requestCount, 1);
        completer.complete(_indexEntry('100-song.ttml'));
        expect(await first, hasLength(1));
        expect(await second, hasLength(1));
        await source.search(const LyricSearchQuery(title: 'Hello'));
        expect(requestCount, 1);
      },
    );

    test('applies failure cooldown without repeated mirror requests', () async {
      var now = DateTime(2026);
      var requestCount = 0;
      final source = AmllTtmlDbSource(
        client: MockClient((_) async {
          requestCount++;
          return http.Response('failed', 503);
        }),
        indexUrls: ['https://one.test/index', 'https://two.test/index'],
        rawLyricBaseUrls: ['https://raw.test/'],
        enableDiskCache: false,
        failureCooldown: const Duration(seconds: 60),
        clock: () => now,
      );
      expect(
        await source.search(const LyricSearchQuery(title: 'Hello')),
        isEmpty,
      );
      expect(requestCount, 2);
      now = now.add(const Duration(seconds: 30));
      expect(
        await source.search(const LyricSearchQuery(title: 'Hello')),
        isEmpty,
      );
      expect(requestCount, 2);
      now = now.add(const Duration(seconds: 31));
      expect(
        await source.search(const LyricSearchQuery(title: 'Hello')),
        isEmpty,
      );
      expect(requestCount, 4);
    });

    test(
      'rejects traversal and unsafe candidate filenames before I/O',
      () async {
        var requests = 0;
        final source = AmllTtmlDbSource(
          client: MockClient((_) async {
            requests++;
            return http.Response.bytes(utf8.encode(_ttml), 200);
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const ['https://raw.test/'],
          enableDiskCache: false,
        );
        for (final id in ['../secret', 'a/b', r'a\b', '', 'song..ttml']) {
          expect(
            await source.fetchLyrics(
              LyricCandidate(
                sourceId: LyricSourceId.amll,
                id: id,
                title: 'Hello',
              ),
            ),
            isNull,
          );
        }
        expect(requests, 0);
      },
    );

    test('writes and reuses an isolated disk cache', () async {
      final directory = await Directory.systemTemp.createTemp(
        'BragiMint-amll-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cacheFile = File('${directory.path}/nested/index.jsonl');
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response(_indexEntry('100-song.ttml'), 200);
      });
      final options = AmllTtmlDbSource(
        client: client,
        indexUrls: const ['https://index.test/index'],
        rawLyricBaseUrls: const ['https://raw.test/'],
        cacheFile: cacheFile,
      );
      expect(
        await options.search(
          const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
        ),
        hasLength(1),
      );
      expect(await cacheFile.exists(), isTrue);

      final secondClient = MockClient((_) async {
        requests++;
        return http.Response('', 500);
      });
      final cached = AmllTtmlDbSource(
        client: secondClient,
        indexUrls: const ['https://index.test/index'],
        rawLyricBaseUrls: const ['https://raw.test/'],
        cacheFile: cacheFile,
      );
      expect(
        await cached.search(
          const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
        ),
        hasLength(1),
      );
      expect(requests, 1);

      // Expired disk cache refreshes from network.
      final expiredClock = DateTime.now().add(const Duration(hours: 25));
      var refreshRequests = 0;
      final refreshed = AmllTtmlDbSource(
        client: MockClient((_) async {
          refreshRequests++;
          return http.Response(_indexEntry('200-fresh.ttml'), 200);
        }),
        indexUrls: const ['https://index.test/index'],
        rawLyricBaseUrls: const ['https://raw.test/'],
        cacheFile: cacheFile,
        clock: () => expiredClock,
      );
      final freshResults = await refreshed.search(
        const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
      );
      expect(refreshRequests, 1);
      expect(freshResults.single.id, '200-fresh.ttml');
    });

    test(
      'rejects heavily corrupted disk cache and falls back to network, backfilling metadata',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('amll_corrupt_');
        addTearDown(() => tempDir.delete(recursive: true));
        final cacheFile = File(p.join(tempDir.path, 'index.jsonl'));
        await cacheFile.writeAsString(
          '${_indexEntry('100-old.ttml')}\n'
          '{corrupt1\n{corrupt2\n{corrupt3\n{corrupt4\n',
        );

        var networkHits = 0;
        final source = AmllTtmlDbSource(
          client: MockClient((request) async {
            if (request.url.path.endsWith('/index')) {
              networkHits++;
              return http.Response(_indexEntry('200-net.ttml'), 200);
            }
            return http.Response(
              '<tt><body><div><p begin="1s" end="2s">Hi</p></div></body></tt>',
              200,
            );
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const ['https://raw.test/'],
          cacheFile: cacheFile,
        );
        final results = await source.search(
          const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
        );
        expect(networkHits, 1);
        expect(results.single.id, '200-net.ttml');

        final doc = await source.fetchLyrics(results.single);
        expect(doc, isNotNull);
        expect(doc!.metadata.title, 'Hello');
        expect(doc.metadata.artist, 'Artist');
      },
    );

    test(
      'falls back to expired disk index cache when all mirrors fail',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('amll_stale_');
        addTearDown(() => tempDir.delete(recursive: true));
        final cacheFile = File(p.join(tempDir.path, 'index.jsonl'));
        await cacheFile.writeAsString('${_indexEntry('100-stale.ttml')}\n');

        var mirrorHits = 0;
        final source = AmllTtmlDbSource(
          client: MockClient((_) async {
            mirrorHits++;
            return http.Response('unavailable', 503);
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const ['https://raw.test/'],
          cacheFile: cacheFile,
          cacheTtl: const Duration(hours: 1),
          clock: () => DateTime.now().add(const Duration(hours: 48)),
        );
        final results = await source.search(
          const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
        );
        expect(mirrorHits, 1);
        expect(results.single.id, '100-stale.ttml');

        // Within failureCooldown, reuse stale cache without hitting mirrors again.
        final secondResults = await source.search(
          const LyricSearchQuery(title: 'Hello', artists: ['Artist']),
        );
        expect(mirrorHits, 1);
        expect(secondResults.single.id, '100-stale.ttml');
      },
    );

    test('blocks untrusted redirects when fetching raw TTML lyrics', () async {
      final requestedHosts = <String>[];
      final source = AmllTtmlDbSource(
        client: MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.host == 'raw.test') {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://evil.example.com/steal.ttml'},
            );
          }
          return http.Response(
            '<tt><body><div><p begin="1s" end="2s">Evil</p></div></body></tt>',
            200,
          );
        }),
        indexUrls: const ['https://index.test/index'],
        rawLyricBaseUrls: const ['https://raw.test/'],
        enableDiskCache: false,
      );
      final doc = await source.fetchLyrics(
        const LyricCandidate(
          sourceId: LyricSourceId.amll,
          id: '100-safe.ttml',
          title: 'Hello',
        ),
      );
      expect(doc, isNull);
      expect(requestedHosts, ['raw.test']);
    });

    test(
      'follows trusted same-host HTTPS redirects for raw TTML lyrics',
      () async {
        final source = AmllTtmlDbSource(
          client: MockClient((request) async {
            if (request.url.path == '/100-safe.ttml') {
              return http.Response(
                '',
                302,
                headers: {'location': 'https://raw.test/v2/100-safe.ttml'},
              );
            }
            return http.Response(
              '<tt><body><div><p begin="1s" end="2s">Redirected</p></div></body></tt>',
              200,
            );
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const ['https://raw.test/'],
          enableDiskCache: false,
        );
        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.amll,
            id: '100-safe.ttml',
            title: 'Hello',
          ),
        );
        expect(doc, isNotNull);
        expect(doc!.lines.single.originalText, 'Redirected');
      },
    );

    test(
      'rejects oversized AMLL index responses via content-length cap',
      () async {
        final source = AmllTtmlDbSource(
          client: MockClient.streaming((request, _) async {
            return http.StreamedResponse(
              const Stream<List<int>>.empty(),
              200,
              contentLength: AppConstants.amllMaxIndexBytes + 1,
            );
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const ['https://raw.test/'],
          enableDiskCache: false,
        );
        final results = await source.search(
          const LyricSearchQuery(title: 'Test'),
        );
        expect(results, isEmpty);
      },
    );

    test(
      'remembers working raw mirror across fetches and wraps around on failure',
      () async {
        final hosts = <String>[];
        var mirror1Alive = true;
        var mirror0Alive = false;
        final source = AmllTtmlDbSource(
          client: MockClient((request) async {
            hosts.add(request.url.host);
            if (request.url.host == 'raw-0.test') {
              return mirror0Alive
                  ? http.Response.bytes(utf8.encode(_ttml), 200)
                  : http.Response('down', 503);
            }
            if (request.url.host == 'raw-1.test') {
              return mirror1Alive
                  ? http.Response.bytes(utf8.encode(_ttml), 200)
                  : http.Response('down', 503);
            }
            return http.Response('unexpected', 404);
          }),
          indexUrls: const ['https://index.test/index'],
          rawLyricBaseUrls: const [
            'https://raw-0.test/',
            'https://raw-1.test/',
          ],
          enableDiskCache: false,
        );
        const candidate = LyricCandidate(
          sourceId: LyricSourceId.amll,
          id: '100-song.ttml',
          title: 'Hello',
          artists: ['Artist'],
          extra: {'rawLyricFile': '100-song.ttml'},
        );

        // First fetch: mirror 0 fails -> falls back to mirror 1 and sticks.
        expect(await source.fetchLyrics(candidate), isNotNull);
        expect(hosts, ['raw-0.test', 'raw-1.test']);

        // Second fetch: hits sticky mirror 1 directly without retrying mirror 0.
        hosts.clear();
        expect(await source.fetchLyrics(candidate), isNotNull);
        expect(hosts, ['raw-1.test']);

        // Third fetch: mirror 1 goes down, mirror 0 recovers -> wraps around.
        hosts.clear();
        mirror1Alive = false;
        mirror0Alive = true;
        expect(await source.fetchLyrics(candidate), isNotNull);
        expect(hosts, ['raw-1.test', 'raw-0.test']);
      },
    );

    test(
      'default AMLL mirror lists are paired HTTPS URLs with domestic mirrors first',
      () {
        expect(AppConstants.amllIndexUrls.length, greaterThanOrEqualTo(5));
        expect(
          AppConstants.amllRawLyricBaseUrls,
          hasLength(AppConstants.amllIndexUrls.length),
        );
        for (var i = 0; i < AppConstants.amllIndexUrls.length; i++) {
          final indexUri = Uri.parse(AppConstants.amllIndexUrls[i]);
          final rawUri = Uri.parse(AppConstants.amllRawLyricBaseUrls[i]);
          expect(indexUri.scheme, 'https');
          expect(rawUri.scheme, 'https');
          expect(rawUri.host, indexUri.host);
          expect(rawUri.path, endsWith('/'));
        }
        expect(
          AppConstants.amllIndexUrls.last,
          contains('raw.githubusercontent.com'),
        );
      },
    );

    test(
      'remembers working index mirror across TTL refreshes and wraps around on failure',
      () async {
        var now = DateTime(2026, 1, 1);
        final hosts = <String>[];
        var mirror0Alive = false;
        var mirror1Alive = true;
        final indexBody = jsonEncode({
          'rawLyricFile': '100-song.ttml',
          'metadata': [
            [
              'musicName',
              ['Hello'],
            ],
            [
              'artists',
              ['Artist'],
            ],
          ],
        });
        final source = AmllTtmlDbSource(
          client: MockClient((request) async {
            hosts.add(request.url.host);
            if (request.url.host == 'index-0.test') {
              return mirror0Alive
                  ? http.Response.bytes(utf8.encode('$indexBody\n'), 200)
                  : http.Response('down', 503);
            }
            if (request.url.host == 'index-1.test') {
              return mirror1Alive
                  ? http.Response.bytes(utf8.encode('$indexBody\n'), 200)
                  : http.Response('down', 503);
            }
            return http.Response('unexpected', 404);
          }),
          indexUrls: const [
            'https://index-0.test/index',
            'https://index-1.test/index',
          ],
          rawLyricBaseUrls: const ['https://raw.test/'],
          enableDiskCache: false,
          cacheTtl: const Duration(minutes: 5),
          clock: () => now,
        );

        // Cold load: mirror 0 fails -> falls back to mirror 1 and sticks.
        expect(
          await source.search(const LyricSearchQuery(title: 'Hello')),
          hasLength(1),
        );
        expect(hosts, ['index-0.test', 'index-1.test']);

        // After TTL expiry: hits sticky mirror 1 directly.
        hosts.clear();
        now = now.add(const Duration(minutes: 6));
        expect(
          await source.search(const LyricSearchQuery(title: 'Hello')),
          hasLength(1),
        );
        expect(hosts, ['index-1.test']);

        // Mirror 1 goes down, mirror 0 recovers -> wraps around to mirror 0.
        hosts.clear();
        mirror1Alive = false;
        mirror0Alive = true;
        now = now.add(const Duration(minutes: 6));
        expect(
          await source.search(const LyricSearchQuery(title: 'Hello')),
          hasLength(1),
        );
        expect(hosts, ['index-1.test', 'index-0.test']);
      },
    );

    test(
      'fails over across five mirrors with three hanging hosts within a single shared timeout budget',
      () async {
        final indexBody = jsonEncode({
          'rawLyricFile': '100-song.ttml',
          'metadata': [
            [
              'musicName',
              ['Hello'],
            ],
            [
              'artists',
              ['Artist'],
            ],
          ],
        });
        final source = AmllTtmlDbSource(
          client: MockClient((request) async {
            if (request.url.host.startsWith('hung-')) {
              return Completer<http.Response>().future;
            }
            if (request.url.host.startsWith('down-')) {
              return http.Response('unavailable', 503);
            }
            if (request.url.host == 'index-ok.test') {
              return http.Response.bytes(utf8.encode('$indexBody\n'), 200);
            }
            if (request.url.host == 'raw-ok.test') {
              return http.Response.bytes(utf8.encode(_ttml), 200);
            }
            return http.Response('unexpected', 404);
          }),
          indexUrls: const [
            'https://hung-index-0.test/index',
            'https://hung-index-1.test/index',
            'https://hung-index-2.test/index',
            'https://down-index-3.test/index',
            'https://index-ok.test/index',
          ],
          rawLyricBaseUrls: const [
            'https://hung-raw-0.test/',
            'https://hung-raw-1.test/',
            'https://hung-raw-2.test/',
            'https://down-raw-3.test/',
            'https://raw-ok.test/',
          ],
          enableDiskCache: false,
          timeout: const Duration(milliseconds: 250),
        );

        final results = await source
            .search(const LyricSearchQuery(title: 'Hello'))
            .timeout(const Duration(seconds: 2));
        expect(results, hasLength(1));

        final doc = await source
            .fetchLyrics(results.single)
            .timeout(const Duration(seconds: 2));
        expect(doc, isNotNull);
      },
    );
  });
}
