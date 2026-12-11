import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations_en.dart';
import 'package:bragimint/l10n/app_localizations_zh.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/joox_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyric_source_registry.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/md5_digest.dart';
import 'package:bragimint/services/lyrics/migu_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qianqian_lyrics_source.dart';
import 'package:bragimint/services/metadata/lyric_backed_metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_repository.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_source_registry.dart';
import 'package:bragimint/services/retry_policy.dart';

http.Response _jsonResponse(Object payload, {int statusCode = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  group('Pure-Dart MD5 digest', () {
    test('matches standard RFC 1321 test vectors and UTF-8 strings', () {
      expect(md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(md5Hex('a'), '0cc175b9c0f1b6a831c399e269772661');
      expect(md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
      expect(md5Hex('message digest'), 'f96b697d7cb7938d525a2f31aaf161d0');
      // 56-byte boundary triggers a second 64-byte padding block.
      expect(
        md5Hex('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123'),
        '27eca74a76daae63f472b250b5bcff9d',
      );
      expect(
        md5Hex(
          'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789',
        ),
        'd174ab98d277d9f5a5611c2c9f419d9f',
      );
      expect(md5Hex('稻香'), '7cde2145bef063b156ed13fd6dae8ffc');
    });
  });

  group('MiguLyricsSource', () {
    test(
      'parses Migu search, covers, single-map singers, and metadata',
      () async {
        late http.Request captured;
        final source = MiguLyricsSource(
          client: MockClient((request) async {
            captured = request;
            return _jsonResponse({
              'songResultData': {
                'result': [
                  {
                    'id': '1140710811',
                    'contentId': '600929000000592480',
                    'copyrightId': '60054704974',
                    'name': '晴天',
                    'singers': {'id': '112', 'name': '周杰伦'},
                    'singerList': [
                      {'name': '周杰伦'},
                      {'name': 'Guest'},
                    ],
                    'albums': {'id': '8592', 'name': '叶惠美'},
                    'duration': '04:29',
                    'lyricUrl': 'http://d.musicapp.migu.cn/lyrics/qingtian.lrc',
                    'imgItems': [
                      {
                        'imgSizeType': '01',
                        'img': '/data/oss/resource/01.webp',
                      },
                      {
                        'imgSizeType': '02',
                        'img': 'http://d.musicapp.migu.cn/02.webp',
                      },
                      {
                        'imgSizeType': '03',
                        'img': 'http://d.musicapp.migu.cn/03.webp',
                      },
                    ],
                  },
                ],
              },
            });
          }),
        );
        addTearDown(source.close);

        final result = await source.searchWithDiagnostics(
          const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
        );

        expect(captured.url.host, 'c.musicapp.migu.cn');
        expect(captured.url.queryParameters['text'], '晴天 周杰伦');
        expect(captured.headers['Origin'], AppConstants.miguOrigin);
        expect(captured.headers['ua'], AppConstants.miguUserAgent);
        expect(result.issue, isNull);
        final candidate = result.candidates.single;
        expect(candidate.sourceId, LyricSourceId.migu);
        expect(candidate.id, '600929000000592480');
        expect(candidate.title, '晴天');
        expect(candidate.artists, ['周杰伦', 'Guest']);
        expect(candidate.album, '叶惠美');
        expect(candidate.durationMs, 269000);
        expect(
          candidate.extra['coverUrl'],
          'https://d.musicapp.migu.cn/03.webp',
        );
        expect(
          candidate.extra['coverFallbackUrl'],
          'https://d.musicapp.migu.cn/02.webp',
        );
        expect(
          candidate.extra['lyricUrl'],
          'https://d.musicapp.migu.cn/lyrics/qingtian.lrc',
        );
      },
    );

    test(
      'fetches lyric via strategy endpoint fallback and rejects untrusted host',
      () async {
        final source = MiguLyricsSource(
          client: MockClient((request) async {
            if (request.url.path.contains('/strategy/pc/listen/v1.0')) {
              expect(request.url.queryParameters['contentId'], 'cid-1');
              expect(request.url.queryParameters['copyrightId'], 'cr-1');
              return _jsonResponse({
                'data': {
                  'lrcUrl': 'http://d.musicapp.migu.cn/resolved/track.lrc',
                },
              });
            }
            if (request.url.host == 'd.musicapp.migu.cn') {
              expect(request.headers['Referer'], 'https://y.migu.cn/');
              return http.Response.bytes(
                utf8.encode('[00:29.45]故事的小黄花\n'),
                200,
              );
            }
            return http.Response('unexpected host', 404);
          }),
        );
        addTearDown(source.close);

        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.migu,
            id: 'cid-1',
            title: '晴天',
            artists: ['周杰伦'],
            album: '叶惠美',
            extra: {'contentId': 'cid-1', 'copyrightId': 'cr-1'},
          ),
        );
        expect(doc, isNotNull);
        expect(doc!.metadata.source, 'migu');
        expect(doc.metadata.title, '晴天');
        expect(doc.metadata.artist, '周杰伦');
        expect(doc.lines.single.originalText, '故事的小黄花');

        final blocked = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.migu,
            id: 'cid-2',
            title: 'Blocked',
            extra: {'lyricUrl': 'https://evil.example.com/track.lrc'},
          ),
        );
        expect(blocked, isNull);
      },
    );

    test(
      'surfaces HTTP status, Retry-After, and parse errors cleanly',
      () async {
        final source = MiguLyricsSource(
          client: MockClient(
            (_) async =>
                http.Response('busy', 503, headers: {'retry-after': '12'}),
          ),
        );
        addTearDown(source.close);
        final httpErr = await source.searchWithDiagnostics(
          const LyricSearchQuery(title: '晴天'),
        );
        expect(httpErr.issue?.state, LyricSourceHealthState.httpError);
        expect(httpErr.issue?.statusCode, 503);
        expect(httpErr.issue?.retryAfterHeader, '12');

        final parseSource = MiguLyricsSource(
          client: MockClient((_) async => http.Response('not json', 200)),
        );
        addTearDown(parseSource.close);
        final parseErr = await parseSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '晴天'),
        );
        expect(parseErr.issue?.state, LyricSourceHealthState.parseError);
      },
    );
  });

  group('QianqianLyricsSource', () {
    test(
      'signs params deterministically and parses tracks + tracklink fallback',
      () async {
        DateTime fixedClock() =>
            DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000);
        final expectedSign = QianqianLyricsSource.signParams({
          'appid': AppConstants.qianqianAppId,
          'pageNo': '1',
          'pageSize': '5',
          'type': '1',
          'word': '稻香 周杰伦',
        }, timestampSec: 1700000000)['sign'];
        expect(expectedSign, hasLength(32));

        late http.Request searchRequest;
        late http.Request trackLinkRequest;
        final source = QianqianLyricsSource(
          clock: fixedClock,
          client: MockClient((request) async {
            if (request.url.path == '/v1/search') {
              searchRequest = request;
              return _jsonResponse({
                'state': true,
                'errno': 22000,
                'data': {
                  'typeTrack': [
                    {
                      'TSID': 'T10065400429',
                      'assetId': 'T10065400429',
                      'title': '稻香',
                      'artist': [
                        {'name': '周杰伦'},
                      ],
                      'albumTitle': '魔杰座',
                      'duration': 223,
                      'pic': 'http://img01.dmhmusic.com/cover.jpg',
                      'lyric': '',
                    },
                  ],
                },
              });
            }
            if (request.url.path == '/v1/song/tracklink') {
              trackLinkRequest = request;
              return _jsonResponse({
                'errno': 22000,
                'data': {
                  'lyric':
                      'http://static-qianqian.taihe.com/lyrics/daoxiang.lrc',
                },
              });
            }
            if (request.url.host == 'static-qianqian.taihe.com') {
              return http.Response.bytes(
                utf8.encode('[00:10.00]还记得你说家是唯一的城堡\n'),
                200,
              );
            }
            return http.Response('not found', 404);
          }),
        );
        addTearDown(source.close);

        final candidates = await source.search(
          const LyricSearchQuery(title: '稻香', artists: ['周杰伦']),
          limit: 5,
        );

        expect(searchRequest.url.queryParameters['timestamp'], '1700000000');
        expect(searchRequest.url.queryParameters['sign'], expectedSign);
        expect(searchRequest.headers['from'], 'web');
        expect(searchRequest.headers['Referer'], AppConstants.qianqianReferer);

        final candidate = candidates.single;
        expect(candidate.sourceId, LyricSourceId.qianqian);
        expect(candidate.id, 'T10065400429');
        expect(candidate.title, '稻香');
        expect(candidate.artists, ['周杰伦']);
        expect(candidate.album, '魔杰座');
        expect(candidate.durationMs, 223000);
        expect(
          candidate.extra['coverUrl'],
          'https://img01.dmhmusic.com/cover.jpg',
        );

        final doc = await source.fetchLyrics(candidate);
        expect(trackLinkRequest.url.queryParameters['TSID'], 'T10065400429');
        expect(trackLinkRequest.url.queryParameters['sign'], isNotEmpty);
        expect(doc, isNotNull);
        expect(doc!.metadata.source, 'qianqian');
        expect(doc.metadata.album, '魔杰座');
        expect(doc.lines.single.originalText, '还记得你说家是唯一的城堡');

        final blocked = await source.fetchLyrics(
          candidate.copyWith(
            extra: {'lyricUrl': 'https://evil.example.com/a.lrc'},
          ),
        );
        expect(blocked, isNull);
      },
    );
  });

  group('JooxLyricsSource', () {
    test(
      'parses list-wrapped tracks, selects highest-res cover, and unwraps JSONP/base64 lyrics',
      () async {
        late http.Request searchRequest;
        late http.Request lyricRequest;
        final origB64 = base64Encode(utf8.encode('[00:05.00]Simple line\n'));
        final transB64 = base64Encode(utf8.encode('[00:05.00]简单的一句\n'));

        final source = JooxLyricsSource(
          client: MockClient((request) async {
            if (request.url.path.contains('/search_type')) {
              searchRequest = request;
              return _jsonResponse({
                'tracks': [
                  [
                    {
                      'id': 'track-id==',
                      'name': '晴天',
                      'album_name': '葉惠美',
                      'artist_list': [
                        {'name': '周杰倫'},
                      ],
                      'play_duration': 269,
                      'images': [
                        {'width': 100, 'url': 'http://image.joox.com/100'},
                        {'width': 1000, 'url': 'http://image.joox.com/1000'},
                        {'width': 300, 'url': 'http://image.joox.com/300'},
                      ],
                    },
                  ],
                ],
              });
            }
            if (request.url.path.contains('/web_lyric')) {
              lyricRequest = request;
              final payload = jsonEncode({
                'code': 0,
                'lyric': '${origB64.substring(0, 8)}\n${origB64.substring(8)}',
                'translate': transB64,
              });
              return http.Response.bytes(
                utf8.encode('MusicJsonCallback($payload)'),
                200,
              );
            }
            return http.Response('not found', 404);
          }),
        );
        addTearDown(source.close);

        final candidates = await source.search(
          const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
        );
        expect(searchRequest.headers['Origin'], AppConstants.jooxOrigin);
        expect(
          searchRequest.headers['X-Forwarded-For'],
          AppConstants.jooxForwardedForIp,
        );

        final candidate = candidates.single;
        expect(candidate.sourceId, LyricSourceId.joox);
        expect(candidate.id, 'track-id==');
        expect(candidate.durationMs, 269000);
        expect(candidate.extra['coverUrl'], 'https://image.joox.com/1000');
        expect(
          candidate.extra['coverFallbackUrl'],
          'https://image.joox.com/300',
        );

        final doc = await source.fetchLyrics(candidate);
        expect(lyricRequest.url.queryParameters['musicid'], 'track-id==');
        expect(doc, isNotNull);
        expect(doc!.metadata.source, 'joox');
        expect(doc.lines.single.originalText, 'Simple line');
        expect(doc.lines.single.translationText, '简单的一句');
      },
    );

    test(
      'returns null on JOOX non-zero JSONP status code or NULL lyric',
      () async {
        final source = JooxLyricsSource(
          client: MockClient(
            (_) async => http.Response(
              'MusicJsonCallback({"code":-1,"lyric":"NULL"})',
              200,
            ),
          ),
        );
        addTearDown(source.close);

        final doc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.joox,
            id: 'missing',
            title: 'Missing',
          ),
        );
        expect(doc, isNull);
      },
    );
  });

  group('Unified registry & repository integration', () {
    test('MetadataSourceRegistry wires all ten sources and labels cleanly', () {
      expect(
        MetadataSourceRegistry.allIds,
        AppConstants.defaultMetadataSourceOrder,
      );
      expect(
        MetadataSourceRegistry.allIds,
        hasLength(MetadataSourceId.values.length),
      );
      expect(
        MetadataSourceRegistry.defaultEnabledIds,
        AppConstants.defaultEnabledMetadataSources,
      );
      expect(
        MetadataSourceRegistry.defaultEnabledIds,
        isNot(contains(MetadataSourceId.migu)),
      );
      expect(
        MetadataSourceRegistry.defaultEnabledIds,
        isNot(contains(MetadataSourceId.qianqian)),
      );
      expect(
        MetadataSourceRegistry.defaultEnabledIds,
        isNot(contains(MetadataSourceId.joox)),
      );

      final l10nEn = AppLocalizationsEn();
      final l10nZh = AppLocalizationsZh();
      expect(
        MetadataSourceRegistry.labelOf(MetadataSourceId.migu, l10nEn),
        'Migu Music',
      );
      expect(
        MetadataSourceRegistry.labelOf(MetadataSourceId.migu, l10nZh),
        '咪咕音乐',
      );
      expect(
        MetadataSourceRegistry.labelOf(MetadataSourceId.qianqian, l10nEn),
        'Qianqian Music',
      );
      expect(
        MetadataSourceRegistry.labelOf(MetadataSourceId.qianqian, l10nZh),
        '千千音乐',
      );
      expect(
        MetadataSourceRegistry.labelOf(MetadataSourceId.joox, l10nEn),
        'JOOX',
      );

      for (final descriptor in MetadataSourceRegistry.descriptors) {
        expect(
          LyricSourceRegistry.descriptorOf(descriptor.scoreProfileSourceId),
          isNotNull,
        );
      }

      final client = MockClient((_) async => http.Response('', 500));
      final sources = MetadataSourceRegistry.createAll(client: client);
      addTearDown(() {
        for (final source in sources) {
          source.close();
        }
      });
      expect(sources, hasLength(MetadataSourceId.values.length));
      expect(
        sources.singleWhere((s) => s.id == MetadataSourceId.migu),
        isA<LyricBackedMetadataSource>(),
      );
      expect(
        sources.singleWhere((s) => s.id == MetadataSourceId.qianqian),
        isA<LyricBackedMetadataSource>(),
      );
      expect(
        sources.singleWhere((s) => s.id == MetadataSourceId.joox),
        isA<LyricBackedMetadataSource>(),
      );
    });

    test(
      'MetadataRepository ranks new lyric-backed metadata candidates accurately',
      () async {
        final migu = LyricBackedMetadataSource(
          id: MetadataSourceId.migu,
          inner: MiguLyricsSource(
            client: MockClient(
              (_) async => _jsonResponse({
                'songResultData': {
                  'result': [
                    {
                      'contentId': 'm-1',
                      'name': '稻香',
                      'singers': [
                        {'name': '周杰伦'},
                      ],
                      'albums': [
                        {'name': '魔杰座'},
                      ],
                      'duration': 223,
                      'imgItems': [
                        {
                          'imgSizeType': '03',
                          'img': 'https://d.musicapp.migu.cn/c.webp',
                        },
                      ],
                    },
                  ],
                },
              }),
            ),
          ),
        );
        final repository = MetadataRepository(
          sources: [migu],
          retryPolicy: RetryPolicy.none,
        );
        addTearDown(repository.close);

        final outcome = await repository.searchAll(
          const MetadataSearchQuery(
            title: '稻香',
            artists: ['周杰伦'],
            album: '魔杰座',
            durationMs: 223000,
          ),
          enabledSources: const {MetadataSourceId.migu},
        );
        expect(outcome.failedSourceCount, 0);
        expect(outcome.results, hasLength(1));
        final result = outcome.results.single;
        expect(result.score, greaterThan(0.95));
        expect(result.candidate.coverUrl, 'https://d.musicapp.migu.cn/c.webp');
      },
    );

    test(
      'LyricsRepository health probe handles all nine concrete sources',
      () async {
        final client = MockClient((_) async => http.Response('blocked', 403));
        final repository = LyricsRepository(
          sources: [
            for (final id in LyricSourceRegistry.allIds)
              id == LyricSourceId.amll
                  ? AmllTtmlDbSource(client: client, enableDiskCache: false)
                  : LyricSourceRegistry.create(id, client: client),
          ],
          retryPolicy: RetryPolicy.none,
        );
        addTearDown(repository.close);

        final diagnostics = await repository.checkSourcesHealth();
        expect(diagnostics.keys, orderedEquals(LyricSourceRegistry.allIds));
        for (final id in LyricSourceRegistry.allIds) {
          expect(
            diagnostics[id]?.state,
            LyricSourceHealthState.httpError,
            reason: '$id should report httpError on HTTP 403',
          );
        }
      },
    );
  });
}
