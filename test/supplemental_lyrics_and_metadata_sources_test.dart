import 'dart:async';
import 'dart:convert';

import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/http_source_support.dart';
import 'package:bragimint/services/lyrics/joox_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lrcapi_lyrics_source.dart';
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

import 'support/http_fixtures.dart';
import 'support/image_fixtures.dart';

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

  group('LyricSourceHelpers URL and duration guards', () {
    test('enforces HTTPS, host suffixes, valid ports, and empty userInfo', () {
      expect(
        LyricSourceHelpers.trustedHttpUri(
          'https://migu.cn/a.lrc',
          allowedHostSuffixes: const ['migu.cn'],
        ),
        isNotNull,
      );
      expect(
        LyricSourceHelpers.trustedHttpUri(
          'https://d.musicapp.migu.cn:8443/a.lrc',
          allowedHostSuffixes: const ['migu.cn'],
        ),
        isNotNull,
      );
      for (final rejected in const [
        'http://d.musicapp.migu.cn/a.lrc',
        'https://user:pass@d.musicapp.migu.cn/a.lrc',
        'https://migu.cn@evil.com/a.lrc',
        'https://evilmigu.cn/a.lrc',
        'file:///etc/passwd',
        'javascript:alert(1)',
        'https://d.musicapp.migu.cn:0/a.lrc',
      ]) {
        expect(
          LyricSourceHelpers.trustedHttpUri(
            rejected,
            allowedHostSuffixes: const ['migu.cn'],
          ),
          isNull,
          reason: '$rejected must be rejected',
        );
      }

      final base = Uri.parse(AppConstants.miguResourceBaseUrl);
      expect(
        LyricSourceHelpers.resolveHttpsUrl('/data/01.webp', baseUri: base),
        'https://d.musicapp.migu.cn/data/01.webp',
      );
      expect(
        LyricSourceHelpers.resolveHttpsUrl('//cdn.migu.cn/01.webp'),
        'https://cdn.migu.cn/01.webp',
      );
      expect(
        LyricSourceHelpers.resolveHttpsUrl('ftp://cdn.migu.cn/01.webp'),
        isEmpty,
      );
      expect(LyricSourceHelpers.parseDurationMs(1e308), isNull);
      expect(
        LyricSourceHelpers.parseDurationMs('99999999999999999999999:00'),
        isNull,
      );
      expect(LyricSourceHelpers.parseDurationMs('04:29.5'), 269500);
    });
  });

  group('MiguLyricsSource', () {
    test(
      'parses Migu search, covers, single-map singers, relative covers, and metadata',
      () async {
        late http.Request captured;
        final source = MiguLyricsSource(
          client: MockClient((request) async {
            captured = request;
            return jsonHttpResponse({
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
                      {'imgSizeType': '01', 'img': '/data/oss/01.webp'},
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
                  {
                    'contentId': 'cid-relative',
                    'name': 'Relative Cover Track',
                    'singers': [
                      {'name': 'Singer'},
                    ],
                    'imgItems': [
                      {'imgSizeType': '01', 'img': '/data/oss/only-rel.webp'},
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
        expect(result.candidates, hasLength(2));

        final candidate = result.candidates.first;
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

        expect(
          result.candidates[1].extra['coverUrl'],
          'https://d.musicapp.migu.cn/data/oss/only-rel.webp',
        );
      },
    );

    test(
      'fetches via strategy fallback, follows trusted HTTPS redirects, and blocks untrusted redirects',
      () async {
        var untrustedReached = false;
        final source = MiguLyricsSource(
          client: MockClient((request) async {
            if (request.url.path.contains('/strategy/pc/listen/v1.0')) {
              expect(request.url.queryParameters['contentId'], 'cid-1');
              expect(request.url.queryParameters['copyrightId'], 'cr-1');
              return jsonHttpResponse({
                'data': {
                  'lrcUrl': 'http://d.musicapp.migu.cn/resolved/redirect.lrc',
                },
              });
            }
            if (request.url.toString() ==
                'https://d.musicapp.migu.cn/resolved/redirect.lrc') {
              return http.Response(
                '',
                302,
                headers: {'location': 'https://cdn.migu.cn/final/track.lrc'},
              );
            }
            if (request.url.toString() ==
                'https://cdn.migu.cn/final/track.lrc') {
              expect(request.headers['Referer'], 'https://y.migu.cn/');
              return http.Response.bytes(
                utf8.encode('[00:29.45]故事的小黄花\n'),
                200,
              );
            }
            if (request.url.toString() ==
                'https://d.musicapp.migu.cn/open-redirect.lrc') {
              return http.Response(
                '',
                302,
                headers: {'location': 'https://evil.example.com/payload.lrc'},
              );
            }
            if (request.url.host == 'evil.example.com') {
              untrustedReached = true;
              return http.Response('[00:01.00]evil', 200);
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
            extra: {'lyricUrl': 'https://d.musicapp.migu.cn/open-redirect.lrc'},
          ),
        );
        expect(blocked, isNull);
        expect(untrustedReached, isFalse);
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
      'signs params with independent verified MD5 digests and fetches via tracklink and direct URL',
      () async {
        // Pre-computed independently via OS MD5 for:
        // search:    appid=16073360&pageNo=1&pageSize=5&timestamp=1700000000&type=1&word=稻香 周杰伦<secret>
        // tracklink: TSID=T10065400429&appid=16073360&timestamp=1700000000<secret>
        const expectedSearchSign = 'aee5b01b771474d07e01752f4f51f86e';
        const expectedTrackLinkSign = 'ee78b718d4bf529ff5ff0ba10eafc40a';

        DateTime fixedClock() =>
            DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000);

        late http.Request searchRequest;
        var trackLinkCalls = 0;
        late http.Request trackLinkRequest;
        final source = QianqianLyricsSource(
          clock: fixedClock,
          client: MockClient((request) async {
            if (request.url.path == '/v1/search') {
              searchRequest = request;
              return jsonHttpResponse({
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
                    {
                      'TSID': 'T-DIRECT',
                      'title': '晴天',
                      'artist': {'name': '周杰伦'},
                      'lyric': 'http://static-qianqian.taihe.com/direct.lrc',
                    },
                  ],
                },
              });
            }
            if (request.url.path == '/v1/song/tracklink') {
              trackLinkCalls++;
              trackLinkRequest = request;
              return jsonHttpResponse({
                'errno': 22000,
                'data': {
                  'lyric': 'http://static-qianqian.taihe.com/daoxiang.lrc',
                },
              });
            }
            if (request.url.toString() ==
                'https://static-qianqian.taihe.com/daoxiang.lrc') {
              return http.Response.bytes(
                utf8.encode('[00:10.00]还记得你说家是唯一的城堡\n'),
                200,
              );
            }
            if (request.url.toString() ==
                'https://static-qianqian.taihe.com/direct.lrc') {
              return http.Response.bytes(
                utf8.encode('[00:05.00]直接命中歌词\n'),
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
        expect(searchRequest.url.queryParameters['sign'], expectedSearchSign);
        expect(searchRequest.headers['from'], 'web');
        expect(searchRequest.headers['Referer'], AppConstants.qianqianReferer);

        expect(candidates, hasLength(2));
        final candidate = candidates.first;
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
        expect(trackLinkCalls, 1);
        expect(trackLinkRequest.url.queryParameters['TSID'], 'T10065400429');
        expect(
          trackLinkRequest.url.queryParameters['sign'],
          expectedTrackLinkSign,
        );
        expect(doc, isNotNull);
        expect(doc!.metadata.source, 'qianqian');
        expect(doc.metadata.album, '魔杰座');
        expect(doc.lines.single.originalText, '还记得你说家是唯一的城堡');

        // Direct lyricUrl candidate skips tracklink completely.
        final directDoc = await source.fetchLyrics(candidates[1]);
        expect(trackLinkCalls, 1);
        expect(directDoc!.lines.single.originalText, '直接命中歌词');

        // Rejects untrusted domain both directly and via tracklink.
        final blocked = await source.fetchLyrics(
          candidate.copyWith(
            extra: {'lyricUrl': 'https://evil.example.com/a.lrc'},
          ),
        );
        expect(blocked, isNull);
      },
    );

    test(
      'surfaces HTTP 503, invalid JSON, API errno errors, and handles broken tracklink',
      () async {
        final httpErrSource = QianqianLyricsSource(
          client: MockClient(
            (_) async =>
                http.Response('busy', 503, headers: {'retry-after': '8'}),
          ),
        );
        addTearDown(httpErrSource.close);
        final httpIssue = (await httpErrSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '稻香'),
        )).issue;
        expect(httpIssue?.state, LyricSourceHealthState.httpError);
        expect(httpIssue?.statusCode, 503);
        expect(httpIssue?.retryAfterHeader, '8');

        final parseErrSource = QianqianLyricsSource(
          client: MockClient((_) async => http.Response('not-json', 200)),
        );
        addTearDown(parseErrSource.close);
        final parseIssue = (await parseErrSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '稻香'),
        )).issue;
        expect(parseIssue?.state, LyricSourceHealthState.parseError);

        final apiErrSource = QianqianLyricsSource(
          client: MockClient(
            (_) async => jsonHttpResponse({
              'state': false,
              'errno': 22001,
              'errmsg': 'bad sign',
            }),
          ),
        );
        addTearDown(apiErrSource.close);
        final apiIssue = (await apiErrSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '稻香'),
        )).issue;
        expect(apiIssue?.state, LyricSourceHealthState.parseError);
        expect(apiIssue?.message, contains('bad sign'));

        // tracklink HTTP 404 returns null cleanly; untrusted tracklink URL rejected.
        final tracklinkSource = QianqianLyricsSource(
          client: MockClient((request) async {
            if (request.url.queryParameters['TSID'] == 'missing') {
              return http.Response('missing', 404);
            }
            return jsonHttpResponse({
              'errno': 22000,
              'data': {'lyric': 'https://evil.example.com/x.lrc'},
            });
          }),
        );
        addTearDown(tracklinkSource.close);
        expect(
          await tracklinkSource.fetchLyrics(
            const LyricCandidate(
              sourceId: LyricSourceId.qianqian,
              id: 'missing',
              title: 'x',
              extra: {'tsid': 'missing'},
            ),
          ),
          isNull,
        );
        expect(
          await tracklinkSource.fetchLyrics(
            const LyricCandidate(
              sourceId: LyricSourceId.qianqian,
              id: 'evil',
              title: 'x',
              extra: {'tsid': 'evil'},
            ),
          ),
          isNull,
        );
      },
    );
  });

  group('JooxLyricsSource', () {
    test(
      'parses list/map tracks, chooses largest cover, and unwraps JSONP/unpadded base64 + translations',
      () async {
        late http.Request searchRequest;
        late http.Request lyricRequest;
        // Intentionally unpadded base64 strings to verify base64.normalize().
        final origB64 = base64Encode(
          utf8.encode('[00:05.00]Simple line\n'),
        ).replaceAll('=', '');
        final transB64 = base64Encode(
          utf8.encode('[00:05.00]简单的一句\n'),
        ).replaceAll('=', '');

        final source = JooxLyricsSource(
          client: MockClient((request) async {
            if (request.url.path.contains('/search_type')) {
              searchRequest = request;
              return jsonHttpResponse({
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
                  {
                    'id': 'map-item',
                    'name': 'Map Track',
                    'images': {
                      '0': {'width': 500, 'pic': 'http://image.joox.com/500'},
                    },
                  },
                ],
              });
            }
            if (request.url.path.contains('/web_lyric')) {
              lyricRequest = request;
              final payload = jsonEncode({
                'code': 0,
                'lyric': '${origB64.substring(0, 8)}\n${origB64.substring(8)}',
                'trans': transB64,
              });
              return http.Response.bytes(
                utf8.encode('musicJsonCallback($payload)'),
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
        expect(candidates, hasLength(2));

        final candidate = candidates.first;
        expect(candidate.sourceId, LyricSourceId.joox);
        expect(candidate.id, 'track-id==');
        expect(candidate.durationMs, 269000);
        expect(candidate.extra['coverUrl'], 'https://image.joox.com/1000');
        expect(
          candidate.extra['coverFallbackUrl'],
          'https://image.joox.com/300',
        );
        expect(candidates[1].extra['coverUrl'], 'https://image.joox.com/500');

        final doc = await source.fetchLyrics(candidate);
        expect(lyricRequest.url.queryParameters['musicid'], 'track-id==');
        expect(doc, isNotNull);
        expect(doc!.metadata.source, 'joox');
        expect(doc.lines.single.originalText, 'Simple line');
        expect(doc.lines.single.translationText, '简单的一句');
      },
    );

    test(
      'independently rejects non-zero JOOX code even with valid lyric and rejects NULL/null sentinels',
      () async {
        final validB64 = base64Encode(utf8.encode('[00:05.00]Valid\n'));
        final nonZeroCodeSource = JooxLyricsSource(
          client: MockClient(
            (_) async => http.Response(
              'MusicJsonCallback({"code":-1,"lyric":"$validB64"})',
              200,
            ),
          ),
        );
        addTearDown(nonZeroCodeSource.close);
        expect(
          await nonZeroCodeSource.fetchLyrics(
            const LyricCandidate(
              sourceId: LyricSourceId.joox,
              id: 'err-code',
              title: 'Err',
            ),
          ),
          isNull,
        );

        for (final sentinel in const ['NULL', 'null', '', '!!!not-base64!!!']) {
          final sentinelSource = JooxLyricsSource(
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'code': 0, 'lyric': sentinel}),
                200,
              ),
            ),
          );
          addTearDown(sentinelSource.close);
          expect(
            await sentinelSource.fetchLyrics(
              const LyricCandidate(
                sourceId: LyricSourceId.joox,
                id: 'sentinel',
                title: 'Sentinel',
              ),
            ),
            isNull,
            reason: 'lyric="$sentinel" must resolve to null',
          );
        }
      },
    );

    test(
      'surfaces JOOX search HTTP errors, parse errors, and API error codes',
      () async {
        final httpSource = JooxLyricsSource(
          client: MockClient(
            (_) async =>
                http.Response('limited', 429, headers: {'retry-after': '5'}),
          ),
        );
        addTearDown(httpSource.close);
        final httpIssue = (await httpSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '晴天'),
        )).issue;
        expect(httpIssue?.state, LyricSourceHealthState.httpError);
        expect(httpIssue?.statusCode, 429);
        expect(httpIssue?.retryAfterHeader, '5');

        final parseSource = JooxLyricsSource(
          client: MockClient((_) async => http.Response('invalid', 200)),
        );
        addTearDown(parseSource.close);
        expect(
          (await parseSource.searchWithDiagnostics(
            const LyricSearchQuery(title: '晴天'),
          )).issue?.state,
          LyricSourceHealthState.parseError,
        );

        final apiErrSource = JooxLyricsSource(
          client: MockClient(
            (_) async => jsonHttpResponse({'code': -100, 'msg': 'geo blocked'}),
          ),
        );
        addTearDown(apiErrSource.close);
        final apiIssue = (await apiErrSource.searchWithDiagnostics(
          const LyricSearchQuery(title: '晴天'),
        )).issue;
        expect(apiIssue?.state, LyricSourceHealthState.parseError);
        expect(apiIssue?.message, contains('geo blocked'));
      },
    );
  });

  group('Unified registry, retry policy, cover loading & health integration', () {
    test(
      'LyricsRepository.fetchLyrics retries transient HTTP 503 on Migu, Qianqian, and JOOX',
      () async {
        var miguAttempts = 0;
        var qianqianAttempts = 0;
        var jooxAttempts = 0;

        final client = MockClient((request) async {
          if (request.url.host == 'd.musicapp.migu.cn') {
            miguAttempts++;
            if (miguAttempts == 1) return http.Response('busy', 503);
            return http.Response.bytes(utf8.encode('[00:01.00]Migu OK\n'), 200);
          }
          if (request.url.host == 'static-qianqian.taihe.com') {
            qianqianAttempts++;
            if (qianqianAttempts == 1) return http.Response('busy', 503);
            return http.Response.bytes(
              utf8.encode('[00:01.00]Qianqian OK\n'),
              200,
            );
          }
          if (request.url.host == 'api.joox.com') {
            jooxAttempts++;
            if (jooxAttempts == 1) return http.Response('busy', 503);
            final b64 = base64Encode(utf8.encode('[00:01.00]JOOX OK\n'));
            return http.Response(jsonEncode({'code': 0, 'lyric': b64}), 200);
          }
          return http.Response('not found', 404);
        });

        final repository = LyricsRepository(
          sources: [
            MiguLyricsSource(client: client),
            QianqianLyricsSource(client: client),
            JooxLyricsSource(client: client),
          ],
          retryPolicy: RetryPolicy(maxRetries: 1, delay: (_) async {}),
        );
        addTearDown(repository.close);

        final miguDoc = await repository.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.migu,
            id: 'm1',
            title: 'T',
            extra: {'lyricUrl': 'https://d.musicapp.migu.cn/m.lrc'},
          ),
        );
        final qianqianDoc = await repository.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.qianqian,
            id: 'q1',
            title: 'T',
            extra: {'lyricUrl': 'https://static-qianqian.taihe.com/q.lrc'},
          ),
        );
        final jooxDoc = await repository.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.joox,
            id: 'j1',
            title: 'T',
          ),
        );

        expect(miguAttempts, 2);
        expect(qianqianAttempts, 2);
        expect(jooxAttempts, 2);
        expect(miguDoc?.lines.single.originalText, 'Migu OK');
        expect(qianqianDoc?.lines.single.originalText, 'Qianqian OK');
        expect(jooxDoc?.lines.single.originalText, 'JOOX OK');
      },
    );

    test(
      'MetadataSourceRegistry covers every MetadataSourceId and configures Kugou without lyric fallback',
      () async {
        expect(
          MetadataSourceRegistry.allIds.toSet(),
          MetadataSourceId.values.toSet(),
        );
        expect(
          MetadataSourceRegistry.allIds,
          hasLength(MetadataSourceId.values.length),
        );
        expect(
          MetadataSourceRegistry.defaultEnabledIds,
          MetadataSourceRegistry.descriptors
              .where((d) => d.defaultEnabled)
              .map((d) => d.id)
              .toSet(),
        );
        expect(
          MetadataSourceRegistry.defaultEnabledIds,
          AppConstants.defaultMetadataEnabledSources.toSet(),
        );
        expect(
          MetadataSourceRegistry.defaultEnabledIds,
          isNot(contains(MetadataSourceId.musicbrainz)),
        );
        expect(MetadataSourceRegistry.defaultEnabledIds, isNotEmpty);

        final client = MockClient((_) async => http.Response('', 500));
        final sources = MetadataSourceRegistry.createAll(client: client);
        addTearDown(() {
          for (final source in sources) {
            source.close();
          }
        });
        expect(sources, hasLength(MetadataSourceId.values.length));
        expect(
          sources.map((s) => s.id).toSet(),
          MetadataSourceId.values.toSet(),
        );

        // Kugou metadata descriptor disables lyric-only search fallback.
        var kugouRequests = 0;
        final kugouMeta =
            MetadataSourceRegistry.descriptorOf(MetadataSourceId.kugou).create(
              client: MockClient((_) async {
                kugouRequests++;
                return jsonHttpResponse({
                  'data': {'info': <Object?>[]},
                });
              }),
            );
        addTearDown(kugouMeta.close);
        expect(
          await kugouMeta.search(const MetadataSearchQuery(title: '稻香')),
          isEmpty,
        );
        expect(kugouRequests, 1);
      },
    );

    test(
      'MetadataRepository searches Migu and decodes WebP cover via converter',
      () async {
        var webpConverted = 0;
        final convertedCover = CoverImageData(
          bytes: samplePngBytes,
          mimeType: at.MimeType.png,
          width: 1,
          height: 1,
        );
        final migu = LyricBackedMetadataSource(
          id: MetadataSourceId.migu,
          inner: MiguLyricsSource(
            client: MockClient(
              (_) async => jsonHttpResponse({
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
                        {'imgSizeType': '03', 'img': '/data/oss/c.webp'},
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
          skipDnsValidation: true,
          webpConverter: (bytes) async {
            webpConverted++;
            expect(bytes, orderedEquals(sampleWebpVp8Bytes));
            return CoverCompressionResult(
              cover: convertedCover,
              originalBytes: bytes.length,
              compressedBytes: samplePngBytes.length,
            );
          },
          client: MockClient((request) async {
            if (request.url.toString() ==
                'https://d.musicapp.migu.cn/data/oss/c.webp') {
              return http.Response.bytes(
                sampleWebpVp8Bytes,
                200,
                headers: {'content-type': 'image/webp'},
              );
            }
            return http.Response('not found', 404);
          }),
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
        expect(
          result.candidate.coverUrl,
          'https://d.musicapp.migu.cn/data/oss/c.webp',
        );

        final coverResult = await repository.fetchCandidateCoverResult(
          result.candidate,
        );
        expect(coverResult.status, CoverFetchStatus.loaded);
        expect(coverResult.cover?.bytes, orderedEquals(samplePngBytes));
        expect(webpConverted, 1);
      },
    );

    test(
      'LyricsRepository health probe reports statusCode and ok across all nine sources',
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
          expect(
            diagnostics[id]?.statusCode,
            403,
            reason: '$id should report statusCode 403',
          );
        }

        final okClient = MockClient(
          (_) async => jsonHttpResponse({
            'songResultData': {
              'result': [
                {'contentId': '1', 'name': '稻香'},
              ],
            },
          }),
        );
        final miguRepo = LyricsRepository(
          sources: [MiguLyricsSource(client: okClient)],
          retryPolicy: RetryPolicy.none,
        );
        addTearDown(miguRepo.close);
        final miguHealth = (await miguRepo
            .checkSourcesHealth())[LyricSourceId.migu]!;
        expect(miguHealth.state, LyricSourceHealthState.ok);
        expect(miguHealth.candidateCount, 1);
      },
    );

    test(
      'LyricSourceHelpers.decodeSearchJsonResponse reports parseError for non-object JSON',
      () {
        final arrayResult = LyricSourceHelpers.decodeSearchJsonResponse(
          http.Response('[1, 2, 3]', 200),
          sourceLabel: 'TestSource',
        );
        expect(arrayResult.json, isNull);
        expect(arrayResult.issue?.state, LyricSourceHealthState.parseError);

        final scalarResult = LyricSourceHelpers.decodeSearchJsonResponse(
          http.Response('"hello"', 200),
          sourceLabel: 'TestSource',
        );
        expect(scalarResult.json, isNull);
        expect(scalarResult.issue?.state, LyricSourceHealthState.parseError);
      },
    );

    test(
      'LyricSourceHelpers.fetchTrustedText rejects oversized responses by maxBytes',
      () async {
        final client = MockClient.streaming((request, _) async {
          return http.StreamedResponse(
            Stream.fromIterable([utf8.encode('12345'), utf8.encode('67890')]),
            200,
          );
        });
        addTearDown(client.close);

        final rejected = await LyricSourceHelpers.fetchTrustedText(
          client,
          Uri.parse('https://cdn.example.com/lyric.lrc'),
          allowedHostSuffixes: const ['example.com'],
          headers: const {},
          timeout: const Duration(seconds: 2),
          sourceLabel: 'TestSource',
          maxBytes: 8,
        );
        expect(rejected, isNull);

        final accepted = await LyricSourceHelpers.fetchTrustedText(
          client,
          Uri.parse('https://cdn.example.com/lyric.lrc'),
          allowedHostSuffixes: const ['example.com'],
          headers: const {},
          timeout: const Duration(seconds: 2),
          sourceLabel: 'TestSource',
          maxBytes: 10,
        );
        expect(accepted, '1234567890');

        var canceled = false;
        final contentLengthClient = MockClient.streaming((request, _) async {
          final controller = StreamController<List<int>>(
            onCancel: () {
              canceled = true;
            },
          );
          return http.StreamedResponse(
            controller.stream,
            200,
            contentLength: 100,
          );
        });
        addTearDown(contentLengthClient.close);

        final rejectedByHeader = await LyricSourceHelpers.fetchTrustedText(
          contentLengthClient,
          Uri.parse('https://cdn.example.com/lyric.lrc'),
          allowedHostSuffixes: const ['example.com'],
          headers: const {},
          timeout: const Duration(seconds: 2),
          sourceLabel: 'TestSource',
          maxBytes: 10,
        );
        expect(rejectedByHeader, isNull);
        expect(canceled, isTrue);
      },
    );
  });

  group('LrcApiLyricsSource', () {
    const sampleTtml =
        '<tt xmlns="http://www.w3.org/ns/ttml" '
        'xmlns:itunes="http://music.apple.com/lyric-ttml-internal" '
        'itunes:timing="Word"><body><div>'
        '<p begin="1.000" end="2.500">'
        '<span begin="1.000" end="1.800">Hello </span>'
        '<span begin="1.800" end="2.500">World</span>'
        '</p></div></body></tt>';

    test(
      'parses TTML verbatim candidate, upgrades cover URL, and derives fallback',
      () async {
        late Uri requestedUri;
        final source = LrcApiLyricsSource(
          client: MockClient((request) async {
            requestedUri = request.url;
            return jsonHttpResponse([
              {
                'id': '1721460924',
                'title': '稻香',
                'artist': '周杰伦',
                'album': '魔杰座',
                'duration': 223.453,
                'cover': 'http://p1.music.126.net/example/cover.jpg',
                'cover_format':
                    'https://is1-ssl.mzstatic.com/image/{w}x{h}bb.jpg',
                'lrc_ttml': sampleTtml,
                'lrc': '[00:01.00]Fallback line',
              },
            ]);
          }),
        );
        addTearDown(source.close);

        final results = await source.search(
          const LyricSearchQuery(title: '稻香', artists: ['周杰伦'], album: '魔杰座'),
        );
        expect(requestedUri.host, 'api.lrc.cx');
        expect(requestedUri.path, '/jsonapi');
        expect(requestedUri.queryParameters['title'], '稻香');
        expect(requestedUri.queryParameters['artist'], '周杰伦');
        expect(requestedUri.queryParameters['album'], '魔杰座');

        expect(results, hasLength(1));
        final candidate = results.single;
        expect(candidate.sourceId, LyricSourceId.lrcapi);
        expect(candidate.durationMs, 223453);
        expect(candidate.hasVerbatimHint, isTrue);
        expect(
          candidate.extra['coverUrl'],
          'https://p1.music.126.net/example/cover.jpg',
        );
        expect(
          candidate.extra['coverFallbackUrl'],
          'https://is1-ssl.mzstatic.com/image/600x600bb.jpg',
        );

        final doc = await source.fetchLyrics(candidate);
        expect(doc, isNotNull);
        expect(doc!.metadata.rawFormat, LyricFormat.ttml);
        expect(doc.lines.single.originalText, 'Hello World');
      },
    );

    test(
      'falls back from untimed TTML to LRC and strips [!text] prefix',
      () async {
        final source = LrcApiLyricsSource(
          client: MockClient((_) async {
            return jsonHttpResponse([
              {
                'hash': 'abc123',
                'title': 'Plain Song',
                'artist': 'Artist A / Artist B',
                'lrc_ttml':
                    '<tt xmlns="http://www.w3.org/ns/ttml" '
                    'xmlns:itunes="http://music.apple.com/lyric-ttml-internal" '
                    'itunes:timing="None"><body><div>'
                    '<p><span begin="0:01.000" end="0:02.000">Untimed</span></p>'
                    '</div></body></tt>',
                'lrc': '[!text]First line\nSecond line',
                'duration': 1e308,
                'cover': 'https://user:pass@evil.example/cover.jpg',
                'cover_format': '//cdn.example.com/art/{w}x{h}bb.jpg',
              },
            ]);
          }),
        );
        addTearDown(source.close);

        final results = await source.search(
          const LyricSearchQuery(title: 'Plain Song'),
        );
        expect(results, hasLength(1));
        expect(results.single.hasVerbatimHint, isFalse);
        expect(results.single.artists, ['Artist A', 'Artist B']);
        expect(results.single.durationMs, isNull);
        expect(
          results.single.extra['coverUrl'],
          'https://cdn.example.com/art/600x600bb.jpg',
        );
        expect(results.single.extra['coverFallbackUrl'], isNull);

        final doc = await source.fetchLyrics(results.single);
        expect(doc, isNotNull);
        expect(doc!.lines.first.originalText, 'First line');

        final singleQuotedDoc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrcapi,
            id: 'single-quote',
            title: 'Plain Song',
            artists: [],
            extra: {
              'lrcTtml':
                  "<tt itunes:timing='none'><body><div>"
                  '<p><span begin="0:01.000" end="0:02.000">Untimed</span></p>'
                  '</div></body></tt>',
              'lrc': '[00:01.00]Fallback',
            },
          ),
        );
        expect(singleQuotedDoc!.lines.single.originalText, 'Fallback');

        const commentedTtml =
            "<!-- itunes:timing='none' -->"
            '<tt itunes:timing="Word"><body><div>'
            '<p begin="1s" end="2s"><span begin="1s" end="2s">Timed</span></p>'
            '</div></body></tt>';
        final commentedSource = LrcApiLyricsSource(
          client: MockClient(
            (_) async => jsonHttpResponse([
              {
                'id': 'commented',
                'title': 'Timed Song',
                'lrc_ttml': commentedTtml,
                'lrc': '[00:01.00]Fallback',
              },
            ]),
          ),
        );
        addTearDown(commentedSource.close);
        final commentedResults = await commentedSource.search(
          const LyricSearchQuery(title: 'Timed Song'),
        );
        expect(commentedResults.single.hasVerbatimHint, isTrue);
        final commentedDoc = await commentedSource.fetchLyrics(
          commentedResults.single,
        );
        expect(commentedDoc!.lines.single.originalText, 'Timed');

        final emptyDoc = await source.fetchLyrics(
          const LyricCandidate(
            sourceId: LyricSourceId.lrcapi,
            id: 'empty',
            title: 'Empty',
            artists: [],
            extra: {'lrcTtml': '<tt></tt>', 'lrc': '   '},
          ),
        );
        expect(emptyDoc, isNull);
      },
    );

    test(
      'handles non-list JSON safely and throws SourceHttpException on 503',
      () async {
        final nonListSource = LrcApiLyricsSource(
          client: MockClient((_) async => jsonHttpResponse({'error': 'none'})),
        );
        addTearDown(nonListSource.close);
        expect(
          await nonListSource.search(const LyricSearchQuery(title: 'Test')),
          isEmpty,
        );

        final failingSource = LrcApiLyricsSource(
          client: MockClient((_) async => http.Response('unavailable', 503)),
        );
        addTearDown(failingSource.close);
        await expectLater(
          failingSource.search(const LyricSearchQuery(title: 'Test')),
          throwsA(isA<SourceHttpException>()),
        );
      },
    );

    test(
      'registers LrcApi in MetadataSourceRegistry as default-disabled lyricBacked source',
      () async {
        final descriptor = MetadataSourceRegistry.descriptorOf(
          MetadataSourceId.lrcapi,
        );
        expect(descriptor.defaultEnabled, isFalse);

        final metaSource = descriptor.create(
          client: MockClient((_) async {
            return jsonHttpResponse([
              {
                'id': '42',
                'title': 'Song',
                'artist': 'Singer',
                'album': 'Album',
                'cover': 'http://cdn.example.com/cover.jpg',
                'cover_format': 'https://cdn.example.com/{w}x{h}bb.jpg',
                'lrc': '[00:01.00]Line',
              },
            ]);
          }),
        );
        addTearDown(metaSource.close);

        final results = await metaSource.search(
          const MetadataSearchQuery(title: 'Song'),
        );
        expect(results, hasLength(1));
        expect(results.single.sourceId, MetadataSourceId.lrcapi);
        expect(results.single.coverUrl, 'https://cdn.example.com/cover.jpg');
        expect(
          results.single.coverFallbackUrl,
          'https://cdn.example.com/600x600bb.jpg',
        );
      },
    );
  });
}
