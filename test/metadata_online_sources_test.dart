import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audiotags/audiotags.dart' as at;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kuwo_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';
import 'package:bragimint/services/metadata/deezer_metadata_source.dart';
import 'package:bragimint/services/metadata/gdstudio_metadata_source.dart';
import 'package:bragimint/services/metadata/itunes_metadata_source.dart';
import 'package:bragimint/services/metadata/lyric_backed_metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_repository.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/services/metadata/musicbrainz_metadata_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _searchQuery = MetadataSearchQuery(title: '晴天', artists: ['周杰伦']);
const _lyricQuery = LyricSearchQuery(title: '晴天', artists: ['周杰伦']);

// Valid, deterministic images. The PNG is a CRC-valid 1x1 RGB image.
final Uint8List _pngBytes = Uint8List.fromList([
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
]);

// A minimal lossless 1x1 WebP container (VP8L), with a correct RIFF size.
final Uint8List _webpBytes = () {
  final payload = <int>[
    0x56,
    0x50,
    0x38,
    0x4c,
    0x0d,
    0x00,
    0x2f,
    0x00,
    0x00,
    0x00,
    0x10,
    0x00,
    0x00,
    0x00,
  ];
  final bytes = Uint8List(12 + payload.length);
  bytes.setRange(0, 4, ascii.encode('RIFF'));
  final data = ByteData.sublistView(bytes);
  data.setUint32(4, 4 + payload.length, Endian.little);
  bytes.setRange(8, 12, ascii.encode('WEBP'));
  bytes.setRange(12, bytes.length, payload);
  return bytes;
}();

http.Response _json(Object body, {int statusCode = 200}) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

http.StreamedResponse _stream(
  List<List<int>> chunks, {
  int? contentLength,
  int statusCode = 200,
  Map<String, String> headers = const {},
}) => http.StreamedResponse(
  Stream<List<int>>.fromIterable(chunks),
  statusCode,
  contentLength: contentLength,
  headers: headers,
);

http.StreamedResponse _imageResponse(
  List<int> bytes, {
  String contentType = 'image/png',
}) => _stream(
  [bytes],
  contentLength: bytes.length,
  headers: {'content-type': contentType},
);

const _coverCandidate = MetadataCandidate(
  sourceId: MetadataSourceId.itunes,
  id: 'cover-1',
  title: '晴天',
);

class _StubLyricsSource extends LyricsSource {
  _StubLyricsSource({required this.id, required this.issue});

  @override
  final LyricSourceId id;

  final LyricSourceIssue? issue;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => const [];

  @override
  Future<({List<LyricCandidate> candidates, LyricSourceIssue? issue})>
  searchWithDiagnostics(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => (candidates: const <LyricCandidate>[], issue: issue);

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async => null;
}

class _StubMetadataSource extends MetadataSource {
  _StubMetadataSource({required this.id, required this.onSearch});

  @override
  final MetadataSourceId id;

  final Future<List<MetadataCandidate>> Function(
    MetadataSearchQuery query, {
    int limit,
  })
  onSearch;

