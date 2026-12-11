import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/joox_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kuwo_lrcx_decryptor.dart';
import 'package:bragimint/services/lyrics/kuwo_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lrclib_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/lyrics/lyric_source_registry.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/migu_lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qianqian_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

List<int> _xor(List<int> bytes) {
  final key = AppConstants.kuwoDecryptKey.codeUnits;
  return [
    for (var i = 0; i < bytes.length; i++) bytes[i] ^ key[i % key.length],
  ];
}

String _encryptLrcx(String text) => base64.encode(_xor(utf8.encode(text)));

List<int> _responseBytes(
  String text, {
  required bool isLrcx,
  List<int>? payload,
  bool crlf = true,
  String header = 'tp=content',
}) {
  final separator = crlf ? '\r\n' : '\n';
  return [
    ...utf8.encode(
      '$header${separator}lrcx=${isLrcx ? 1 : 0}$separator$separator',
    ),
    ...zlib.encode(
      payload ??
          (isLrcx ? ascii.encode(_encryptLrcx(text)) : utf8.encode(text)),
    ),
  ];
}

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

LyricCandidate _candidate(LyricSourceId id, {String recordId = '1'}) =>
    LyricCandidate(
      sourceId: id,
      id: recordId,
      title: 'Title',
      artists: const ['Artist'],
      album: 'Album',
    );

class _StubSource extends LyricsSource {
  _StubSource({required this.id, this.onSearch, this.issue});

  @override
  final LyricSourceId id;

  final Future<List<LyricCandidate>> Function(LyricSearchQuery, int)? onSearch;
  final LyricSourceIssue? issue;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    if (onSearch != null) return onSearch!(query, limit);
    return [LyricCandidate(sourceId: id, id: recordId, title: query.title)];
  }

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    final candidates = await search(query, limit: limit);
    return (candidates: candidates, issue: issue);
  }

  String get recordId => id.name;

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async => null;
}

