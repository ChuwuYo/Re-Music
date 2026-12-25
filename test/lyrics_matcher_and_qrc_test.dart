import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/lyrics_matcher.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/qrc_decryptor.dart';

LyricCandidate candidate({
  String id = '1',
  String title = 'Hello',
  List<String> artists = const ['Adele'],
  String album = '25',
  int? durationMs = 200000,
  LyricSourceId sourceId = LyricSourceId.netease,
  bool hasVerbatimHint = false,
  Map<String, String> extra = const {},
}) {
  return LyricCandidate(
    sourceId: sourceId,
    id: id,
    title: title,
    artists: artists,
    album: album,
    durationMs: durationMs,
    hasVerbatimHint: hasVerbatimHint,
    extra: extra,
  );
}

void main() {
  group('lyric source value objects', () {
    test('query keyword trims and includes at most two non-empty artists', () {
      const query = LyricSearchQuery(
        title: '  Hello  ',
        artists: ['', ' Adele ', '   ', 'Bruno Mars'],
      );
      expect(query.keyword, 'Hello Adele Bruno Mars');
      expect(query.copyWith(artists: []).keyword, 'Hello');
    });
  });

  group('LyricsMatcher.normalizeText', () {
    test('folds full-width ASCII, lowercases and collapses whitespace', () {
      expect(
        LyricsMatcher.normalizeText('  ＡＢＣ　１２３  ＨＥＬＬＯ!  '),
        'abc 123 hello',
      );
      expect(LyricsMatcher.normalizeText('Hello,\tworld!!!'), 'hello world');
    });

    test('removes punctuation and symbols but preserves world scripts', () {
      expect(
        LyricsMatcher.normalizeText('你好，世界！ カタカナ 한글 Привет 123'),
        '你好 世界 カタカナ 한글 привет 123',
      );
      expect(LyricsMatcher.normalizeText('A—B_C/D&E+F'), 'a b c d e f');
      expect(LyricsMatcher.normalizeText('!!! \t'), isEmpty);
    });
  });

  group('LyricsMatcher.score', () {
    test('perfect metadata receives 1.0', () {
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Adele'],
            album: '25',
            durationMs: 200000,
          ),
          candidate(),
        ),
        1.0,
      );
    });

    test('missing optional fields are excluded and redistributed', () {
      const query = LyricSearchQuery(title: 'Hello', artists: ['Adele']);
      final withoutMetadata = candidate(album: '', durationMs: null);
      expect(LyricsMatcher.score(query, withoutMetadata), 1.0);
      expect(
        LyricsMatcher.score(query.copyWith(album: '25'), withoutMetadata),
        1.0,
      );
      expect(
        LyricsMatcher.score(
          query.copyWith(durationMs: 200000),
          withoutMetadata,
        ),
        1.0,
      );
    });

    test('duration thresholds include every specified boundary', () {
      const query = LyricSearchQuery(
        title: 'Hello',
        artists: ['Adele'],
        album: '25',
        durationMs: 100000,
      );
      double scoreAt(int seconds) => LyricsMatcher.score(
        query,
        candidate(durationMs: (100000 + seconds * 1000)),
      );
      final exact = scoreAt(0);
      expect(scoreAt(2), exact);
      expect(scoreAt(3), closeTo(exact - (1 - 0.85) * 0.15, 1e-12));
      expect(scoreAt(5), closeTo(exact - (1 - 0.85) * 0.15, 1e-12));
      expect(scoreAt(6), closeTo(exact - 0.5 * 0.15, 1e-12));
      expect(scoreAt(10), closeTo(exact - 0.5 * 0.15, 1e-12));
      expect(scoreAt(11), closeTo(exact - 0.8 * 0.15, 1e-12));
      expect(scoreAt(15), closeTo(exact - 0.8 * 0.15, 1e-12));
      expect(scoreAt(16), closeTo(exact - 0.15, 1e-12));
      expect(scoreAt(-2), exact);
    });

    test(
      'artists match independently of order and penalize extras lightly',
      () {
        const query = LyricSearchQuery(
          title: 'Hello',
          artists: ['Adele', 'Bruno Mars'],
        );
        final reversed = candidate(artists: ['Bruno Mars', 'Adele']);
        expect(LyricsMatcher.score(query, reversed), 1.0);
        expect(
          LyricsMatcher.score(query, candidate(artists: ['Adele', 'Other'])),
          lessThan(1.0),
        );
        expect(
          LyricsMatcher.score(
            query.copyWith(artists: []),
            candidate(artists: []),
          ),
          1.0,
        );
        // Partial fuzzy artist match (< 0.85) must not double-count one
        // candidate artist across multiple query artists, while still keeping
        // extraPenalty for low-similarity unmatched candidates.
        final singlePartialScore = LyricsMatcher.score(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Alpha Band', 'Beta Band'],
          ),
          candidate(
            title: 'Hello',
            artists: ['Gamma Band'],
            album: '',
            durationMs: null,
          ),
        );
        final twoPartialScore = LyricsMatcher.score(
          const LyricSearchQuery(
            title: 'Hello',
            artists: ['Alpha Band', 'Beta Band'],
          ),
          candidate(
            title: 'Hello',
            artists: ['Gamma Band', 'Delta Band'],
            album: '',
            durationMs: null,
          ),
        );
        expect(singlePartialScore, lessThan(twoPartialScore));

        // Extra unmatched candidate artist incurs extraPenalty even when all
        // query artists match exactly.
        final withExtraArtist = LyricsMatcher.score(
          const LyricSearchQuery(title: 'Hello', artists: ['Taylor Swift']),
          candidate(
            title: 'Hello',
            artists: ['Taylor Swift', 'Drake'],
            album: '',
            durationMs: null,
          ),
        );
        final exactArtist = LyricsMatcher.score(
          const LyricSearchQuery(title: 'Hello', artists: ['Taylor Swift']),
          candidate(
            title: 'Hello',
            artists: ['Taylor Swift'],
            album: '',
            durationMs: null,
          ),
        );
        expect(withExtraArtist, lessThan(exactArtist));
      },
    );

    test('reordered title words and typo-level metadata still match', () {
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(title: 'Hello World', artists: []),
          candidate(title: 'World Hello', artists: []),
        ),
        1.0,
      );
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(title: 'Hello World', artists: []),
          candidate(title: 'Hello Wxrld', artists: []),
        ),
        greaterThan(0.8),
      );
    });

    test(
      'version-tag mismatch applies a multiplicative 0.45 title penalty',
      () {
        const query = LyricSearchQuery(title: 'Hello', artists: []);
        final tags = [
          'Hello (Live)',
          'Hello Remix',
          'Hello DJ',
          'Hello Instrumental',
          'Hello 伴奏',
          'Hello 纯音乐',
          'Hello 翻唱',
          'Hello Cover',
          'Hello Acoustic',
          'Hello 演唱会',
          'Hello 现场',
        ];
        for (final title in tags) {
          expect(
            LyricsMatcher.score(query, candidate(title: title, artists: [])),
            lessThan(0.4),
            reason: title,
          );
          expect(
            LyricsMatcher.score(
              LyricSearchQuery(title: title, artists: []),
              candidate(title: title, artists: []),
            ),
            1.0,
            reason: title,
          );
        }
      },
    );

    test('different version tags also count as mismatches', () {
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(title: 'Hello Live', artists: []),
          candidate(title: 'Hello Remix', artists: []),
        ),
        lessThan(0.7),
      );
    });

    test(
      'scorePrepared matches score across CJK, full-width, and threshold pruning',
      () {
        const query = LyricSearchQuery(
          title: 'Ｈｅｌｌｏ（Live）',
          artists: ['鹿乃', 'Adele'],
          album: '25',
          durationMs: 240000,
        );
        final candidates = [
          candidate(
            title: 'Hello (Live)',
            artists: ['Adele', '鹿乃'],
            album: '25',
            durationMs: 240500,
          ),
          candidate(
            title: 'Hello',
            artists: ['Adele'],
            album: '25',
            durationMs: 240000,
          ),
          candidate(
            title: 'Completely Unrelated Very Long Song Title',
            artists: ['鹿乃'],
            album: '25',
            durationMs: 240000,
          ),
        ];
        final preparedQuery = PreparedLyricQuery.from(query);
        for (final item in candidates) {
          final expected = LyricsMatcher.score(query, item);
          final preparedCandidate = PreparedLyricCandidate.from(item);
          expect(
            LyricsMatcher.scorePrepared(preparedQuery, preparedCandidate),
            closeTo(expected, 1e-12),
          );
          final pruned = LyricsMatcher.scorePrepared(
            preparedQuery,
            preparedCandidate,
            minScore: AppConstants.amllMinSearchScore,
          );
          if (expected >= AppConstants.amllMinSearchScore) {
            expect(pruned, closeTo(expected, 1e-12));
          } else {
            expect(pruned, lessThan(AppConstants.amllMinSearchScore));
          }
        }
      },
    );

    test('score stays in [0, 1] for empty and unrelated metadata', () {
      const query = LyricSearchQuery(title: '', artists: []);
      expect(LyricsMatcher.score(query, candidate()), 0.0);
      final unrelated = LyricsMatcher.score(
        const LyricSearchQuery(
          title: 'XYZ',
          artists: ['Nobody'],
          album: 'Unknown',
          durationMs: 1000,
        ),
        candidate(),
      );
      expect(unrelated, inInclusiveRange(0.0, 1.0));
      expect(unrelated, lessThan(0.5));
    });

    test(
      'rejects zero-title-similarity tracks even on same artist, album, and duration',
      () {
        const query = LyricSearchQuery(
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        final unrelatedSameAlbum = candidate(
          title: '以父之名',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
        );
        expect(
          LyricsMatcher.score(query, unrelatedSameAlbum),
          lessThan(AppConstants.lyricMinAutoMatchScore),
        );
      },
    );

    test('version marker uses word boundaries and band names stay matched', () {
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(title: 'Alive', artists: []),
          candidate(title: 'Alive (Live)', artists: []),
        ),
        lessThan(0.4),
      );
      expect(
        LyricsMatcher.score(
          const LyricSearchQuery(
            title: 'September',
            artists: ['Earth, Wind & Fire'],
          ),
          candidate(title: 'September', artists: ['Earth', 'Wind', 'Fire']),
        ),
        greaterThanOrEqualTo(0.95),
      );
    });

    test(
      'canonicalizes version markers and matches parenthesized artist aliases',
      () {
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Idol', artists: []),
            candidate(title: 'Idol (Off Vocal)', artists: []),
          ),
          lessThan(0.4),
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Idol (Live)', artists: []),
            candidate(title: 'Idol (现场)', artists: []),
          ),
          greaterThan(0.45),
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
            candidate(
              title: '晴天',
              artists: ['周杰伦 (Jay Chou)'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: '恋爱循环', artists: ['花泽香菜']),
            candidate(
              title: '恋爱循环',
              artists: ['千石抚子 (CV: 花泽香菜)'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Idol', artists: []),
            candidate(title: 'Idol (TV Size)', artists: []),
          ),
          lessThan(0.4),
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Vocalists Off', artists: []),
            candidate(title: 'Off Vocalists', artists: []),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Sized TV', artists: []),
            candidate(title: 'TV Sized', artists: []),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: '晴天', artists: ['周杰伦']),
            candidate(
              title: '晴天',
              artists: ['周杰伦 Jay Chou', '周杰伦 (Jay Chou)'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(
              title: '晴天',
              artists: ['周杰伦 Jay Chou', '周杰伦 (Jay Chou)'],
            ),
            candidate(
              title: '晴天',
              artists: ['周杰伦'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Duet', artists: ['A (B)', 'A']),
            candidate(
              title: 'Duet',
              artists: ['A', 'B'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
        expect(
          LyricsMatcher.score(
            const LyricSearchQuery(title: 'Duet', artists: ['A', 'A (B)']),
            candidate(
              title: 'Duet',
              artists: ['B', 'A'],
              album: '',
              durationMs: null,
            ),
          ),
          1.0,
        );
      },
    );
  });

  group('LyricsMatcher.rankCandidates', () {
    test(
      'places eligible matches ahead of weak matches and orders same-source by score',
      () {
        const query = LyricSearchQuery(
          title: 'Hello',
          artists: ['Adele'],
          album: '25',
          durationMs: 200000,
        );
        final results = LyricsMatcher.rankCandidates(query, [
          candidate(id: 'weak', title: 'Goodbye'),
          candidate(id: 'partial', title: 'Hello (Album Version)'),
          candidate(id: 'strong'),
        ]);
        expect(results.first.candidate.id, 'strong');
        expect(results.last.candidate.id, 'weak');
        expect(results[0].score, greaterThan(results[1].score));
      },
    );

    test(
      'high-confidence candidates strictly honor user source priority over small score gaps, while outranking fuzzy version mismatches',
      () {
        const query = LyricSearchQuery(
          title: '天ノ弱',
          artists: ['鹿乃'],
          durationMs: 185000,
        );
        final results = LyricsMatcher.rankCandidates(
          query,
          [
            // Exact 1.0 match from lower-priority Kugou (high-confidence tier)
            candidate(
              id: 'kugou-perfect',
              sourceId: LyricSourceId.kugou,
              title: '天ノ弱',
              artists: ['鹿乃'],
              durationMs: 185000,
              hasVerbatimHint: true,
            ),
            // High-confidence (>= 0.85) match from #1 AMLL (slightly lower score)
            candidate(
              id: 'amll-high',
              sourceId: LyricSourceId.amll,
              title: '天ノ弱 ',
              artists: ['鹿乃'],
              durationMs: 189000,
              hasVerbatimHint: true,
            ),
            // Fuzzy (< 0.85) Acoustic version mismatch from #1 AMLL
            candidate(
              id: 'amll-fuzzy-acoustic',
              sourceId: LyricSourceId.amll,
              title: '天ノ弱 (Acoustic)',
              artists: ['鹿乃'],
              durationMs: 185000,
              hasVerbatimHint: true,
            ),
          ],
          sourcePriority: const [LyricSourceId.amll, LyricSourceId.kugou],
        );
        expect(results.map((r) => r.candidate.id), [
          'amll-high',
          'kugou-perfect',
          'amll-fuzzy-acoustic',
        ]);
        expect(results[0].score, lessThan(results[1].score));
        expect(results[0].score, greaterThanOrEqualTo(0.85));
        expect(results[2].score, lessThan(0.85));
      },
    );

    test(
      'preferVerbatim ranks verbatim-capable sources ahead of line-only sources within the same confidence tier',
      () {
        const query = LyricSearchQuery(
          title: 'Hello',
          artists: ['Adele'],
          durationMs: 200000,
        );
        final results = LyricsMatcher.rankCandidates(
          query,
          [
            candidate(
              id: 'lrclib-line',
              sourceId: LyricSourceId.lrclib,
              title: 'Hello',
              artists: ['Adele'],
              durationMs: 200000,
              hasVerbatimHint: false,
            ),
            candidate(
              id: 'qq-verbatim',
              sourceId: LyricSourceId.qq,
              title: 'Hello',
              artists: ['Adele'],
              durationMs: 204000,
              hasVerbatimHint: true,
            ),
          ],
          sourcePriority: const [LyricSourceId.lrclib, LyricSourceId.qq],
          preferVerbatim: true,
        );
        expect(results.first.candidate.id, 'qq-verbatim');

        // When preferVerbatim is false (lineLrc), source priority wins directly.
        final lineModeResults = LyricsMatcher.rankCandidates(
          query,
          [
            candidate(
              id: 'lrclib-line',
              sourceId: LyricSourceId.lrclib,
              title: 'Hello',
              artists: ['Adele'],
              durationMs: 200000,
              hasVerbatimHint: false,
            ),
            candidate(
              id: 'qq-verbatim',
              sourceId: LyricSourceId.qq,
              title: 'Hello',
              artists: ['Adele'],
              durationMs: 204000,
              hasVerbatimHint: true,
            ),
          ],
          sourcePriority: const [LyricSourceId.lrclib, LyricSourceId.qq],
          preferVerbatim: false,
        );
        expect(lineModeResults.first.candidate.id, 'lrclib-line');
      },
    );

    test(
      'preserves input order on identical scores and handles empty input',
      () {
        final a = candidate(id: 'a', title: 'Hello', artists: []);
        final b = candidate(id: 'b', title: 'Hello', artists: []);
        final results = LyricsMatcher.rankCandidates(
          const LyricSearchQuery(title: 'Hello', artists: []),
          [a, b],
        );
        expect(results.map((result) => result.candidate.id), ['a', 'b']);
        expect(
          LyricsMatcher.rankCandidates(const LyricSearchQuery(title: 'x'), []),
          isEmpty,
        );
      },
    );

    test('fuzzy tier prioritizes closer score over source priority', () {
      const query = LyricSearchQuery(
        title: '晴天',
        artists: ['周杰伦'],
        durationMs: 269000,
      );
      final results = LyricsMatcher.rankCandidates(
        query,
        [
          candidate(
            id: 'weak-source1',
            sourceId: LyricSourceId.netease,
            title: '晴天',
            artists: ['翻唱歌手'],
            durationMs: 269000,
            hasVerbatimHint: true,
          ),
          candidate(
            id: 'stronger-source2',
            sourceId: LyricSourceId.qq,
            title: '晴天 专辑版',
            artists: ['周杰伦'],
            durationMs: 269000,
            hasVerbatimHint: true,
          ),
        ],
        sourcePriority: const [LyricSourceId.netease, LyricSourceId.qq],
      );
      expect(results.first.candidate.id, 'stronger-source2');
    });
  });

  group('QrcDecryptor', () {
    test('validates non-empty even-length hex', () {
      for (final valid in ['00', 'deadBEEF', '0123456789abcdef']) {
        expect(QrcDecryptor.isHex(valid), isTrue, reason: valid);
      }
      for (final invalid in ['', '0', 'xyz', '0g', '00 11']) {
        expect(QrcDecryptor.isHex(invalid), isFalse, reason: invalid);
      }
    });

    test('round-trips UTF-8 Chinese/English QRC XML deterministically', () {
      const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<QrcInfos>
  <LyricContent lyricid="123">
    <Lyric_1 LyricType="1" LyricContent="[0,5000]Hello world(0,500)Hello(500,1000) world&#10;[5000,5000]你好，世界！(0,500)你好(500,1000)世界" />
  </LyricContent>
</QrcInfos>''';
      final encrypted = QrcDecryptor.encryptToHex(xml);
      expect(encrypted, matches(RegExp(r'^[0-9A-F]+$')));
      expect(encrypted.length % 16, 0);
      expect(QrcDecryptor.decryptHex(encrypted), xml);
      expect(QrcDecryptor.decryptHex(encrypted.toLowerCase()), xml);
      expect(QrcDecryptor.encryptToHex(xml), encrypted);
    });

    test('round-trips empty, multi-block, and non-ASCII text', () {
      for (final text in [
        '',
        'Hello world!',
        'Longer than one DES block: ${List.filled(50, '字').join()}',
        'Emoji 🎵 and café',
      ]) {
        expect(QrcDecryptor.decryptHex(QrcDecryptor.encryptToHex(text)), text);
      }
    });

    test('rejects malformed hex, bad block lengths and invalid zlib', () {
      for (final invalid in ['', '0', 'GG', '00 11']) {
        expect(
          () => QrcDecryptor.decryptHex(invalid),
          throwsFormatException,
          reason: invalid,
        );
      }
      expect(() => QrcDecryptor.decryptHex('00'), throwsFormatException);
      // Eight zero bytes decrypt to arbitrary data that is not a zlib stream.
      expect(
        () => QrcDecryptor.decryptHex('0000000000000000'),
        throwsFormatException,
      );
      // A valid encrypted payload with its final byte damaged.
      final encrypted = QrcDecryptor.encryptToHex('Hello world');
      final damaged =
          encrypted.substring(0, encrypted.length - 2) +
          (encrypted.endsWith('00') ? '01' : '00');
      expect(() => QrcDecryptor.decryptHex(damaged), throwsFormatException);
    });

    test('rejects oversized decompressed QRC payloads', () {
      final bombHex = QrcDecryptor.encryptToHex(
        'a' * (AppConstants.lyricTextMaxBytes + 1024),
      );
      expect(() => QrcDecryptor.decryptHex(bombHex), throwsFormatException);
    });
  });
}