  @override
  Future<List<MetadataCandidate>> search(
    MetadataSearchQuery query, {
    int limit = AppConstants.metadataSearchLimitPerSource,
  }) => onSearch(query, limit: limit);
}

Future<LyricCandidate> _singleKuwoCover(String cover) async {
  final source = KuwoLyricsSource(
    client: MockClient(
      (_) async => _json({
        'abslist': [
          {
            'MUSICRID': 'MUSIC_1',
            'SONGNAME': '晴天',
            'web_albumpic_short': cover,
          },
        ],
      }),
    ),
  );
  addTearDown(source.close);
  return (await source.search(_lyricQuery)).single;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Chinese lyric-backed metadata extraction', () {
    test('NetEase promotes al.picUrl to coverUrl and upgrades HTTPS', () async {
      final source = NeteaseLyricsSource(
        client: MockClient(
          (_) async => _json({
            'result': {
              'songs': [
                {
                  'id': 101,
                  'name': '晴天',
                  'ar': [
                    {'name': '周杰伦'},
                  ],
                  'al': {
                    'name': '叶惠美',
                    'picUrl': 'http://p1.music.126.net/cover.jpg',
                  },
                  'dt': 269000,
                },
              ],
            },
          }),
        ),
      );
      addTearDown(source.close);

      final candidate = (await source.search(_lyricQuery)).single;
      expect(candidate.id, '101');
      expect(candidate.artists, ['周杰伦']);
      expect(candidate.album, '叶惠美');
      expect(candidate.durationMs, 269000);
      expect(
        candidate.extra['coverUrl'],
        'https://p1.music.126.net/cover.jpg?param=800y800',
      );
      expect(
        candidate.extra['coverFallbackUrl'],
        'https://p1.music.126.net/cover.jpg',
      );
    });

    test('QQ Music builds the cover from album.mid, not song mid', () async {
      var requestCount = 0;
      final source = QqMusicLyricsSource(
        client: MockClient((request) async {
          requestCount++;
          expect(request.url.host, 'u.y.qq.com');
          return _json({
            'req_1': {
              'code': 0,
              'data': {
                'body': {
                  'song': {
                    'list': [
                      {
                        'id': 202,
                        'mid': 'SONGMID',
                        'name': '晴天',
                        'singer': [
                          {'name': '周杰伦'},
                        ],
                        'album': {'name': '叶惠美', 'mid': 'ALBUMMID'},
                        'interval': 269,
                      },
                    ],
                  },
                },
              },
            },
          });
        }),
      );
      addTearDown(source.close);

      final candidate = (await source.search(_lyricQuery)).single;
      expect(requestCount, 1, reason: 'musicu must not fall back to smartbox');
      expect(candidate.extra['mid'], 'SONGMID');
      expect(
        candidate.extra['coverUrl'],
        'https://y.gtimg.cn/music/photo_new/T002R800x800M000ALBUMMID.jpg',
      );
      expect(
        candidate.extra['coverFallbackUrl'],
        'https://y.gtimg.cn/music/photo_new/T002R500x500M000ALBUMMID.jpg',
      );
      expect(candidate.extra['coverUrl'], isNot(contains('SONGMID')));
    });

    test('Kugou expands union_cover and upgrades it to HTTPS', () async {
      final source = KugouLyricsSource(
        allowLyricFallback: false,
        client: MockClient((request) async {
          expect(request.url.host, 'mobilecdn.kugou.com');
          return _json({
            'status': 1,
            'data': {
              'info': [
                {
                  'hash': 'HASH303',
                  'songname': '晴天',
                  'singername': '周杰伦',
                  'album_name': '叶惠美',
                  'duration': 269,
                  'trans_param': {
                    'union_cover': 'http://imgsrc.kugou.com/{size}/cover.jpg',
                  },
                },
              ],
            },
          });
        }),
      );
      addTearDown(source.close);

      final candidate = (await source.search(_lyricQuery)).single;
      expect(
        candidate.extra['coverUrl'],
        'https://imgsrc.kugou.com/400/cover.jpg',
      );
      expect(
        candidate.extra['coverFallbackUrl'],
        'https://imgsrc.kugou.com/240/cover.jpg',
      );
    });

    test('Kugou without lyric fallback throws on HTTP 500', () async {
      final requestedHosts = <String>[];
      final source = KugouLyricsSource(
        allowLyricFallback: false,
        client: MockClient((request) async {
          requestedHosts.add(request.url.host);
          return http.Response('server error', 500);
        }),
      );
      addTearDown(source.close);

      await expectLater(
        source.search(_lyricQuery),
        throwsA(
          isA<LyricSourceHttpException>().having(
            (error) => error.statusCode,
            'statusCode',
            500,
          ),
        ),
      );
      expect(requestedHosts, ['mobilecdn.kugou.com']);
      expect(requestedHosts, isNot(contains('lyrics.kugou.com')));
    });

    test('Kuwo upgrades a 120px cover with a 120px fallback', () async {
      final candidate = await _singleKuwoCover('120/foo.jpg');
      expect(
        candidate.extra['coverUrl'],
        'https://img4.kuwo.cn/star/albumcover/500/foo.jpg',
      );
      expect(
        candidate.extra['coverFallbackUrl'],
        'https://img4.kuwo.cn/star/albumcover/120/foo.jpg',
      );
    });

    test('Kuwo preserves full HTTP URLs as HTTPS without a fallback', () async {
      final candidate = await _singleKuwoCover(
        'http://img.example.com/120/foo.jpg',
      );
      expect(
        candidate.extra['coverUrl'],
        'https://img.example.com/120/foo.jpg',
      );
      expect(candidate.extra.containsKey('coverFallbackUrl'), isFalse);
    });

    test('lyric-backed metadata surfaces diagnostic HTTP failures', () async {
      final source = LyricBackedMetadataSource(
        id: MetadataSourceId.kuwo,
        inner: _StubLyricsSource(
          id: LyricSourceId.kuwo,
          issue: const LyricSourceIssue(
            state: LyricSourceHealthState.httpError,
            statusCode: 503,
            message: 'upstream unavailable',
          ),
        ),
      );

      await expectLater(
        source.search(_searchQuery),
        throwsA(
          isA<MetadataSourceHttpException>()
              .having((error) => error.statusCode, 'statusCode', 503)
              .having(
                (error) => error.message,
                'message',
                'upstream unavailable',
              ),
        ),
      );
    });

    test('lyric-backed metadata surfaces diagnostic parse failures', () async {
      final source = LyricBackedMetadataSource(
        id: MetadataSourceId.kuwo,
        inner: _StubLyricsSource(
          id: LyricSourceId.kuwo,
          issue: const LyricSourceIssue(
            state: LyricSourceHealthState.parseError,
            message: 'invalid JSON',
          ),
        ),
      );

      await expectLater(
        source.search(_searchQuery),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'invalid JSON',
          ),
        ),
      );
    });

    test(
      'lyric-backed metadata surfaces diagnostic network failures',
      () async {
        final source = LyricBackedMetadataSource(
          id: MetadataSourceId.netease,
          inner: _StubLyricsSource(
            id: LyricSourceId.netease,
            issue: const LyricSourceIssue(
              state: LyricSourceHealthState.networkError,
              message: 'connection lost',
            ),
          ),
        );

        await expectLater(
          source.search(_searchQuery),
          throwsA(
            isA<http.ClientException>().having(
              (error) => error.message,
              'message',
              'connection lost',
            ),
          ),
        );
      },
    );
  });

  group('Non-Chinese online metadata sources', () {
    test('iTunes parses songs without splitting Earth, Wind & Fire', () async {
      late http.Request captured;
      final source = ItunesMetadataSource(
        client: MockClient((request) async {
          captured = request;
          return _json({
            'results': [
              {
                'trackId': 404,
                'trackName': 'September',
                'artistName': 'Earth, Wind & Fire',
                'collectionName': 'The Best of Earth, Wind & Fire',
                'trackTimeMillis': 215000,
                'artworkUrl100': 'http://music.example.com/100x100bb.jpg',
              },
            ],
          });
        }),
      );
      addTearDown(source.close);

      final candidate = (await source.search(_searchQuery)).single;
      expect(captured.url.path, '/search');
      expect(captured.url.queryParameters['entity'], 'song');
      expect(captured.url.queryParameters['media'], 'music');
      expect(candidate.id, '404');
      expect(candidate.title, 'September');
      expect(candidate.artists, ['Earth, Wind & Fire']);
      expect(candidate.album, 'The Best of Earth, Wind & Fire');
      expect(candidate.durationMs, 215000);
      expect(candidate.coverUrl, 'https://music.example.com/600x600bb.jpg');
      expect(
        candidate.coverFallbackUrl,
        'https://music.example.com/100x100bb.jpg',
      );
    });

    test(
      'Deezer prefers contributors and cover_xl with cover_big fallback',
      () async {
        final source = DeezerMetadataSource(
          client: MockClient(
            (_) async => _json({
              'data': [
                {
                  'id': 505,
                  'title': 'September',
                  'artist': {'name': 'Primary Artist'},
                  'contributors': [
                    {'name': 'Earth, Wind & Fire'},
                    {'name': 'Guest Vocalist'},
                    {'name': 'Earth, Wind & Fire'},
                  ],
                  'album': {
                    'title': 'The Best of Earth, Wind & Fire',
                    'cover_xl': 'http://cdn.example.com/xl.jpg',
                    'cover_big': 'http://cdn.example.com/big.jpg',
                    'cover_medium': 'http://cdn.example.com/medium.jpg',
                  },
                  'duration': 215,
                },
              ],
            }),
          ),
        );
        addTearDown(source.close);

        final candidate = (await source.search(_searchQuery)).single;
        expect(candidate.artists, ['Earth, Wind & Fire', 'Guest Vocalist']);
        expect(candidate.album, 'The Best of Earth, Wind & Fire');
        expect(candidate.durationMs, 215000);
        expect(candidate.coverUrl, 'https://cdn.example.com/xl.jpg');
        expect(candidate.coverFallbackUrl, 'https://cdn.example.com/big.jpg');
      },
    );

    test('Deezer throws on a HTTP 200 quota error', () async {
      final source = DeezerMetadataSource(
        client: MockClient(
          (_) async => _json({
            'error': {'type': 'QuotaException', 'code': 4},
          }),
        ),
      );
      addTearDown(source.close);

      await expectLater(
        source.search(_searchQuery),
        throwsA(
          isA<http.ClientException>().having(
            (error) => error.message,
            'message',
            contains('QuotaException'),
          ),
        ),
      );
    });

    test(
      'MusicBrainz escapes Lucene, sends User-Agent, selects official album',
      () async {
        late http.Request captured;
        final source = MusicBrainzMetadataSource(
          minRequestInterval: Duration.zero,
          client: MockClient((request) async {
            captured = request;
            return _json({
              'recordings': [
                {
                  'id': 'recording-1',
                  'title': '晴天',
                  'length': 269123,
                  'artist-credit': [
                    {
                      'name': '周杰伦',
                      'artist': {'name': '周杰伦'},
                    },
                  ],
                  'releases': [
                    {
                      'id': 'bootleg-release',
                      'title': 'Convention Bootleg',
                      'status': 'Official',
                      'release-group': {'primary-type': 'Bootleg'},
                    },
                    {
                      'id': 'compilation-release',
                      'title': 'Compilation',
                      'status': 'Official',
                      'release-group': {'primary-type': 'Compilation'},
                    },
                    {
                      'id': 'official-album-release',
                      'title': '叶惠美',
                      'status': 'Official',
                      'release-group': {'primary-type': 'Album'},
                    },
                  ],
                },
              ],
            });
          }),
        );
        addTearDown(source.close);

        final candidate = (await source.search(_searchQuery)).single;
        expect(
          captured.url.queryParameters['query'],
          'recording:"晴天" AND artist:"周杰伦"',
        );
        expect(
          captured.headers['User-Agent'],
          AppConstants.musicBrainzUserAgent,
        );
        expect(candidate.album, '叶惠美');
        expect(candidate.durationMs, 269123);
        expect(candidate.artists, ['周杰伦']);
        expect(candidate.extra['releaseId'], 'official-album-release');
        expect(
          candidate.coverUrl,
          'https://coverartarchive.org/release/official-album-release/front-500',
        );
      },
    );

    test('MusicBrainz.escapeLucene escapes every requested operator', () {
      expect(
        MusicBrainzMetadataSource.escapeLucene('? + / ( ) : "'),
        r'\? \+ \/ \( \) \: \"',
      );
    });

    test(
      'GD Studio accepts artist lists and resolves covers on demand',
      () async {
        final requests = <http.Request>[];
        final source = GdStudioMetadataSource(
          client: MockClient((request) async {
            requests.add(request);
            if (request.url.queryParameters['types'] == 'pic') {
              return _json({'url': 'https://gd.example.com/pic-500.jpg'});
            }
            return _json({
              'data': [
                {
                  'id': 606,
                  'name': '晴天',
                  'artist': [
                    '周杰伦',
                    {'name': 'Guest Singer'},
                  ],
                  'album': '叶惠美',
                  'pic_id': 'pic-606',
                  'source': 'tidal',
                },
              ],
            });
          }),
        );
        addTearDown(source.close);

        final candidate = (await source.search(_searchQuery)).single;
        expect(requests, hasLength(1));
        expect(requests.single.url.queryParameters['types'], 'search');
        expect(candidate.id, '606');
        expect(candidate.artists, ['周杰伦', 'Guest Singer']);
        expect(candidate.album, '叶惠美');
        expect(candidate.coverUrl, isNull);
        expect(candidate.extra['picId'], 'pic-606');

        final cover = await source.resolveCoverUrl(candidate);
        expect(cover, 'https://gd.example.com/pic-500.jpg');
        expect(requests, hasLength(2));
        expect(requests.last.url.queryParameters, {
          'types': 'pic',
          'source': 'tidal',
          'id': 'pic-606',
          'size': '500',
        });
      },
    );

    test('GD Studio accepts artist strings', () async {
      final source = GdStudioMetadataSource(
        client: MockClient(
          (_) async => _json([
            {
              'id': 607,
              'name': '晴天',
              'artist': '周杰伦 / Guest Singer',
              'album': '叶惠美',
            },
          ]),
        ),
      );
      addTearDown(source.close);

      final candidate = (await source.search(_searchQuery)).single;
      expect(candidate.artists, ['周杰伦', 'Guest Singer']);
      expect(candidate.coverUrl, isNull);
    });

    test('GD Studio throws a typed exception on HTTP 429', () async {
      final source = GdStudioMetadataSource(
        client: MockClient((_) async => http.Response('rate limited', 429)),
      );
      addTearDown(source.close);

      await expectLater(
        source.search(_searchQuery),
        throwsA(
          isA<MetadataSourceHttpException>().having(
            (error) => error.statusCode,
            'statusCode',
            429,
          ),
        ),
      );
    });
  });

  group('MetadataRepository ranking and error isolation', () {
    test(
      'custom keyword ranks exact metadata above an unrelated same-duration track',
      () {
        const query = MetadataSearchQuery(
          title: '',
          customKeyword: '周杰伦 晴天',
          durationMs: 269000,
        );
        const exact = MetadataCandidate(
          sourceId: MetadataSourceId.qq,
          id: 'exact',
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        const unrelated = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'unrelated',
          title: '红豆',
          artists: ['王菲'],
          album: '唱游',
          durationMs: 269000,
        );

        final results = MetadataRepository.rankCandidates(query, [
          unrelated,
          exact,
        ]);
        expect(results.first.candidate, exact);
        expect(results.first.score, greaterThan(0.8));
        expect(results.last.candidate, unrelated);
        expect(results.last.score, 0.0);
      },
    );

    test(
      'structured mode scores title, artists, album, and duration together',
      () {
        const query = MetadataSearchQuery(
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        const exact = MetadataCandidate(
          sourceId: MetadataSourceId.qq,
          id: 'exact',
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        const partial = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'partial',
          title: '晴天',
          artists: ['周杰伦'],
          album: '范特西',
          durationMs: 269000,
        );
        const differentDuration = MetadataCandidate(
          sourceId: MetadataSourceId.kugou,
          id: 'different-duration',
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 300000,
        );
        const wrongTitle = MetadataCandidate(
          sourceId: MetadataSourceId.kuwo,
          id: 'wrong-title',
          title: '夜曲',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );

        final results = MetadataRepository.rankCandidates(query, [
          wrongTitle,
          differentDuration,
          partial,
          exact,
        ]);
        expect(results.first.candidate, exact);
        expect(results.first.score, closeTo(1.0, 1e-9));
        expect(results[1].candidate, partial);
        expect(results[1].score, closeTo(0.95, 1e-9));
        expect(results[2].candidate, differentDuration);
        expect(results[2].score, lessThan(results[1].score));
        expect(results.last.candidate, wrongTitle);
        expect(results.last.score, 0.0);
      },
    );

    test(
      'searchAll isolates failures and counts only active sources',
      () async {
        final client = MockClient((request) async {
          if (request.url.host == 'itunes.apple.com') {
            return http.Response('server error', 500);
          }
          if (request.url.host == 'api.deezer.com') {
            return _json({
              'error': {'type': 'QuotaException', 'code': 4},
            });
          }
          throw http.ClientException('unexpected request', request.url);
        });
        final repository = MetadataRepository(
          sources: [
            ItunesMetadataSource(client: client),
            DeezerMetadataSource(client: client),
            _StubMetadataSource(
              id: MetadataSourceId.qq,
              onSearch:
                  (
                    _, {
                    limit = AppConstants.metadataSearchLimitPerSource,
                  }) async => [
                    MetadataCandidate(
                      sourceId: MetadataSourceId.qq,
                      id: 'working',
                      title: '晴天',
                      artists: const ['周杰伦'],
                    ),
                  ],
            ),
          ],
        );
        addTearDown(repository.close);

        final outcome = await repository.searchAll(
          _searchQuery,
          enabledSources: const {
            MetadataSourceId.qq,
            MetadataSourceId.itunes,
            MetadataSourceId.deezer,
          },
        );
        expect(outcome.totalSourceCount, 3);
        expect(outcome.failedSourceCount, 2);
        expect(outcome.allSourcesFailed, isFalse);
        expect(outcome.results, hasLength(1));
        expect(outcome.results.single.candidate.id, 'working');
      },
    );

    test(
      'searchAll reports allSourcesFailed when every active source fails',
      () async {
        final repository = MetadataRepository(
          sources: [
            _StubMetadataSource(
              id: MetadataSourceId.itunes,
              onSearch:
                  (
                    _, {
                    limit = AppConstants.metadataSearchLimitPerSource,
                  }) async => throw http.ClientException('offline'),
            ),
            _StubMetadataSource(
              id: MetadataSourceId.deezer,
              onSearch:
                  (
                    _, {
                    limit = AppConstants.metadataSearchLimitPerSource,
                  }) async => throw const FormatException('bad JSON'),
            ),
          ],
        );
        addTearDown(repository.close);

        final outcome = await repository.searchAll(
          _searchQuery,
          enabledSources: const {
            MetadataSourceId.itunes,
            MetadataSourceId.deezer,
          },
        );
        expect(outcome.results, isEmpty);
        expect(outcome.totalSourceCount, 2);
        expect(outcome.failedSourceCount, 2);
        expect(outcome.allSourcesFailed, isTrue);
      },
    );
  });

  group('MetadataRepository cover URI safety', () {
    const unsafeUris = [
      'file:///etc/passwd',
      'http://coverartarchive.org/release/abc/front-500',
      'https://u:p@example.com/a.jpg',
      'https://localhost/a.jpg',
      'https://127.0.0.1/a.jpg',
      'https://10.0.0.1/a.jpg',
      'https://172.16.0.1/a.jpg',
      'https://192.168.1.1/a.jpg',
      'https://169.254.169.254/latest/meta-data',
      'https://100.64.0.1/a.jpg',
      'https://[::1]/a.jpg',
      'https://[fc00::1]/a.jpg',
      'https://[fe80::1]/a.jpg',
      'https://[fec0::1]/a.jpg',
      'https://[::ffff:127.0.0.1]/a.jpg',
      'https://[64:ff9b::127.0.0.1]/a.jpg',
      'https://255.255.255.255/a.jpg',
    ];

    for (final url in unsafeUris) {
      test('rejects $url', () {
        expect(MetadataRepository.isSafeCoverUri(Uri.parse(url)), isFalse);
      });
    }

    test('allows the public Cover Art Archive and global IPv6 with ffff', () {
      expect(
        MetadataRepository.isSafeCoverUri(
          Uri.parse('https://coverartarchive.org/release/abc/front-500'),
        ),
        isTrue,
      );
      expect(
        MetadataRepository.isSafeCoverUri(
          Uri.parse('https://[2606:4700::ffff:1:2]/a.jpg'),
        ),
        isTrue,
      );
    });
  });

  group('MetadataRepository cover downloads', () {
    test('follows a safe 307 redirect and decodes PNG bytes', () async {
      final requestedUris = <Uri>[];
      final repository = MetadataRepository(
        sources: [],
        client: MockClient((request) async {
          requestedUris.add(request.url);
          if (request.url.host == 'coverartarchive.org') {
            return http.Response(
              '',
              307,
              headers: {'location': 'https://ia.us.archive.org/image.png'},
            );
          }
          expect(request.url.host, 'ia.us.archive.org');
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      addTearDown(repository.close);

      final cover = await repository.fetchCandidateCover(
        _coverCandidate.copyWith(
          coverUrl: 'https://coverartarchive.org/release/abc/front-500',
        ),
      );
      expect(cover, isNotNull);
      expect(cover!.bytes, orderedEquals(_pngBytes));
      expect(cover.mimeType, at.MimeType.png);
      expect((cover.width, cover.height), (1, 1));
      expect(requestedUris.map((uri) => uri.host), [
        'coverartarchive.org',
        'ia.us.archive.org',
      ]);
    });

    test('blocks a redirect to loopback without requesting it', () async {
      final requestedHosts = <String>[];
      final repository = MetadataRepository(
        sources: [],
        client: MockClient((request) async {
          requestedHosts.add(request.url.host);
          return http.Response(
            '',
            307,
            headers: {'location': 'http://127.0.0.1/secret.png'},
          );
        }),
      );
      addTearDown(repository.close);

      final cover = await repository.fetchCandidateCover(
        _coverCandidate.copyWith(
          coverUrl: 'https://coverartarchive.org/release/abc/front-500',
        ),
      );
      expect(cover, isNull);
      expect(requestedHosts, ['coverartarchive.org']);
      expect(requestedHosts, isNot(contains('127.0.0.1')));
    });

    test('aborts an oversized streamed body and uses the fallback', () async {
      final requestedUris = <Uri>[];
      var primaryStreamCancelled = false;
      final repository = MetadataRepository(
        sources: [],
        maxCoverBytes: 80,
        client: MockClient.streaming((request, _) async {
          requestedUris.add(request.url);
          if (request.url.host == 'oversized.example.com') {
            late final StreamController<List<int>> controller;
            controller = StreamController<List<int>>(
              onListen: () {
                controller.add([1, 2, 3, 4]);
                controller.add(Uint8List(32));
                controller.add(Uint8List(64));
              },
              onCancel: () => primaryStreamCancelled = true,
            );
            return http.StreamedResponse(
              controller.stream,
              200,
              headers: {'content-type': 'application/octet-stream'},
            );
          }
          expect(request.url.host, 'fallback.example.com');
          return _imageResponse(_pngBytes);
        }),
      );
      addTearDown(repository.close);

      final cover = await repository.fetchCandidateCover(
        _coverCandidate.copyWith(
          coverUrl: 'https://oversized.example.com/primary.png',
          coverFallbackUrl: 'https://fallback.example.com/fallback.png',
        ),
      );
      expect(cover, isNotNull);
      expect(cover!.bytes, orderedEquals(_pngBytes));
      expect(requestedUris.map((uri) => uri.host), [
        'oversized.example.com',
        'fallback.example.com',
      ]);
      expect(primaryStreamCancelled, isTrue);
    });

    test('WebP converter failure gracefully uses the fallback', () async {
      var converterCalls = 0;
      final requestedUris = <Uri>[];
      final repository = MetadataRepository(
        sources: [],
        webpConverter: (_) async {
          converterCalls++;
          throw const ProcessException('ffmpeg', [], 'executable missing', 127);
        },
        client: MockClient((request) async {
          requestedUris.add(request.url);
          if (request.url.host == 'webp.example.com') {
            return http.Response.bytes(
              _webpBytes,
              200,
              headers: {'content-type': 'image/webp'},
            );
          }
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      addTearDown(repository.close);

      final cover = await repository.fetchCandidateCover(
        _coverCandidate.copyWith(
          coverUrl: 'https://webp.example.com/primary.webp',
          coverFallbackUrl: 'https://fallback.example.com/fallback.png',
        ),
      );
      expect(cover, isNotNull);
      expect(cover!.bytes, orderedEquals(_pngBytes));
      expect(cover.mimeType, at.MimeType.png);
      expect(converterCalls, 1);
      expect(requestedUris.map((uri) => uri.host), [
        'webp.example.com',
        'fallback.example.com',
      ]);
    });

    test('caches a decoded cover across subsequent fetches', () async {
      var requestCount = 0;
      final repository = MetadataRepository(
        sources: [],
        client: MockClient((_) async {
          requestCount++;
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      addTearDown(repository.close);
      final candidate = _coverCandidate.copyWith(
        coverUrl: 'https://cdn.example.com/cover.png',
      );

      final first = await repository.fetchCandidateCover(candidate);
      final second = await repository.fetchCandidateCover(candidate);

      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(second!.bytes, orderedEquals(first!.bytes));
      expect(requestCount, 1);
    });

    test(
      'blocks cover download when DNS resolves hostname to a private IP',
      () async {
        var httpCalls = 0;
        final repository = MetadataRepository(
          sources: [],
          dnsLookup: (_) async => [InternetAddress('10.0.0.5')],
          client: MockClient((_) async {
            httpCalls++;
            return http.Response.bytes(_pngBytes, 200);
          }),
        );
        addTearDown(repository.close);

        final cover = await repository.fetchCandidateCover(
          _coverCandidate.copyWith(
            coverUrl: 'https://rebind.example.com/cover.png',
          ),
        );
        expect(cover, isNull);
        expect(httpCalls, 0);
      },
    );

    test(
      'caps album-only keyword matches and handles idempotent close',
      () async {
        const query = MetadataSearchQuery(
          title: '',
          customKeyword: '叶惠美',
          durationMs: 269000,
        );
        const albumOnly = MetadataCandidate(
          sourceId: MetadataSourceId.netease,
          id: 'ao',
          title: '以父之名',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        final ranked = MetadataRepository.rankCandidates(query, [albumOnly]);
        expect(ranked.single.score, lessThanOrEqualTo(0.40));

        final repository = MetadataRepository(sources: []);
        repository.close();
        repository.close();
        final afterClose = await repository.searchAll(query);
        expect(afterClose.results, isEmpty);
        expect(await repository.fetchCandidateCover(albumOnly), isNull);
      },
    );

    test(
      'distinguishes clean 404 (notFound, cached) from 500 failure (retryable) and uses MusicBrainz release-group fallback',
      () async {
        var notFoundRequests = 0;
        var transientRequests = 0;
        final repository = MetadataRepository(
          sources: [],
          client: MockClient((request) async {
            if (request.url.path == '/release/rel-1/front-500') {
              return http.Response('Not Found', 404);
            }
            if (request.url.path == '/release-group/rg-1/front-500') {
              return http.Response.bytes(
                _pngBytes,
                200,
                headers: {'content-type': 'image/png'},
              );
            }
            if (request.url.path == '/release/missing/front-500' ||
                request.url.path == '/release-group/missing-rg/front-500') {
              notFoundRequests++;
              return http.Response('Not Found', 404);
            }
            if (request.url.path == '/release/flaky/front-500') {
              transientRequests++;
              if (transientRequests == 1) {
                return http.Response('Server Error', 503);
              }
              return http.Response.bytes(
                _pngBytes,
                200,
                headers: {'content-type': 'image/png'},
              );
            }
            return http.Response('Not Found', 404);
          }),
        );
        addTearDown(repository.close);

        // 1. Release 404 falls back to release-group cover cleanly.
        final recovered = await repository.fetchCandidateCoverResult(
          _coverCandidate.copyWith(
            id: 'mb-fallback',
            coverUrl: 'https://coverartarchive.org/release/rel-1/front-500',
            coverFallbackUrl:
                'https://coverartarchive.org/release-group/rg-1/front-500',
          ),
        );
        expect(recovered.status, CoverFetchStatus.loaded);
        expect(recovered.cover, isNotNull);

        // 2. Both 404 -> CoverFetchStatus.notFound, negatively cached on 2nd call.
        final missingCandidate = _coverCandidate.copyWith(
          id: 'mb-missing',
          coverUrl: 'https://coverartarchive.org/release/missing/front-500',
          coverFallbackUrl:
              'https://coverartarchive.org/release-group/missing-rg/front-500',
        );
        final firstMissing = await repository.fetchCandidateCoverResult(
          missingCandidate,
        );
        final secondMissing = await repository.fetchCandidateCoverResult(
          missingCandidate,
        );
        expect(firstMissing.status, CoverFetchStatus.notFound);
        expect(secondMissing.status, CoverFetchStatus.notFound);
        expect(notFoundRequests, 2);

        // 3. HTTP 503 -> CoverFetchStatus.failed (NOT cached), retry succeeds.
        final flakyCandidate = _coverCandidate.copyWith(
          id: 'mb-flaky',
          coverUrl: 'https://coverartarchive.org/release/flaky/front-500',
          coverFallbackUrl: null,
        );
        final firstFlaky = await repository.fetchCandidateCoverResult(
          flakyCandidate,
        );
        final retryFlaky = await repository.fetchCandidateCoverResult(
          flakyCandidate,
        );
        expect(firstFlaky.status, CoverFetchStatus.failed);
        expect(retryFlaky.status, CoverFetchStatus.loaded);
        expect(transientRequests, 2);
      },
    );

    test(
      'default enabled metadata sources exclude Kuwo, Deezer, and GD Studio',
      () {
        expect(AppConstants.defaultEnabledMetadataSources, const {
          MetadataSourceId.netease,
          MetadataSourceId.qq,
          MetadataSourceId.kugou,
          MetadataSourceId.itunes,
          MetadataSourceId.musicbrainz,
        });
      },
    );
  });

  test('cover fixtures are valid and deterministic', () {
    final png = CoverImageService.inspectBytes(_pngBytes);
    expect(png, isNotNull);
    expect(png!.bytes, orderedEquals(_pngBytes));
    expect(png.mimeType, at.MimeType.png);
    expect((png.width, png.height), (1, 1));
    expect(CoverImageService.isWebpBytes(_webpBytes), isTrue);
  });
}
