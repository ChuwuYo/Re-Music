import 'package:flutter_test/flutter_test.dart';
import 'package:remusic/constants.dart';
import 'package:remusic/models/lyric_document.dart';
import 'package:remusic/services/lyrics/lyrics_matcher.dart';
import 'package:remusic/services/lyrics/lyrics_source.dart';
import 'package:remusic/services/lyrics/qrc_decryptor.dart';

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
      expect(query.copyWith(title: 'Hi').keyword, 'Hi Adele Bruno Mars');
      expect(query.copyWith(artists: []).keyword, 'Hello');
      expect(query.copyWith().durationMs, isNull);
      expect(
        query,
        const LyricSearchQuery(
          title: '  Hello  ',
          artists: ['', ' Adele ', '   ', 'Bruno Mars'],
        ),
      );
      expect(query.hashCode, query.copyWith().hashCode);
      expect(query.toString(), contains('LyricSearchQuery'));
    });

    test('candidate equality, copyWith and hashing include every field', () {
      final original = candidate(extra: const {'mid': 'abc'});
      final copy = original.copyWith();
      expect(copy, original);
      expect(copy.hashCode, original.hashCode);
      expect(copy, isNot(original.copyWith(id: '2')));
      expect(copy, isNot(original.copyWith(sourceId: LyricSourceId.qq)));
      expect(copy, isNot(original.copyWith(title: 'Other')));
      expect(copy, isNot(original.copyWith(artists: ['Other'])));
      expect(copy, isNot(original.copyWith(album: 'Other')));
      expect(copy, isNot(original.copyWith(durationMs: 1)));
      expect(copy, isNot(original.copyWith(hasVerbatimHint: true)));
      expect(copy, isNot(original.copyWith(extra: const {'mid': 'def'})));
      expect(
        original.copyWith(extra: const {'a': '1', 'b': '2'}).hashCode,
        original.copyWith(extra: const {'b': '2', 'a': '1'}).hashCode,
      );
      expect(original.toString(), contains('LyricCandidate'));
    });

    test('match result equality, copyWith and document are retained', () {
      const document = LyricDocument.empty;
      final value = candidate();
      final result = LyricMatchResult(candidate: value, score: 0.8);
      expect(result.copyWith(document: document).document, document);
      expect(result.copyWith(score: 0.4).score, 0.4);
      expect(
        result.copyWith(candidate: value.copyWith(id: '2')).candidate.id,
        '2',
      );
      expect(result.copyWith(), result);
      expect(result.hashCode, result.copyWith().hashCode);
      expect(result.toString(), contains('LyricMatchResult'));
    });

    test('source contract has default limit and close hook', () async {
      final source = _FakeLyricsSource();
      expect(source.id, LyricSourceId.lrclib);
      expect(await source.search(const LyricSearchQuery(title: 'x')), isEmpty);
      expect(source.seenLimit, AppConstants.lyricSearchLimit);
      expect(await source.fetchLyrics(candidate()), isNull);
      source.close();
      expect(source.closed, isTrue);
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
  });

  group('LyricsMatcher.rankCandidates', () {
    test('sorts descending outside the priority tie window', () {
      const query = LyricSearchQuery(
        title: 'Hello',
        artists: ['Adele'],
        album: '25',
        durationMs: 200000,
      );
      final results = LyricsMatcher.rankCandidates(query, [
        candidate(id: 'weak', title: 'Goodbye'),
        candidate(id: 'qq', sourceId: LyricSourceId.qq),
        candidate(id: 'strong'),
      ]);
      expect(results.first.candidate.id, 'strong');
      expect(results.last.candidate.id, 'weak');
      for (var i = 1; i < results.length; i++) {
        expect(
          results[i].score,
          lessThanOrEqualTo(results[i - 1].score + 0.02),
        );
      }
    });

    test('near ties use explicit source priority', () {
      final results = LyricsMatcher.rankCandidates(
        const LyricSearchQuery(title: 'Hello', artists: []),
        [
          candidate(id: 'netease', artists: []),
          candidate(id: 'qq', artists: [], sourceId: LyricSourceId.qq),
          candidate(id: 'lrclib', artists: [], sourceId: LyricSourceId.lrclib),
        ],
        sourcePriority: const [LyricSourceId.qq, LyricSourceId.netease],
      );
      expect(results.map((result) => result.candidate.id), [
        'qq',
        'netease',
        'lrclib',
      ]);
    });

    test('verbatim hint breaks same-source ties before raw score', () {
      final results = LyricsMatcher.rankCandidates(
        const LyricSearchQuery(title: 'Hello', artists: []),
        [
          candidate(id: 'plain', artists: []),
          candidate(
            id: 'verbatim',
            title: 'Hello!',
            artists: [],
            hasVerbatimHint: true,
          ),
        ],
      );
      expect(results.first.candidate.id, 'verbatim');
      expect(results.first.candidate.hasVerbatimHint, isTrue);
    });

    test(
      'ties outside a tiny window retain score order and input is stable',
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
  });
}

class _FakeLyricsSource extends LyricsSource {
  bool closed = false;
  int? seenLimit;

  @override
  LyricSourceId get id => LyricSourceId.lrclib;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    seenLimit = limit;
    return [];
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async => null;

  @override
  void close() => closed = true;
}