void main() {
  group('KuwoLrcxDecryptor.buildNewLyricParams', () {
    for (final isLrcx in [true, false]) {
      for (final rid in ['12345', 'MUSIC_12345', ' MUSIC_12345 ']) {
        test('encodes $rid with isLrcx=$isLrcx using yeelion XOR', () {
          final params = KuwoLrcxDecryptor.buildNewLyricParams(
            rid,
            isLrcx: isLrcx,
          );
          final decoded = utf8.decode(_xor(base64.decode(params)));

          expect(
            decoded,
            'user=12345,web,web,web&requester=localhost&req=1&rid=MUSIC_12345'
            '${isLrcx ? '&lrcx=1' : ''}',
          );
          expect(decoded, isNot(contains('MUSIC_MUSIC_')));
          expect(base64.decode(params).every((byte) => byte >= 0), isTrue);
        });
      }
    }
  });

  group('KuwoLrcxDecryptor.decryptResponseBytes', () {
    for (final crlf in [true, false]) {
      test(
        'round-trips encrypted LRCX with ${crlf ? 'CRLF' : 'LF'} headers',
        () {
          const text = '[ti:稻香]\n[kuwo:020]\n[00:30.941]<1002,-1002>对';
          final bytes = _responseBytes(text, isLrcx: true, crlf: crlf);

          final result = KuwoLrcxDecryptor.decryptResponseBytes(bytes);

          expect(result.text, text);
          expect(result.isLrcx, isTrue);
        },
      );
    }

    test('round-trips plain LRC and honors the lrcx=0 response header', () {
      const text = '\uFEFF[ti:Plain]\n[00:01.000]Hello';
      final result = KuwoLrcxDecryptor.decryptResponseBytes(
        _responseBytes(text, isLrcx: false),
        expectLrcx: true,
      );

      expect(result.text, '[ti:Plain]\n[00:01.000]Hello');
      expect(result.isLrcx, isFalse);
    });

    test(
      'decodes real GB18030 Chinese bytes without mojibake on Windows',
      () async {
        // 稻香 in GB18030/Windows code page 936. This exercises Win32 FFI.
        const chineseBytes = [0xB5, 0xBE, 0xCF, 0xE3];
        final result = KuwoLrcxDecryptor.decryptResponseBytes(
          _responseBytes('', isLrcx: false, payload: chineseBytes),
        );

        expect(Platform.isWindows, isTrue);
        expect(result.text, '稻香');
        expect(result.text.codeUnits, '稻香'.codeUnits);
      },
      skip: Platform.isWindows ? false : 'GB18030 decoding requires Win32',
    );

    test('rejects a response without a header separator', () {
      expect(
        () => KuwoLrcxDecryptor.decryptResponseBytes(
          utf8.encode('tp=content\r\nlrcx=1\r\n'),
        ),
        throwsFormatException,
      );
    });

    test('rejects an invalid response header', () {
      expect(
        () => KuwoLrcxDecryptor.decryptResponseBytes(
          _responseBytes('[00:01.000]text', isLrcx: true, header: 'tp=error'),
        ),
        throwsFormatException,
      );
    });

    test('rejects a corrupt zlib payload', () {
      expect(
        () => KuwoLrcxDecryptor.decryptResponseBytes([
          ...utf8.encode('tp=content\r\nlrcx=0\r\n\r\n'),
          0xFF,
          0x00,
          0xAB,
          0xCD,
        ]),
        throwsFormatException,
      );
    });

    test('rejects invalid base64 inside an LRCX payload', () {
      expect(
        () => KuwoLrcxDecryptor.decryptResponseBytes(
          _responseBytes(
            '',
            isLrcx: true,
            payload: ascii.encode('%%%not-base64%%%'),
          ),
        ),
        throwsFormatException,
      );
    });
  });

  group('KuwoLrcxDecryptor.parseLrcx', () {
    test('kuwo:020 uses k1=1 and k2=6 with exact millisecond math', () {
      final document = KuwoLrcxDecryptor.parseLrcx(
        '[ti:稻香]\n[ar:周杰伦]\n[al:魔杰座]\n[by:test]\n[offset:120]\n'
        '[kuwo:020]\n[00:30.941]<1002,-1002>对<1031,-697>这',
      );

      expect(document.metadata.title, '稻香');
      expect(document.metadata.artist, '周杰伦');
      expect(document.metadata.album, '魔杰座');
      expect(document.metadata.by, 'test');
      expect(document.metadata.offsetMs, 120);
      expect(document.metadata.source, 'kuwo');
      expect(document.metadata.rawFormat, LyricFormat.lrcx);
      expect(document.lines, hasLength(1));
      final line = document.lines.single;
      expect(line.startMs, 30941);
      expect(line.endMs, 31252);
      expect(line.originalText, '对这');
      expect(line.syllables, const [
        LyricSyllable(startMs: 30941, endMs: 31108, text: '对'),
        LyricSyllable(startMs: 31108, endMs: 31252, text: '这'),
      ]);
    });

    test('kuwo:027 uses k1=2 and k2=3 for start and end math', () {
      final document = KuwoLrcxDecryptor.parseLrcx(
        '[kuwo:027]\n[00:01.547]<1131,-1131>夢<1423,85>な<1695,705>ら<2691,369>ば',
      );

      final line = document.lines.single;
      expect(line.startMs, 1547);
      expect(line.endMs, 2699);
      expect(line.syllables, const [
        LyricSyllable(startMs: 1547, endMs: 1924, text: '夢'),
        LyricSyllable(startMs: 1924, endMs: 2147, text: 'な'),
        LyricSyllable(startMs: 2147, endMs: 2312, text: 'ら'),
        LyricSyllable(startMs: 2312, endMs: 2699, text: 'ば'),
      ]);
    });

    test('clamps negative offsets and zero duration without throwing', () {
      final line = KuwoLrcxDecryptor.parseLrcx(
        '[kuwo:020]\n[00:01.000]<-100,0>negative<0,0>zero',
      ).lines.single;

      expect(line.startMs, 1000);
      expect(line.syllables.first.startMs, 1000);
      expect(line.syllables.last.startMs, line.syllables.last.endMs);
    });

    test(
      'LRCX translation attaches to the original before a shared timestamp',
      () {
        final document = KuwoLrcxDecryptor.parseLrcx(
          '[kuwo:020]\n'
          '[00:01.000]<10,0>原<10,0>文\n'
          '[00:01.000]<0,0>原文翻译\n'
          '[00:02.000]<0,0> <0,0>\n'
          '[00:03.000]<10,0>下\n'
          '[00:03.000]<0,0>下一行翻译\n'
          '[00:04.000]<0,0> <0,0>',
        );

        expect(document.lines, hasLength(2));
        expect(document.lines[0].originalText, '原文');
        expect(document.lines[0].translationText, '原文翻译');
        expect(document.lines[0].endMs, 1005);
        expect(document.lines[1].originalText, '下');
        expect(document.lines[1].translationText, '下一行翻译');
        expect(document.lines.every((line) => !line.isEmpty), isTrue);
      },
    );

    test(
      'non-LRCX bilingual lines pair translations and skip empty sentinels',
      () {
        final document = KuwoLrcxDecryptor.parseLrcx(
          '[ml:1.0]\r\n'
          '[00:01.000]Original one\r\n'
          '[00:02.000]Translation one\r\n'
          '[00:02.000]Original two\r\n'
          '[00:03.000]Translation two\r\n'
          '[00:03.000]\r\n',
        );

        expect(document.metadata.rawFormat, LyricFormat.lineLrc);
        expect(document.lines, hasLength(2));
        expect(document.lines[0].originalText, 'Original one');
        expect(document.lines[0].translationText, 'Translation one');
        expect(document.lines[1].originalText, 'Original two');
        expect(document.lines[1].translationText, 'Translation two');
      },
    );

    for (final header in ['[kuwo:000]\n', '']) {
      test('handles zero or missing syllable divisors with "$header"', () {
        final document = KuwoLrcxDecryptor.parseLrcx(
          '$header[00:01.000]<100,50>fallback text',
        );

        expect(document.lines, hasLength(1));
        expect(document.lines.single.startMs, 1000);
        expect(document.lines.single.originalText, 'fallback text');
        expect(document.lines.single.syllables, isEmpty);
        expect(document.metadata.rawFormat, LyricFormat.lineLrc);
      });
    }

    test('ignores orphan translation and empty bodies', () {
      final document = KuwoLrcxDecryptor.parseLrcx(
        '[kuwo:020]\n[00:01.000]<0,0>orphan\n[00:02.000]   \n'
        '[00:03.000]<0,0> <0,0>',
      );

      expect(document.lines, isEmpty);
    });
  });

  group('KuwoLyricsSource.search', () {
    test(
      'parses abslist, normalizes metadata and preserves request limit',
      () async {
        late http.Request captured;
        final source = KuwoLyricsSource(
          client: MockClient((request) async {
            captured = request;
            return _json({
              'abslist': [
                {
                  'MUSICRID': 'MUSIC_123',
                  'SONGNAME': 'Rock &amp; Roll&nbsp;Live',
                  'ARTIST': 'Artist&nbsp;One&amp;Duet、Three / O&#39;Brien',
                  'ALBUM': 'A &amp; B',
                  'DURATION': '235.5',
                },
                {
                  'DC_TARGETID': 'MUSIC_456',
                  'SONGNAME': 'Fallback ID',
                  'DURATION': 42,
                },
                {'MUSICRID': 'MUSIC_missing-title', 'DURATION': 10},
                'not a map',
              ],
            });
          }),
        );
        addTearDown(source.close);

        final results = await source.search(
          const LyricSearchQuery(title: 'Rock & Roll', artists: ['Artist One']),
          limit: 2,
        );

        expect(captured.url.host, 'search.kuwo.cn');
        expect(captured.url.path, '/r.s');
        expect(captured.url.queryParameters['all'], 'Rock & Roll Artist One');
        expect(captured.url.queryParameters['rn'], '2');
        expect(captured.headers['User-Agent'], AppConstants.kuwoUserAgent);
        expect(results, hasLength(2));
        expect(results.first.id, '123');
        expect(results.first.title, 'Rock & Roll Live');
        expect(results.first.artists, [
          'Artist One',
          'Duet',
          'Three',
          "O'Brien",
        ]);
        expect(results.first.album, 'A & B');
        expect(results.first.durationMs, 235500);
        expect(results.first.hasVerbatimHint, isTrue);
        expect(results.first.extra, {'rid': 'MUSIC_123'});
        expect(results.last.id, '456');
        expect(results.last.durationMs, 42000);
      },
    );

    test('returns empty and records HTTP 403 diagnostics', () async {
      final source = KuwoLyricsSource(
        client: MockClient((_) async => http.Response('forbidden', 403)),
      );
      addTearDown(source.close);

      final result = await source.searchWithDiagnostics(
        const LyricSearchQuery(title: '稻香'),
      );
      expect(result.candidates, isEmpty);
      expect(result.issue?.state, LyricSourceHealthState.httpError);
      expect(result.issue?.statusCode, 403);
    });

    test('returns empty and records malformed JSON diagnostics', () async {
      final source = KuwoLyricsSource(
        client: MockClient((_) async => http.Response('{broken json', 200)),
      );
      addTearDown(source.close);

      final result = await source.searchWithDiagnostics(
        const LyricSearchQuery(title: '稻香'),
      );
      expect(result.candidates, isEmpty);
      expect(result.issue?.state, LyricSourceHealthState.parseError);
      expect(result.issue?.statusCode, isNull);
      expect(result.issue?.message, contains('JSON'));
    });

    test(
      'does not leak a previous issue onto the next successful search',
      () async {
        var requestCount = 0;
        final source = KuwoLyricsSource(
          client: MockClient((_) async {
            requestCount++;
            return requestCount == 1
                ? http.Response('forbidden', 403)
                : _json({'abslist': []});
          }),
        );
        addTearDown(source.close);

        final first = await source.searchWithDiagnostics(
          const LyricSearchQuery(title: 'first'),
        );
        expect(first.issue, isNotNull);
        final second = await source.searchWithDiagnostics(
          const LyricSearchQuery(title: 'second'),
        );
        expect(second.issue, isNull);
      },
    );

    test('skips HTTP for an empty keyword or non-positive limit', () async {
      var requests = 0;
      final source = KuwoLyricsSource(
        client: MockClient((_) async {
          requests++;
          return _json({'abslist': []});
        }),
      );
      addTearDown(source.close);

      expect(await source.search(const LyricSearchQuery(title: '  ')), isEmpty);
      expect(
        await source.search(const LyricSearchQuery(title: 'title'), limit: 0),
        isEmpty,
      );
      expect(requests, 0);
    });
  });

  group('KuwoLyricsSource.fetchLyrics', () {
    test(
      'sends raw query params and fills missing candidate metadata',
      () async {
        final requests = <http.Request>[];
        final source = KuwoLyricsSource(
          client: MockClient((request) async {
            requests.add(request);
            return http.Response.bytes(
              _responseBytes(
                '[ti:Server title]\n[kuwo:020]\n[00:01.000]<100,0>Hello',
                isLrcx: true,
              ),
              200,
            );
          }),
        );
        addTearDown(source.close);

        final doc = await source.fetchLyrics(_candidate(LyricSourceId.kuwo));

        expect(requests, hasLength(1));
        expect(requests.single.url.path, '/newlyric.lrc');
        expect(requests.single.url.query, isNotEmpty);
        expect(
          requests.single.url.query,
          KuwoLrcxDecryptor.buildNewLyricParams('1'),
        );
        expect(requests.single.url.query, isNot(contains('params=')));
        expect(
          requests.single.headers['User-Agent'],
          AppConstants.kuwoUserAgent,
        );
        expect(doc, isNotNull);
        expect(doc!.metadata.title, 'Server title');
        expect(doc.metadata.artist, 'Artist');
        expect(doc.metadata.album, 'Album');
        expect(doc.metadata.rawFormat, LyricFormat.lrcx);
        expect(doc.lines.single.originalText, 'Hello');
      },
    );

    test('uses extra rid when it differs from candidate id', () async {
      late String query;
      final source = KuwoLyricsSource(
        client: MockClient((request) async {
          query = request.url.query;
          return http.Response.bytes(
            _responseBytes('[00:01.000]plain', isLrcx: false),
            200,
          );
        }),
      );
      addTearDown(source.close);

      await source.fetchLyrics(
        _candidate(
          LyricSourceId.kuwo,
        ).copyWith(extra: const {'rid': 'MUSIC_9'}),
      );

      expect(utf8.decode(_xor(base64.decode(query))), contains('rid=MUSIC_9'));
    });

    test(
      'falls back to plain LRC exactly once after an LRCX failure',
      () async {
        final requests = <http.Request>[];
        final source = KuwoLyricsSource(
          client: MockClient((request) async {
            requests.add(request);
            if (requests.length == 1) return http.Response('invalid', 200);
            return http.Response.bytes(
              _responseBytes('[00:01.000]fallback lyrics', isLrcx: false),
              200,
            );
          }),
        );
        addTearDown(source.close);

        final doc = await source.fetchLyrics(_candidate(LyricSourceId.kuwo));

        expect(doc, isNotNull);
        expect(doc!.metadata.rawFormat, LyricFormat.lineLrc);
        expect(doc.lines.single.originalText, 'fallback lyrics');
        expect(requests, hasLength(2));
        final firstPayload = utf8.decode(
          _xor(base64.decode(requests[0].url.query)),
        );
        final secondPayload = utf8.decode(
          _xor(base64.decode(requests[1].url.query)),
        );
        expect(firstPayload, endsWith('&lrcx=1'));
        expect(secondPayload, isNot(contains('lrcx=')));
      },
    );

    test(
      'returns null after one failed LRCX request and one failed fallback',
      () async {
        var requests = 0;
        final source = KuwoLyricsSource(
          client: MockClient((_) async {
            requests++;
            return http.Response('bad', 200);
          }),
        );
        addTearDown(source.close);

        expect(
          await source.fetchLyrics(_candidate(LyricSourceId.kuwo)),
          isNull,
        );
        expect(requests, 2);
      },
    );

    test('returns null without HTTP when the rid is empty', () async {
      var requests = 0;
      final source = KuwoLyricsSource(
        client: MockClient((_) async {
          requests++;
          return http.Response('', 500);
        }),
      );
      addTearDown(source.close);

      expect(
        await source.fetchLyrics(
          _candidate(
            LyricSourceId.kuwo,
            recordId: '  ',
          ).copyWith(extra: const {'rid': ' '}),
        ),
        isNull,
      );
      expect(requests, 0);
    });
  });

  group('LyricSourceRegistry', () {
    test('descriptors cover every source id exactly once', () {
      expect(LyricSourceRegistry.descriptors.map((entry) => entry.id), [
        LyricSourceId.netease,
        LyricSourceId.qq,
        LyricSourceId.kugou,
        LyricSourceId.kuwo,
        LyricSourceId.migu,
        LyricSourceId.qianqian,
        LyricSourceId.joox,
        LyricSourceId.amll,
        LyricSourceId.lrclib,
      ]);
      expect(
        LyricSourceRegistry.descriptors,
        hasLength(LyricSourceId.values.length),
      );
      expect(
        LyricSourceRegistry.descriptors.map((entry) => entry.id).toSet(),
        LyricSourceId.values.toSet(),
      );
      expect(LyricSourceRegistry.allIds, AppConstants.availableLyricSources);
      expect(
        LyricSourceRegistry.defaultEnabledIds,
        AppConstants.defaultLyricSourceOrder,
      );
      expect(LyricSourceRegistry.defaultEnabledIds, const [
        LyricSourceId.netease,
        LyricSourceId.qq,
        LyricSourceId.kugou,
        LyricSourceId.kuwo,
        LyricSourceId.amll,
        LyricSourceId.lrclib,
      ]);
      for (final supplemental in const [
        LyricSourceId.migu,
        LyricSourceId.qianqian,
        LyricSourceId.joox,
      ]) {
        expect(
          LyricSourceRegistry.descriptorOf(supplemental).defaultEnabled,
          isFalse,
        );
        expect(
          LyricSourceRegistry.defaultEnabledIds,
          isNot(contains(supplemental)),
        );
      }
      for (final descriptor in LyricSourceRegistry.descriptors) {
        expect(
          LyricSourceRegistry.descriptorOf(descriptor.id),
          same(descriptor),
        );
        expect(descriptor.healthCheckQuery.keyword, isNotEmpty);
      }
      final kuwo = LyricSourceRegistry.descriptorOf(LyricSourceId.kuwo);
      expect(kuwo.defaultEnabled, isTrue);
      expect(kuwo.supportsVerbatim, isTrue);
      expect(kuwo.supportsTranslation, isTrue);
      expect(
        kuwo.healthCheckQuery,
        const LyricSearchQuery(title: '稻香', artists: ['周杰伦']),
      );
    });

    test('createAll constructs all nine registered sources', () {
      final client = MockClient((_) async => http.Response('', 500));
      final sources = LyricSourceRegistry.createAll(
        client: client,
        timeout: const Duration(seconds: 3),
      );
      addTearDown(() {
        for (final source in sources) {
          source.close();
        }
      });

      expect(sources, hasLength(9));
      expect(
        sources.map((source) => source.id),
        AppConstants.availableLyricSources,
      );
      expect(sources.whereType<KuwoLyricsSource>(), hasLength(1));
      expect(sources.whereType<MiguLyricsSource>(), hasLength(1));
      expect(sources.whereType<QianqianLyricsSource>(), hasLength(1));
      expect(sources.whereType<JooxLyricsSource>(), hasLength(1));
      expect(
        sources.singleWhere((source) => source.id == LyricSourceId.kuwo),
        isA<KuwoLyricsSource>(),
      );
    });
  });

  group('LyricsRepository diagnostics and health probing', () {
    test('records ok with candidate count, latency and checked time', () async {
      final before = DateTime.now();
      final repository = LyricsRepository(
        sources: [_StubSource(id: LyricSourceId.kuwo)],
      );

      final diagnostics = await repository.checkSourcesHealth();

      expect(diagnostics.keys, [LyricSourceId.kuwo]);
      final diagnostic = diagnostics[LyricSourceId.kuwo]!;
      expect(diagnostic.sourceId, LyricSourceId.kuwo);
      expect(diagnostic.state, LyricSourceHealthState.ok);
      expect(diagnostic.candidateCount, 1);
      expect(diagnostic.latencyMs, greaterThanOrEqualTo(0));
      expect(diagnostic.statusCode, isNull);
      expect(diagnostic.errorMessage, isNull);
      expect(diagnostic.checkedAt.isBefore(before), isFalse);
      expect(repository.lastDiagnostics, diagnostics);
      expect(() => repository.lastDiagnostics.clear(), throwsUnsupportedError);
    });

    test(
      'records empty when a source returns no candidates or issue',
      () async {
        final repository = LyricsRepository(
          sources: [
            _StubSource(id: LyricSourceId.kuwo, onSearch: (_, _) async => []),
          ],
        );

        final diagnostic = (await repository
            .checkSourcesHealth())[LyricSourceId.kuwo]!;

        expect(diagnostic.state, LyricSourceHealthState.empty);
        expect(diagnostic.candidateCount, 0);
        expect(diagnostic.errorMessage, isNull);
        expect(
          repository.lastDiagnostics[LyricSourceId.kuwo],
          same(diagnostic),
        );
      },
    );

    test(
      'records httpError with the status code from the source issue',
      () async {
        final repository = LyricsRepository(
          sources: [
            _StubSource(
              id: LyricSourceId.kuwo,
              onSearch: (_, _) async => [],
              issue: const LyricSourceIssue(
                state: LyricSourceHealthState.httpError,
                statusCode: 403,
                message: 'HTTP 403',
              ),
            ),
          ],
        );

        final diagnostic = (await repository
            .checkSourcesHealth())[LyricSourceId.kuwo]!;

        expect(diagnostic.state, LyricSourceHealthState.httpError);
        expect(diagnostic.statusCode, 403);
        expect(diagnostic.errorMessage, 'HTTP 403');
        expect(diagnostic.candidateCount, 0);
      },
    );

    test(
      'reports real httpError across all six concrete lyric sources',
      () async {
        final client = MockClient((_) async => http.Response('blocked', 403));
        final repository = LyricsRepository(
          sources: [
            NeteaseLyricsSource(client: client),
            QqMusicLyricsSource(client: client),
            KugouLyricsSource(client: client),
            KuwoLyricsSource(client: client),
            AmllTtmlDbSource(client: client, enableDiskCache: false),
            LrclibLyricsSource(client: client),
          ],
        );

        final diagnostics = await repository.checkSourcesHealth();
        for (final id in AppConstants.defaultLyricSourceOrder) {
          expect(
            diagnostics[id]?.state,
            LyricSourceHealthState.httpError,
            reason: '$id should report httpError on HTTP 403',
          );
          expect(
            diagnostics[id]?.statusCode,
            403,
            reason: '$id should report statusCode 403',
          );
        }
        repository.close();
      },
    );

    test(
      'decryptResponseBytes picks earliest LF separator before CRLF in body',
      () {
        const textWithCrLf = '[00:01.00]Hello\r\n\r\nWorld';
        final storedBody = ZLibCodec(
          level: 0,
        ).encode(utf8.encode(textWithCrLf));
        // Stored (level 0) zlib preserves literal \r\n\r\n inside the payload.
        expect(String.fromCharCodes(storedBody).contains('\r\n\r\n'), isTrue);
        final raw = [...utf8.encode('tp=content\nlrcx=0\n\n'), ...storedBody];
        final result = KuwoLrcxDecryptor.decryptResponseBytes(raw);
        expect(result.isLrcx, isFalse);
        expect(result.text, textWithCrLf);
      },
    );

    test(
      'parseLrcx preserves plain same-timestamp bilingual LRC and case-insensitive [KUWO:] detection',
      () {
        final plainDoc = KuwoLrcxDecryptor.parseLrcx(
          '[00:01.00]Original\n[00:01.00]Translation',
        );
        expect(plainDoc.lines, hasLength(1));
        expect(plainDoc.lines.single.originalText, 'Original');
        expect(plainDoc.lines.single.translationText, 'Translation');

        expect(
          LyricParser.detectFormat('[KUWO:020]\n[00:01.000]<10,0>Hi'),
          LyricFormat.lrcx,
        );
      },
    );

    test('records timeout exceptions', () async {
      final repository = LyricsRepository(
        sources: [
          _StubSource(
            id: LyricSourceId.kuwo,
            onSearch: (_, _) async => throw TimeoutException('timed out'),
          ),
        ],
      );

      final diagnostic = (await repository
          .checkSourcesHealth())[LyricSourceId.kuwo]!;

      expect(diagnostic.state, LyricSourceHealthState.timeout);
      expect(diagnostic.statusCode, isNull);
      expect(diagnostic.errorMessage, contains('timed out'));
    });

    for (final error in [
      const SocketException('offline'),
      http.ClientException('connection refused'),
    ]) {
      test('records ${error.runtimeType} as networkError', () async {
        final repository = LyricsRepository(
          sources: [
            _StubSource(
              id: LyricSourceId.kuwo,
              onSearch: (_, _) async => throw error,
            ),
          ],
        );

        final diagnostic = (await repository
            .checkSourcesHealth())[LyricSourceId.kuwo]!;

        expect(diagnostic.state, LyricSourceHealthState.networkError);
        expect(diagnostic.statusCode, isNull);
        expect(diagnostic.errorMessage, contains(error.toString()));
      });
    }

    test('records FormatException as parseError', () async {
      final repository = LyricsRepository(
        sources: [
          _StubSource(
            id: LyricSourceId.kuwo,
            onSearch: (_, _) async => throw const FormatException('bad JSON'),
          ),
        ],
      );

      final diagnostic = (await repository
          .checkSourcesHealth())[LyricSourceId.kuwo]!;

      expect(diagnostic.state, LyricSourceHealthState.parseError);
      expect(diagnostic.errorMessage, contains('bad JSON'));
    });

    test(
      'probes requested sources concurrently and preserves request order',
      () async {
        final completed = <LyricSourceId>[];
        final kuwoGate = Completer<void>();
        final repository = LyricsRepository(
          sources: [
            _StubSource(
              id: LyricSourceId.kuwo,
              onSearch: (_, limit) async {
                expect(limit, 1);
                await kuwoGate.future;
                completed.add(LyricSourceId.kuwo);
                return [_candidate(LyricSourceId.kuwo)];
              },
            ),
            _StubSource(
              id: LyricSourceId.qq,
              onSearch: (_, limit) async {
                expect(limit, 1);
                completed.add(LyricSourceId.qq);
                return [_candidate(LyricSourceId.qq)];
              },
            ),
          ],
        );

        final health = repository.checkSourcesHealth(
          sourceIds: const [LyricSourceId.kuwo, LyricSourceId.qq],
        );
        await Future<void>.delayed(Duration.zero);
        expect(completed, [LyricSourceId.qq]);
        kuwoGate.complete();
        final diagnostics = await health;

        expect(diagnostics.keys, [LyricSourceId.kuwo, LyricSourceId.qq]);
        expect(
          diagnostics.values.every(
            (entry) => entry.state == LyricSourceHealthState.ok,
          ),
          isTrue,
        );
        expect(
          repository.lastDiagnostics.keys,
          unorderedEquals([LyricSourceId.kuwo, LyricSourceId.qq]),
        );
        expect(() => diagnostics.clear(), throwsUnsupportedError);
      },
    );

    test(
      'ignores unknown source ids and does not re-probe unrequested sources',
      () async {
        var qqSearches = 0;
        final repository = LyricsRepository(
          sources: [
            _StubSource(id: LyricSourceId.kuwo),
            _StubSource(
              id: LyricSourceId.qq,
              onSearch: (_, _) async {
                qqSearches++;
                return [];
              },
            ),
          ],
        );

        final diagnostics = await repository.checkSourcesHealth(
          sourceIds: const [LyricSourceId.kuwo, LyricSourceId.lrclib],
        );

        expect(diagnostics.keys, [LyricSourceId.kuwo]);
        expect(qqSearches, 0);
      },
    );

    test(
      'searchAll also records diagnostics and isolates source failures',
      () async {
        final repository = LyricsRepository(
          sources: [
            _StubSource(id: LyricSourceId.kuwo),
            _StubSource(
              id: LyricSourceId.qq,
              onSearch: (_, _) async => throw const SocketException('offline'),
            ),
          ],
        );

        await repository.searchAll(
          const LyricSearchQuery(title: 'Title'),
          enabledSources: const [LyricSourceId.kuwo, LyricSourceId.qq],
        );

        expect(
          repository.lastDiagnostics[LyricSourceId.kuwo]?.state,
          LyricSourceHealthState.ok,
        );
        expect(
          repository.lastDiagnostics[LyricSourceId.qq]?.state,
          LyricSourceHealthState.networkError,
        );
      },
    );
  });
}
