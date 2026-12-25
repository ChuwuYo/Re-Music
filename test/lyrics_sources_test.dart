import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/lrclib_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';

import 'support/http_fixtures.dart';
import 'support/lyrics_fakes.dart';

void main() {
  group('NeteaseLyricsSource', () {
    test('searches cloudsearch/pc and parses song metadata', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return jsonHttpResponse({
          'code': 200,
          'result': {
            'songs': [
              {
                'id': 1901371647,
                'name': '孤勇者',
                'ar': [
                  {'name': '陈奕迅'},
                ],
                'al': {'name': '孤勇者'},
                'dt': 256226,
              },
              {
                'id': 2,
                'name': '孤勇者 (Live)',
                'ar': [
                  {'name': '陈奕迅'},
                ],
                'al': {'name': '演唱会'},
                'dt': 260000,
              },
            ],
          },
        });
      });

      final source = NeteaseLyricsSource(client: client);
      final results = await source.search(
        const LyricSearchQuery(title: '孤勇者', artists: ['陈奕迅']),
        limit: 5,
      );

      expect(captured.method, 'POST');
      expect(captured.url.path, '/api/cloudsearch/pc');
      expect(captured.headers['Referer'], 'https://music.163.com/');
      expect(results, hasLength(2));
      expect(results.first.sourceId, LyricSourceId.netease);
      expect(results.first.id, '1901371647');
      expect(results.first.artists, ['陈奕迅']);
      expect(results.first.durationMs, 256226);
      expect(results.first.hasVerbatimHint, isTrue);
    });

    test('fetches YRC with translation and romanization merged', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/song/lyric/v1');
        return jsonHttpResponse({
          'code': 200,
          'yrc': {
            'lyric':
                '{"t":0,"c":[{"tx":"作词: "},{"tx":"唐恬"}]}\n'
                '[1000,1500](1000,500,0)都(1500,500,0)是(2000,500,0)勇',
          },
          'lrc': {'lyric': '[00:01.00]都是勇'},
          'tlyric': {'lyric': '[00:01.02]All brave'},
          'romalrc': {'lyric': '[00:01.00]dou shi yong'},
        });
      });

      final source = NeteaseLyricsSource(client: client);
      final doc = await source.fetchLyrics(
        const LyricCandidate(
          sourceId: LyricSourceId.netease,
          id: '1901371647',
          title: '孤勇者',
          artists: ['陈奕迅'],
          album: '孤勇者',
        ),
      );

      expect(doc, isNotNull);
      expect(doc!.syncType, LyricSyncType.verbatim);
      expect(doc.metadata.source, 'netease');
      expect(doc.metadata.title, '孤勇者');
      expect(doc.lines, hasLength(2));
      final lyricLine = doc.lines.last;
      expect(lyricLine.originalText, '都是勇');
      expect(lyricLine.translationText, 'All brave');
      expect(lyricLine.romanizationText, 'dou shi yong');
      expect(lyricLine.syllables, hasLength(3));
    });

    test('bridges drifted tlyric/romalrc onto YRC via LRC reference', () async {
      final client = MockClient((_) async {
        return jsonHttpResponse({
          'code': 200,
          'yrc': {
            'lyric':
                '[1500,1000](1500,500,0)你(2000,500,0)好\n'
                '[3500,1000](3500,1000,0)A / B',
          },
          'lrc': {'lyric': '[00:01.00]你好\n[00:03.00]A / B'},
          'tlyric': {'lyric': '[00:01.00]Hello\n[00:03.00]甲 / 乙'},
          'romalrc': {'lyric': '[00:01.00]ni hao'},
        });
      });
      final doc = await NeteaseLyricsSource(client: client).fetchLyrics(
        const LyricCandidate(
          sourceId: LyricSourceId.netease,
          id: '1',
          title: '你好',
        ),
      );
      expect(doc!.lines[0].translationText, 'Hello');
      expect(doc.lines[0].romanizationText, 'ni hao');
      expect(doc.lines[1].translationText, '甲 / 乙');
    });

    test(
      'falls back to LRC when YRC is absent and throws on HTTP error',
      () async {
        final fallbackClient = MockClient((_) async {
          return jsonHttpResponse({
            'code': 200,
            'lrc': {'lyric': '[00:02.00]Hello\n[00:05.00]World'},
            'tlyric': {'lyric': '[00:02.00]你好\n[00:05.00]//'},
          });
        });

        final source = NeteaseLyricsSource(client: fallbackClient);
        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.netease,
            id: '10',
            title: 'Hello',
          ),
        );
        expect(doc!.syncType, LyricSyncType.line);
        expect(doc.lines.first.translationText, '你好');
        expect(doc.lines.last.translationText, isNull);

        final failingSource = NeteaseLyricsSource(
          client: MockClient((_) async => http.Response('err', 503)),
        );
        await expectLater(
          failingSource.search(const LyricSearchQuery(title: 'Hello')),
          throwsA(isA<http.ClientException>()),
        );
      },
    );
  });

  group('QqMusicLyricsSource', () {
    test('uses musicu.fcg primary search when available', () async {
      final client = MockClient((request) async {
        expect(request.url.host, 'u.y.qq.com');
        return jsonHttpResponse({
          'code': 0,
          'req_1': {
            'code': 0,
            'data': {
              'body': {
                'song': {
                  'list': [
                    {
                      'id': 97773,
                      'mid': '0039MnYb0qxYhV',
                      'name': '晴天',
                      'singer': [
                        {'name': '周杰伦'},
                      ],
                      'album': {'name': '叶惠美'},
                      'interval': 269,
                    },
                  ],
                },
              },
            },
          },
        });
      });

      final source = QqMusicLyricsSource(client: client);
      final results = await source.search(
        const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
      );

      expect(results, hasLength(1));
      expect(results.single.id, '97773');
      expect(results.single.durationMs, 269000);
      expect(results.single.extra['mid'], '0039MnYb0qxYhV');
    });

    test(
      'falls back to smartbox_new.fcg when musicu returns code 2001',
      () async {
        final requestedPaths = <String>[];
        final client = MockClient((request) async {
          requestedPaths.add(request.url.path);
          if (request.url.path.contains('musicu.fcg')) {
            return jsonHttpResponse({
              'code': 0,
              'req_1': {'code': 2001, 'data': {}},
            });
          }
          return jsonHttpResponse({
            'code': 0,
            'data': {
              'song': {
                'itemlist': [
                  {
                    'id': '97773',
                    'mid': '0039MnYb0qxYhV',
                    'name': '晴天',
                    'singer': '周杰伦 / 合唱',
                  },
                ],
              },
            },
          });
        });

        final source = QqMusicLyricsSource(client: client);
        final results = await source.search(
          const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
        );

        expect(requestedPaths, [
          '/cgi-bin/musicu.fcg',
          '/splcloud/fcgi-bin/smartbox_new.fcg',
        ]);
        expect(results, hasLength(1));
        expect(results.single.id, '97773');
        expect(results.single.artists, ['周杰伦', '合唱']);
      },
    );

    test('decrypts QRC hex XML with translation and romanization', () async {
      // Frozen QRC 3DES+zlib ciphertext vectors (not generated at test runtime)
      // so symmetric encrypt/decrypt regressions cannot pass silently.
      const origHex =
          '0C8D67DD3E549974B64ED2680459F13881AA15D10DB4CC8324B86311D0D741BD'
          '6AF5D8724F2B7571B2B2BF976BE395E454A23CCB367E464B537E1BE65E411DA3'
          'F6E6B01AADCC5E634B317C352096EBBA70F5A10EC1921E534E31392BBB3B22E9'
          'DB2E74318AEE7FFFF5934B0A9BD4C60C6DAF136646D6DC2B8DD947EADF8A3E4A'
          '0FCD663C3BCA7B648FC09995D8A90073F7D94BB756BB206B';
      const transHex =
          '32DABB4C5E9846FA427FE9639A84AE564A378F73C2A4C436D322A259A008E155';
      const romaHex =
          '32DABB4C5E9846FAA76A9E7676C4E924F64B8F300A684C141EBC72323430CCE9';

      final xmlBody =
          '<!--\n<lyric>'
          '<content><![CDATA[$origHex]]></content>'
          '<contentts><![CDATA[$transHex]]></contentts>'
          '<contentroma><![CDATA[$romaHex]]></contentroma>'
          '</lyric>\n-->';

      final client = MockClient((request) async {
        expect(request.url.path, '/qqmusic/fcgi-bin/lyric_download.fcg');
        return http.Response.bytes(utf8.encode(xmlBody), 200);
      });

      final source = QqMusicLyricsSource(client: client);
      final doc = await source.fetchLyrics(
        const LyricCandidate(
          sourceId: LyricSourceId.qq,
          id: '97773',
          title: '晴天',
          artists: ['周杰伦'],
        ),
      );

      expect(doc, isNotNull);
      expect(doc!.syncType, LyricSyncType.verbatim);
      expect(doc.metadata.source, 'qq');
      expect(doc.lines.single.originalText, '故事的');
      expect(doc.lines.single.translationText, 'The story');
      expect(doc.lines.single.romanizationText, 'gu shi de');
      expect(doc.lines.single.syllables, hasLength(2));
    });
  });

  group('LrclibLyricsSource', () {
    test(
      'sends User-Agent, filters empty instrumentals, and reuses inline cache',
      () async {
        var requestCount = 0;
        late String? userAgent;
        final client = MockClient((request) async {
          requestCount++;
          userAgent = request.headers['User-Agent'];
          return jsonHttpResponse([
            {
              'id': 1,
              'trackName': 'Instrumental Track',
              'artistName': 'Band',
              'albumName': 'Album',
              'duration': 180.0,
              'instrumental': true,
              'syncedLyrics': null,
              'plainLyrics': null,
            },
            {
              'id': 2,
              'trackName': 'Yellow',
              'artistName': 'Coldplay',
              'albumName': 'Parachutes',
              'duration': 269.0,
              'instrumental': false,
              'syncedLyrics': '[00:34.00]Look at the stars',
              'plainLyrics': 'Look at the stars',
            },
          ]);
        });

        final source = LrclibLyricsSource(client: client);
        final candidates = await source.search(
          const LyricSearchQuery(title: 'Yellow', artists: ['Coldplay']),
        );

        expect(userAgent, AppConstants.lrclibUserAgent);
        expect(candidates, hasLength(1));
        expect(candidates.single.id, '2');
        expect(candidates.single.durationMs, 269000);

        final doc = await source.fetchLyrics(candidates.single);
        expect(requestCount, 1);
        expect(doc!.syncType, LyricSyncType.line);
        expect(doc.lines.single.originalText, 'Look at the stars');
      },
    );

    test(
      'fetches /api/get/{id} when inline lyrics are absent and returns null on 404',
      () async {
        final client = MockClient((request) async {
          if (request.url.path == '/api/get/404') {
            return http.Response('Not Found', 404);
          }
          expect(request.url.path, '/api/get/99');
          return jsonHttpResponse({
            'id': 99,
            'trackName': 'Fix You',
            'artistName': 'Coldplay',
            'syncedLyrics': '[00:10.00]When you try your best',
          });
        });

        final source = LrclibLyricsSource(client: client);
        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrclib,
            id: '99',
            title: 'Fix You',
            artists: ['Coldplay'],
          ),
        );
        expect(doc!.lines.single.originalText, 'When you try your best');

        final missing = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrclib,
            id: '404',
            title: 'Missing',
          ),
        );
        expect(missing, isNull);
      },
    );

    test(
      'returns null on /api/get/{id} fallback when instrumental is true',
      () async {
        final client = MockClient((request) async {
          expect(request.url.path, '/api/get/77');
          return jsonHttpResponse({
            'id': 77,
            'trackName': 'Theme',
            'artistName': 'Composer',
            'instrumental': true,
            'plainLyrics': 'Instrumental',
          });
        });

        final source = LrclibLyricsSource(client: client);
        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrclib,
            id: '77',
            title: 'Theme',
          ),
        );
        expect(doc, isNull);
      },
    );
  });

  group('LyricsRepository', () {
    test('isolates failing providers during concurrent searchAll', () async {
      final repo = LyricsRepository(
        sources: [
          StubLyricsSource(
            id: LyricSourceId.netease,
            onSearch: (_, _) async => throw const SocketException('offline'),
          ),
          StubLyricsSource(
            id: LyricSourceId.qq,
            onSearch: (_, _) async => const [
              LyricCandidate(
                sourceId: LyricSourceId.qq,
                id: '1',
                title: '晴天',
                artists: ['周杰伦'],
                durationMs: 269000,
                hasVerbatimHint: true,
              ),
            ],
          ),
        ],
      );

      final results = await repo.searchAll(
        const LyricSearchQuery(
          title: '晴天',
          artists: ['周杰伦'],
          durationMs: 269000,
        ),
      );
      expect(results, hasLength(1));
      expect(results.single.candidate.sourceId, LyricSourceId.qq);
      expect(results.single.score, 1.0);
    });

    test(
      'fetchBestMatch prefers verbatim and source priority within high-confidence tier',
      () async {
        const verbatimDoc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: '逐字歌词',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 1500, text: '逐字'),
                LyricSyllable(startMs: 1500, endMs: 2000, text: '歌词'),
              ],
            ),
          ],
        );
        const lineDoc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: '行级歌词')],
        );

        final repo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'ne-line',
                  title: '晴天',
                  artists: ['周杰伦'],
                  durationMs: 269000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.qq,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.qq,
                  id: 'qq-verbatim',
                  title: '晴天',
                  artists: ['周杰伦'],
                  durationMs: 274000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => verbatimDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.kugou,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.kugou,
                  id: 'kg-verbatim-perfect',
                  title: '晴天',
                  artists: ['周杰伦'],
                  durationMs: 269000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => verbatimDoc,
            ),
          ],
        );

        // NetEase returns line-only; QQ (priority #2, high-confidence 0.97)
        // beats Kugou (priority #3, score 1.0) because both are high-confidence verbatim.
        final match = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: '晴天',
            artists: ['周杰伦'],
            durationMs: 269000,
          ),
          enabledSources: const [
            LyricSourceId.netease,
            LyricSourceId.qq,
            LyricSourceId.kugou,
          ],
        );
        expect(match, isNotNull);
        expect(match!.candidate.sourceId, LyricSourceId.qq);
        expect(match.document!.syncType, LyricSyncType.verbatim);

        // In line-only mode (preferVerbatim: false), priority #1 NetEase wins immediately.
        final lineOnlyMatch = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: '晴天',
            artists: ['周杰伦'],
            durationMs: 269000,
          ),
          enabledSources: const [
            LyricSourceId.netease,
            LyricSourceId.qq,
            LyricSourceId.kugou,
          ],
          preferVerbatim: false,
        );
        expect(lineOnlyMatch, isNotNull);
        expect(lineOnlyMatch!.candidate.sourceId, LyricSourceId.netease);
      },
    );

    test(
      'fetchBestMatch keeps high-confidence line lyric instead of downgrading to fuzzy wrong-artist verbatim',
      () async {
        const lineDoc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: '鹿乃准确行级')],
        );
        const verbatimDoc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: '错歌手逐字',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 2000, text: '错歌手逐字'),
              ],
            ),
          ],
        );
        final repo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'kano-exact-line',
                  title: '天ノ弱',
                  artists: ['鹿乃'],
                  durationMs: 185000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.kugou,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.kugou,
                  id: 'wrong-artist-verbatim',
                  title: '天ノ弱',
                  artists: ['初音ミク'],
                  durationMs: 185000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => verbatimDoc,
            ),
          ],
        );

        final match = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: '天ノ弱',
            artists: ['鹿乃'],
            durationMs: 185000,
          ),
          enabledSources: const [LyricSourceId.netease, LyricSourceId.kugou],
          preferVerbatim: true,
        );
        expect(match, isNotNull);
        expect(match!.candidate.id, 'kano-exact-line');
      },
    );

    test(
      'fetchBestMatch falls back to highest-priority source when no verbatim exists',
      () async {
        const lineDoc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: '行级歌词')],
        );
        final repo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.lrclib,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.lrclib,
                  id: 'lrc-first',
                  title: '晴天',
                  artists: ['周杰伦'],
                  durationMs: 273000,
                  hasVerbatimHint: false,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'ne-line',
                  title: '晴天',
                  artists: ['周杰伦'],
                  durationMs: 269000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
          ],
        );

        // User put LRCLIB #1 and NetEase #2; NetEase is checked first for verbatim
        // but only yields line-level, so LRCLIB (#1 source) wins the line fallback.
        final match = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: '晴天',
            artists: ['周杰伦'],
            durationMs: 269000,
          ),
          enabledSources: const [LyricSourceId.lrclib, LyricSourceId.netease],
          preferVerbatim: true,
        );
        expect(match, isNotNull);
        expect(match!.candidate.sourceId, LyricSourceId.lrclib);
      },
    );

    test(
      'fetchBestMatch returns null when all candidates fall below minScore',
      () async {
        final repo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.lrclib,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.lrclib,
                  id: 'unrelated',
                  title: 'Totally Different Song',
                  artists: ['Other Artist'],
                  durationMs: 90000,
                ),
              ],
            ),
          ],
        );

        final match = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: '晴天',
            artists: ['周杰伦'],
            durationMs: 269000,
          ),
        );
        expect(match, isNull);
      },
    );

    test(
      'fetchBestMatch prefers synced line lyrics over plain lyrics and checks second verbatim candidate',
      () async {
        const plainDoc = LyricDocument(
          lines: [LyricLine(startMs: -1, originalText: 'Unsynced plain text')],
        );
        const lineDoc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: 'Synced line')],
        );
        const verbatimDoc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: 'Hi',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 2000, text: 'Hi'),
              ],
            ),
          ],
        );

        final repo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'ne-line-1',
                  title: 'Hello',
                  artists: ['Adele'],
                  durationMs: 200000,
                  hasVerbatimHint: true,
                ),
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'ne-verbatim-2',
                  title: 'Hello',
                  artists: ['Adele'],
                  durationMs: 200000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (c, _) async =>
                  c.id == 'ne-verbatim-2' ? verbatimDoc : lineDoc,
            ),
          ],
        );
        final verbatimMatch = await repo.fetchBestMatch(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Adele'],
            durationMs: 200000,
          ),
          enabledSources: const [LyricSourceId.netease],
          preferVerbatim: true,
        );
        expect(verbatimMatch?.candidate.id, 'ne-verbatim-2');

        final lineVsPlainRepo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'ne-plain',
                  title: 'Hello',
                  artists: ['Adele'],
                  durationMs: 200000,
                  hasVerbatimHint: false,
                ),
              ],
              onFetch: (_, _) async => plainDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.lrclib,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.lrclib,
                  id: 'lrc-synced',
                  title: 'Hello',
                  artists: ['Adele'],
                  durationMs: 200000,
                  hasVerbatimHint: false,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
          ],
        );
        final syncedMatch = await lineVsPlainRepo.fetchBestMatch(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Adele'],
            durationMs: 200000,
          ),
          enabledSources: const [LyricSourceId.netease, LyricSourceId.lrclib],
          preferVerbatim: false,
        );
        expect(syncedMatch?.candidate.id, 'lrc-synced');

        // Fuzzy tier: closer synced line match must beat weak wrong-artist verbatim.
        final fuzzyRepo = LyricsRepository(
          sources: [
            StubLyricsSource(
              id: LyricSourceId.qq,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.qq,
                  id: 'fuzzy-close-line',
                  title: '晴天 专辑版',
                  artists: ['周杰伦'],
                  durationMs: 269000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => lineDoc,
            ),
            StubLyricsSource(
              id: LyricSourceId.netease,
              onSearch: (_, _) async => const [
                LyricCandidate(
                  sourceId: LyricSourceId.netease,
                  id: 'fuzzy-weak-verbatim',
                  title: '晴天',
                  artists: ['翻唱歌手'],
                  durationMs: 269000,
                  hasVerbatimHint: true,
                ),
              ],
              onFetch: (_, _) async => verbatimDoc,
            ),
          ],
        );
        final fuzzyMatch = await fuzzyRepo.fetchBestMatch(
          const LyricSearchQuery(
            title: '晴天',
            artists: ['周杰伦'],
            durationMs: 269000,
          ),
          enabledSources: const [LyricSourceId.netease, LyricSourceId.qq],
          preferVerbatim: true,
        );
        expect(fuzzyMatch?.candidate.id, 'fuzzy-close-line');
      },
    );

    test(
      'LrclibLyricsSource single-encodes special characters in candidate id',
      () async {
        Uri? capturedUri;
        final source = LrclibLyricsSource(
          client: MockClient((request) async {
            capturedUri = request.url;
            return http.Response(
              jsonEncode({'syncedLyrics': '[00:01.00]Ok'}),
              200,
            );
          }),
        );
        await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrclib,
            id: 'a/b c',
            title: 'Test',
          ),
        );
        expect(capturedUri?.path, '/api/get/a%2Fb%20c');
        expect(capturedUri?.path, isNot(contains('%25')));
      },
    );

    test(
      'NeteaseLyricsSource throws SourceHttpException on non-200 JSON code',
      () async {
        final source = NeteaseLyricsSource(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'code': -460, 'msg': 'Cheating'}),
              200,
            ),
          ),
        );
        addTearDown(source.close);

        await expectLater(
          source.search(const LyricSearchQuery(title: 'Test')),
          throwsA(
            isA<SourceHttpException>()
                .having((e) => e.statusCode, 'statusCode', -460)
                .having((e) => e.message, 'message', contains('Cheating')),
          ),
        );
      },
    );

    test(
      'QqMusicLyricsSource preserves primary musicu HTTP error when smartbox returns empty',
      () async {
        final source = QqMusicLyricsSource(
          client: MockClient((request) async {
            if (request.url.host == 'u.y.qq.com') {
              return http.Response(
                'rate limit',
                429,
                headers: {'retry-after': '4'},
              );
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'song': {'itemlist': []},
                },
              }),
              200,
            );
          }),
        );
        addTearDown(source.close);

        await expectLater(
          source.search(const LyricSearchQuery(title: 'Test')),
          throwsA(
            isA<SourceHttpException>()
                .having((e) => e.statusCode, 'statusCode', 429)
                .having((e) => e.retryAfterHeader, 'retryAfterHeader', '4'),
          ),
        );
      },
    );

    test(
      'QqMusicLyricsSource splits timeout budget so smartbox can succeed after musicu hangs',
      () async {
        final source = QqMusicLyricsSource(
          timeout: const Duration(milliseconds: 120),
          client: MockClient((request) async {
            if (request.url.host == 'u.y.qq.com') {
              await Future<void>.delayed(const Duration(milliseconds: 500));
              return http.Response('{}', 200);
            }
            return http.Response(
              jsonEncode({
                'data': {
                  'song': {
                    'itemlist': [
                      {'id': '99', 'name': 'Test', 'singer': 'Artist'},
                    ],
                  },
                },
              }),
              200,
            );
          }),
        );
        addTearDown(source.close);

        final results = await source.search(
          const LyricSearchQuery(title: 'Test'),
        );
        expect(results, hasLength(1));
        expect(results.single.id, '99');
      },
    );

    test('LrclibLyricsSource always sets hasVerbatimHint to false', () async {
      final source = LrclibLyricsSource(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode([
              {
                'id': 1,
                'trackName': 'Test',
                'artistName': 'Artist',
                'syncedLyrics': '[00:01.00]Hello',
                'hasWordSync': true,
              },
            ]),
            200,
          ),
        ),
      );
      addTearDown(source.close);

      final results = await source.search(
        const LyricSearchQuery(title: 'Test'),
      );
      expect(results.single.hasVerbatimHint, isFalse);
    });

    test(
      'LyricsRepository strict tier enforces lyricMaxAutoFetchPerSource across buckets for the same source',
      () async {
        var fetchCalls = 0;
        final source = StubLyricsSource(
          id: LyricSourceId.netease,
          onSearch: (_, _) async => const [
            LyricCandidate(
              sourceId: LyricSourceId.netease,
              id: 'v1',
              title: 'Exact Song',
              artists: ['Artist'],
              hasVerbatimHint: true,
            ),
            LyricCandidate(
              sourceId: LyricSourceId.netease,
              id: 'v2',
              title: 'Exact Song',
              artists: ['Artist'],
              hasVerbatimHint: true,
            ),
            LyricCandidate(
              sourceId: LyricSourceId.netease,
              id: 'l1',
              title: 'Exact Song',
              artists: ['Artist'],
              hasVerbatimHint: false,
            ),
          ],
          onFetch: (_, _) async {
            fetchCalls++;
            return null;
          },
        );
        final repo = LyricsRepository(sources: [source]);
        addTearDown(repo.close);

        final match = await repo.fetchBestMatch(
          const LyricSearchQuery(title: 'Exact Song', artists: ['Artist']),
          enabledSources: const [LyricSourceId.netease],
          maxFetchAttempts: 10,
        );
        expect(match, isNull);
        expect(fetchCalls, AppConstants.lyricMaxAutoFetchPerSource);
      },
    );
  });
}
