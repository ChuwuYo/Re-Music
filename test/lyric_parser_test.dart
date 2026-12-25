import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';

LyricDocument parse(
  String raw, {
  LyricFormat? hint,
  bool splitInlineTranslation = true,
}) {
  return LyricParser.parse(
    raw,
    formatHint: hint,
    splitInlineTranslation: splitInlineTranslation,
  );
}

void main() {
  group('LyricParser format detection', () {
    test('normalizes BOM and line endings and detects empty/plain input', () {
      expect(LyricParser.detectFormat(''), LyricFormat.unknown);
      expect(LyricParser.detectFormat(' \r\n '), LyricFormat.unknown);
      expect(
        LyricParser.detectFormat('\uFEFFhello\r\nworld'),
        LyricFormat.plain,
      );
      expect(LyricParser.detectFormat('[00:01.00]hello'), LyricFormat.lineLrc);
    });

    test('detects TTML, YRC, QRC, KRC and enhanced LRC', () {
      expect(
        LyricParser.detectFormat('<tt xmlns="http://www.w3.org/ns/ttml"></tt>'),
        LyricFormat.ttml,
      );
      expect(
        LyricParser.detectFormat('<p begin="00:01.00">hello</p>'),
        LyricFormat.ttml,
      );
      expect(
        LyricParser.detectFormat('[0,1000](0,500,0)hello'),
        LyricFormat.yrc,
      );
      expect(LyricParser.detectFormat('[0,1000]hello(0,500)'), LyricFormat.qrc);
      expect(
        LyricParser.detectFormat('[0,1000]<0,500,0>hello'),
        LyricFormat.krc,
      );
      expect(
        LyricParser.detectFormat('[00:01.00]<00:01.00>hello'),
        LyricFormat.enhancedLrc,
      );
      expect(LyricParser.detectFormat('<Lyric_1>x</Lyric_1>'), LyricFormat.qrc);
      expect(LyricParser.detectFormat('[language:YQ==]'), LyricFormat.krc);
    });

    test('distinguishes verbatim LRC from chorus shorthand', () {
      expect(
        LyricParser.detectFormat('[00:26.76]你[00:26.94]的声'),
        LyricFormat.verbatimLrc,
      );
      expect(
        LyricParser.detectFormat('[00:12.00][01:12.00]Chorus'),
        LyricFormat.lineLrc,
      );
    });
  });

  group('LyricParser LRC', () {
    test('expands multi-timestamp choruses and stably sorts timestamps', () {
      final document = parse(
        '[00:05.00]later\n[00:12.00][01:12.00]Chorus\n'
        '[00:00.00]first\n[00:00.00]second',
      );
      expect(document.lines.map((line) => line.startMs), [
        0,
        0,
        5000,
        12000,
        72000,
      ]);
      expect(document.lines.map((line) => line.originalText), [
        'first',
        'second',
        'later',
        'Chorus',
        'Chorus',
      ]);
    });

    test('parses metadata and signed offset', () {
      final document = parse(
        '[ti:Title]\n[ar:Artist]\n[al:Album]\n[by:Me]\n'
        '[offset:-250]\n[00:01.00]hello',
      );
      expect(document.metadata.title, 'Title');
      expect(document.metadata.artist, 'Artist');
      expect(document.metadata.album, 'Album');
      expect(document.metadata.by, 'Me');
      expect(document.metadata.offsetMs, -250);
    });

    test('splits standard LRC inline translation only after zero', () {
      const sample =
          '[00:00.00]credit / keep\n[00:01.00]hello / world\n'
          '[00:02.00]no split';
      final document = parse(sample);
      expect(document.lines[0].translationText, isNull);
      expect(document.lines[0].originalText, 'credit / keep');
      expect(document.lines[1].translationText, 'world');
      expect(document.lines[1].originalText, 'hello');
      expect(document.lines[2].translationText, isNull);

      final unsplit = parse(sample, splitInlineTranslation: false);
      expect(unsplit.lines[1].originalText, 'hello / world');
      expect(unsplit.lines[1].translationText, isNull);
    });

    test('merges same-timestamp dual and triple lines but not credits', () {
      final document = parse(
        '[00:00.00]credit one\n[00:00.00]credit two\n'
        '[00:10.00]你好\n[00:10.00]hello\n[00:10.00]ni hao',
      );
      expect(document.lines[0].originalText, 'credit one');
      expect(document.lines[0].translationText, isNull);
      expect(document.lines[1].originalText, 'credit two');
      expect(document.lines[1].translationText, isNull);
      expect(document.lines[2].originalText, '你好');
      expect(document.lines[2].translationText, 'hello');
      expect(document.lines[2].romanizationText, 'ni hao');
      expect(document.lines, hasLength(3));
    });

    test('parses dirty adjacent end/start and trailing end timestamps', () {
      final document = parse(
        '[00:26.76]你[00:26.94]的[00:27.06]声[00:27.54]'
        '[00:27.57]音 [00:28.53][00:28.74]体[00:30.48]',
      );
      final line = document.lines.single;
      expect(line.startMs, 26760);
      expect(line.originalText, '你的声音 体');
      expect(line.endMs, 30480);
      expect(line.hasVerbatimTiming, isTrue);
      expect(line.syllables.map((syllable) => syllable.startMs), [
        26760,
        26940,
        27060,
        27570,
        28740,
      ]);
      expect(line.syllables.map((syllable) => syllable.endMs), [
        26940,
        27060,
        27540,
        28530,
        30480,
      ]);
      expect(line.syllables[3].text, '音 ');
      expect(line.syllables.last.endMs, 30480);
    });

    test('clamps 10ms rounding backtracks monotonically', () {
      final line = parse(
        '[00:32.01]A[00:32.02][00:32.00]B[00:32.01]',
      ).lines.single;
      expect(line.syllables, hasLength(2));
      expect(line.syllables[0].startMs, 32010);
      expect(line.syllables[0].endMs, 32020);
      expect(line.syllables[1].startMs, 32020);
      expect(line.syllables[1].endMs, 32020);

      final directBacktrack = parse(
        '[00:32.01]A[00:32.00]B[00:32.05]',
      ).lines.single;
      expect(directBacktrack.syllables[0].endMs, 32010);
      expect(directBacktrack.syllables[1].startMs, 32010);
      expect(directBacktrack.syllables[1].endMs, 32050);
    });

    test('splits verbatim inline translation tail after closing timestamp', () {
      final line = parse(
        '[00:27.22]ban [00:27.64][00:27.64]zong [00:29.95] / 班中最漂亮那人',
      ).lines.single;
      expect(line.originalText, 'ban zong');
      expect(line.translationText, '班中最漂亮那人');
      expect(line.syllables.last.endMs, 29950);
      expect(line.syllables.last.text, 'zong ');
    });

    test(
      'expands multiple leading timestamps on bracket-verbatim and enhanced LRC',
      () {
        final verbatim = parse('[00:10.00][01:10.00]Hel[00:10.40]lo[00:10.90]');
        expect(verbatim.lines, hasLength(2));
        expect(verbatim.lines[0].startMs, 10000);
        expect(verbatim.lines[0].endMs, 10900);
        expect(verbatim.lines[0].syllables.map((s) => s.startMs), [
          10000,
          10400,
        ]);
        expect(verbatim.lines[0].syllables.map((s) => s.endMs), [10400, 10900]);
        expect(verbatim.lines[1].startMs, 70000);
        expect(verbatim.lines[1].endMs, 70900);
        expect(verbatim.lines[1].syllables.map((s) => s.startMs), [
          70000,
          70400,
        ]);
        expect(verbatim.lines[1].syllables.map((s) => s.endMs), [70400, 70900]);

        final enhanced = parse('[00:10.00][01:10.00]Hel<00:10.40>lo<00:10.90>');
        expect(enhanced.lines, hasLength(2));
        expect(enhanced.lines[1].startMs, 70000);
        expect(enhanced.lines[1].endMs, 70900);
        expect(enhanced.lines[1].syllables.map((s) => s.startMs), [
          70000,
          70400,
        ]);

        final reverseOrder = parse(
          '[01:10.00][00:00.20]Hel[01:10.40]lo[01:10.90]',
        );
        expect(reverseOrder.lines, hasLength(2));
        expect(reverseOrder.lines[0].startMs, 200);
        expect(reverseOrder.lines[0].syllables.map((s) => s.startMs), [
          200,
          600,
        ]);

        final leadingSpace = parse('[00:10.00] [00:10.40]Hel[00:10.90]');
        expect(leadingSpace.lines.single.originalText, 'Hel');
        expect(leadingSpace.lines.single.syllables, hasLength(1));
        expect(leadingSpace.lines.single.syllables.single.startMs, 10400);
      },
    );

    test('parses enhanced LRC with and without first angle timestamp', () {
      final withAngle = parse(
        '[00:12.00]<00:12.00>Hel<00:12.40>lo<00:12.90>',
      ).lines.single;
      expect(withAngle.syllables.map((syllable) => syllable.text), [
        'Hel',
        'lo',
      ]);
      expect(withAngle.syllables.map((syllable) => syllable.startMs), [
        12000,
        12400,
      ]);
      expect(withAngle.syllables.last.endMs, 12900);
      final withoutAngle = parse(
        '[00:12.00]Hel<00:12.40>lo<00:12.90>',
      ).lines.single;
      expect(withoutAngle.syllables.map((syllable) => syllable.text), [
        'Hel',
        'lo',
      ]);
      expect(withoutAngle.originalText, 'Hello');
    });

    test('plain and empty input', () {
      final document = parse('  first line  \n\n second line \n');
      expect(document.lines.map((line) => line.originalText), [
        'first line',
        'second line',
      ]);
      expect(document.lines.every((line) => line.startMs == -1), isTrue);
      expect(parse(' \n ').isEmpty, isTrue);
    });
  });

  group('LyricParser YRC/QRC/KRC', () {
    test('NetEase YRC with JSON credit line', () {
      final document = parse(
        '{"t":0,"c":[{"tx":"作词: "},{"tx":"某某"}]}\n'
        '[1000,2000](1200,300,0)Hel(1500,700,0)lo',
      );
      expect(document.lines.first.startMs, 0);
      expect(document.lines.first.originalText, '作词: 某某');
      final line = document.lines.last;
      expect(line.startMs, 1000);
      expect(line.endMs, 3000);
      expect(line.originalText, 'Hello');
      expect(line.syllables.first.startMs, 1200);
      expect(line.syllables.first.endMs, 1500);
      expect(line.syllables.last.startMs, 1500);
      expect(line.syllables.last.endMs, 2200);
    });

    test('QQ QRC XML wrapper, entities and parenthesized text', () {
      final document = parse(
        '<Lyric_1 LyricContent="[ti:T&amp;X]&#10;[1000,2000]'
        'A&amp;(合)(1200,300)B(1500,500)"/>',
      );
      expect(document.metadata.title, 'T&X');
      final line = document.lines.single;
      expect(line.originalText, 'A&(合)B');
      expect(line.syllables.map((syllable) => syllable.text), ['A&(合)', 'B']);
      expect(line.syllables.first.startMs, 1200);
      expect(line.syllables.last.endMs, 2000);
    });

    test('Kugou KRC relative timing and base64 language tracks', () {
      final payload = jsonEncode({
        'content': [
          {
            'type': 1,
            'lyricContent': [
              ['trans line 1'],
              ['trans line 2'],
            ],
          },
          {
            'type': 0,
            'lyricContent': [
              [' ro ', '', 'man  '],
              ['two'],
            ],
          },
        ],
      });
      final encoded = base64.encode(utf8.encode(payload));
      final document = parse(
        '[ti:KRC]\n[language:$encoded]\n'
        '[1000,2000]<0,500,0>Hel<500,700,0>lo\n'
        '[4000,1000]<100,900,0>bye',
      );
      expect(document.metadata.title, 'KRC');
      expect(document.lines.first.syllables.first.startMs, 1000);
      expect(document.lines.first.syllables.first.endMs, 1500);
      expect(document.lines.first.syllables.last.startMs, 1500);
      expect(document.lines.first.syllables.last.endMs, 2200);
      expect(document.lines.first.translationText, 'trans line 1');
      expect(document.lines.first.romanizationText, 'ro man');
      expect(document.lines.last.translationText, 'trans line 2');
      expect(document.lines.last.romanizationText, 'two');
    });

    test(
      'aligns KRC language rows by input order before chronological sort',
      () {
        final payload = jsonEncode({
          'content': [
            {
              'type': 1,
              'lyricContent': [
                ['trans second'],
                ['trans first'],
              ],
            },
            {
              'type': 0,
              'lyricContent': [
                ['rom', 'second'],
                ['rom', 'first'],
              ],
            },
          ],
        });
        final encoded = base64.encode(utf8.encode(payload));
        final document = parse(
          '[language:$encoded]\n'
          '[4000,1000]<100,900,0>Second\n'
          '[1000,2000]<0,500,0>First',
        );
        expect(document.lines.map((l) => l.originalText), ['First', 'Second']);
        expect(document.lines.first.translationText, 'trans first');
        expect(document.lines.first.romanizationText, 'rom first');
        expect(document.lines.last.translationText, 'trans second');
        expect(document.lines.last.romanizationText, 'rom second');
      },
    );
  });

  group('LyricParser TTML', () {
    test('parses timed syllables, roles, background and time expressions', () {
      final document = parse('''
<tt xmlns="http://www.w3.org/ns/ttml"
    xmlns:ttm="http://www.w3.org/ns/ttml#metadata">
  <body><div>
    <p begin="00:00:01.000" end="4.5s" ttm:role="x-bg">
      <span begin="1.2s" end="1500ms">A&amp;</span>
      <span begin="1.5" dur="0.5s">&lt;B&gt;</span>
      <span ttm:role="x-translation">translation</span>
      <span ttm:role="x-roman">roman</span>
    </p>
    <p begin="00:06.000" dur="2s">
      <span begin="00:06.100" end="00:06.300">C</span>
    </p>
  </div></body>
</tt>''');
      final first = document.lines.first;
      expect(first.startMs, 1000);
      expect(first.endMs, 4500);
      expect(first.isBackgroundVocal, isTrue);
      expect(first.originalText, 'A&<B>');
      expect(first.syllables.map((syllable) => syllable.startMs), [1200, 1500]);
      expect(first.syllables.first.endMs, 1500);
      expect(first.syllables.last.endMs, 2000);
      expect(first.translationText, 'translation');
      expect(first.romanizationText, 'roman');
      expect(document.lines.last.startMs, 6000);
      expect(document.lines.last.endMs, 8000);
      expect(document.lines.last.syllables.single.startMs, 6100);
    });

    test(
      'extracts nested background spans without polluting the main line',
      () {
        final document = parse('''
<tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>
  <p begin="1s" end="5s">
    <span begin="1s" end="2s">Main</span>
    <span ttm:role="x-bg" begin="2.2s" end="3.5s">
      <span begin="2.2s" end="2.5s">Back</span><span begin="2.5s" end="3s">ground</span>
      <span ttm:role="x-translation">背景</span>
    </span>
    <span begin="3.5s" end="4s">line</span>
    <span ttm:role="x-roman">main roman</span>
  </p>
</div></body></tt>''');
        expect(document.lines, hasLength(2));
        final main = document.lines.first;
        expect(main.isBackgroundVocal, isFalse);
        expect(main.originalText, 'Mainline');
        expect(main.romanizationText, 'main roman');
        expect(main.syllables.map((s) => s.text), ['Main', 'line']);
        final background = document.lines.last;
        expect(background.isBackgroundVocal, isTrue);
        expect(background.startMs, 2200);
        expect(background.endMs, 3500);
        expect(background.originalText, 'Background');
        expect(background.translationText, '背景');
        expect(background.syllables.map((s) => s.text), ['Back', 'ground']);
      },
    );

    test('infers nested background timing from syllables', () {
      final document = parse(
        '<tt xmlns:ttm="urn:x"><p begin="1s" end="4s">'
        '<span ttm:role="x-bg"><span begin="1.5s" end="2s">Echo</span></span>'
        '<span begin="3s" end="3.5s">Main</span></p></tt>',
      );
      final background = document.lines.firstWhere(
        (line) => line.isBackgroundVocal,
      );
      expect(background.startMs, 1500);
      expect(background.endMs, 2000);
      expect(background.originalText, 'Echo');
      expect(document.lines.first.originalText, 'Main');

      final untimedBgDoc = parse(
        '<tt xmlns:ttm="urn:x"><p>'
        '<span begin="1s" end="2s">Main</span>'
        '<span ttm:role="x-bg" begin="2.5s">After</span>'
        '<span ttm:role="x-bg" begin="2s">AtEnd</span>'
        '</p></tt>',
      );
      expect(untimedBgDoc.lines[0].endMs, 2000);
      final bgAfter = untimedBgDoc.lines.firstWhere(
        (l) => l.originalText == 'After',
      );
      expect(bgAfter.startMs, 2500);
      expect(bgAfter.endMs, isNull);
      final bgAtEnd = untimedBgDoc.lines.firstWhere(
        (l) => l.originalText == 'AtEnd',
      );
      expect(bgAtEnd.startMs, 2000);
      expect(bgAtEnd.endMs, isNull);

      final explicitEndDoc = parse(
        '<tt xmlns:ttm="urn:x"><p begin="1s" end="5s">'
        '<span begin="1s" end="2s">Main</span>'
        '<span ttm:role="x-bg" begin="2.5s">Echo</span>'
        '</p></tt>',
      );
      final explicitBg = explicitEndDoc.lines.firstWhere(
        (l) => l.isBackgroundVocal,
      );
      expect(explicitBg.startMs, 2500);
      expect(explicitBg.endMs, 5000);
    });

    test('preserves inline spaces between English TTML word spans', () {
      final document = parse(
        '<tt><body><div><p begin="00:01.000" end="00:02.000">'
        '<span begin="00:01.000" end="00:01.500">Hello</span> '
        '<span begin="00:01.500" end="00:02.000">world</span>'
        '</p></div></body></tt>',
      );
      final line = document.lines.single;
      expect(line.originalText, 'Hello world');
      expect(line.syllables.map((s) => s.text), ['Hello ', 'world']);
    });
  });

  group('LyricParser sync classification and alignment', () {
    test('classifies all four sync types', () {
      expect(LyricParser.classifySyncType(null), LyricSyncType.none);
      expect(LyricParser.classifySyncType('   '), LyricSyncType.none);
      expect(LyricParser.classifySyncType('plain'), LyricSyncType.plain);
      expect(
        LyricParser.classifySyncType('[00:01.00]line'),
        LyricSyncType.line,
      );
      expect(
        LyricParser.classifySyncType('[00:01.00]a[00:02.00]b'),
        LyricSyncType.verbatim,
      );
    });

    test('cleans translation text', () {
      expect(LyricParser.cleanTranslationText(null), isNull);
      expect(LyricParser.cleanTranslationText('  '), isNull);
      expect(LyricParser.cleanTranslationText(' // '), isNull);
      expect(LyricParser.cleanTranslationText(' hello '), 'hello');
    });

    test('mergeTracks handles drift, missing lines and romanization', () {
      final original = LyricDocument(
        metadata: const LyricMetadata(title: 'keep'),
        lines: const [
          LyricLine(startMs: 1000, originalText: 'one'),
          LyricLine(startMs: 2000, originalText: 'two'),
          LyricLine(startMs: 3000, originalText: 'three'),
        ],
      );
      final translation = LyricDocument(
        lines: const [
          LyricLine(startMs: 1080, originalText: 'first'),
          LyricLine(startMs: 2920, originalText: 'third'),
        ],
      );
      final romanization = LyricDocument(
        lines: const [
          LyricLine(startMs: 1000, originalText: 'one roman'),
          LyricLine(startMs: 2080, originalText: 'two roman'),
          LyricLine(startMs: 3000, originalText: '//'),
        ],
      );
      final merged = LyricParser.mergeTracks(
        original: original,
        translation: translation,
        romanization: romanization,
      );
      expect(merged.metadata, original.metadata);
      expect(merged.lines.map((line) => line.originalText), [
        'one',
        'two',
        'three',
      ]);
      expect(merged.lines[0].translationText, 'first');
      expect(merged.lines[1].translationText, isNull);
      expect(merged.lines[2].translationText, 'third');
      expect(merged.lines[0].romanizationText, 'one roman');
      expect(merged.lines[1].romanizationText, 'two roman');
      expect(merged.lines[2].romanizationText, isNull);
      expect(original.lines[0].translationText, isNull);
    });

    test('mergeTracks rejects out-of-tolerance matches and keeps original', () {
      final original = LyricDocument(
        lines: const [LyricLine(startMs: 1000, originalText: 'one')],
      );
      final translation = LyricDocument(
        lines: const [LyricLine(startMs: 1200, originalText: 'too far')],
      );
      expect(
        LyricParser.mergeTracks(original: original, translation: translation),
        original,
      );
      expect(LyricParser.mergeTracks(original: original), original);
    });

    test('mergeTracks prioritizes exact timestamps over closer neighbors', () {
      const original = LyricDocument(
        lines: [
          LyricLine(startMs: 1000, originalText: 'A'),
          LyricLine(startMs: 1080, originalText: 'B'),
        ],
      );
      const translation = LyricDocument(
        lines: [
          LyricLine(startMs: 1050, originalText: 'tA'),
          LyricLine(startMs: 1080, originalText: 'tB'),
        ],
      );
      final merged = LyricParser.mergeTracks(
        original: original,
        translation: translation,
      );
      expect(merged.lines[0].translationText, 'tA');
      expect(merged.lines[1].translationText, 'tB');
    });

    test(
      'TTML handles nested spans in x-roman, self-closing spans, and malformed times',
      () {
        const ttml = '''
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata">
  <body><div>
    <p begin="1s" end="3s">
      <span begin="1s" end="1.2s"/>
      <span begin="1.2s" end="2s">你好</span>
      <span ttm:role="x-roman"><span begin="1.2s" end="1.6s">ni </span><span begin="1.6s" end="2s">hao</span></span>
      <span ttm:role="x-translation">Hello</span>
      <span ttm:role="x-translation"></span>
    </p>
    <p begin="NaN" end="1e309s">bad</p>
    <p begin="-5s" end="1s">negative</p>
  </div></body>
</tt>''';
        final doc = LyricParser.parse(ttml);
        expect(doc.lines, hasLength(1));
        expect(doc.lines.single.originalText, '你好');
        expect(doc.lines.single.romanizationText, 'ni hao');
        expect(doc.lines.single.translationText, 'Hello');
        expect(doc.lines.single.syllables.last.startMs, 1200);
        expect(doc.lines.single.syllables.last.text, '你好');
      },
    );

    test(
      'QRC avoids double XML unescaping and oversized integers do not throw',
      () {
        const qrc =
            '<Lyric_1 LyricContent="[1000,2000]&amp;lt;3(1000,500)\n'
            '[99999999999999999999,1000]overflow(0,100)"/>';
        final doc = LyricParser.parse(qrc);
        expect(doc.lines, hasLength(1));
        expect(doc.lines.single.originalText, '&lt;3');

        final yrcOverflow = LyricParser.parse(
          '[99999999999999999999,1000](0,100,0)hi',
          formatHint: LyricFormat.yrc,
        );
        expect(yrcOverflow.lines, isEmpty);
      },
    );

    test(
      'KRC language preserves alignment across null rows and skips null cells',
      () {
        final langJson = jsonEncode({
          'content': [
            {
              'type': 1,
              'lyricContent': [
                null,
                ['第二行', null, '译文'],
              ],
            },
          ],
        });
        final unpadded = base64
            .encode(utf8.encode(langJson))
            .replaceAll('=', '');
        final krc =
            '[LANGUAGE:$unpadded]\n'
            '[1000,1000]<0,500,0>One\n'
            '[2000,1000]<0,500,0>Two';
        final doc = LyricParser.parse(krc);
        expect(doc.lines, hasLength(2));
        expect(doc.lines[0].translationText, isNull);
        expect(doc.lines[1].translationText, '第二行译文');
      },
    );

    test('detects indented LRC as lineLrc instead of plain text', () {
      const indented = '  [00:01.00]Hello\n  [00:02.00]World';
      expect(LyricParser.detectFormat(indented), LyricFormat.lineLrc);
      final doc = LyricParser.parse(indented);
      expect(doc.syncType, LyricSyncType.line);
      expect(doc.lines, hasLength(2));
    });

    test('normalizeText removes first BOM and normalizes line endings', () {
      expect(LyricParser.normalizeText('\uFEFFa\r\nb\rc'), 'a\nb\nc');
      expect(LyricParser.normalizeText('a\uFEFFb\uFEFFc'), 'ab\uFEFFc');
    });

    test('parseLrcTimestamp scales 0/1/2/3+ fractional digits to ms', () {
      expect(LyricParser.parseLrcTimestamp(1, 2), 62000);
      expect(LyricParser.parseLrcTimestamp(0, 3, ''), 3000);
      expect(LyricParser.parseLrcTimestamp(0, 3, '4'), 3400);
      expect(LyricParser.parseLrcTimestamp(0, 3, '45'), 3450);
      expect(LyricParser.parseLrcTimestamp(0, 3, '456'), 3456);
      expect(LyricParser.parseLrcTimestamp(0, 3, '4567'), 3456);
    });

    test('KRC language tracks stay aligned across empty original lines', () {
      final lang = base64.encode(
        utf8.encode(
          jsonEncode({
            'content': [
              {
                'type': 0,
                'lyricContent': [
                  ['yi'],
                  ['er'],
                ],
              },
              {
                'type': 1,
                'lyricContent': [
                  ['one'],
                  ['two'],
                ],
              },
            ],
          }),
        ),
      );
      final doc = parse(
        '[language:$lang]\n'
        '[1000,500]<0,500,0>一\n'
        '[2000,500]<0,500,0>\n'
        '[3000,500]<0,500,0>二',
      );
      expect(doc.lines[0].romanizationText, 'yi');
      expect(doc.lines[1].romanizationText, isNull);
      expect(doc.lines[2].romanizationText, 'er');
      expect(doc.lines[0].translationText, 'one');
      expect(doc.lines[1].translationText, isNull);
      expect(doc.lines[2].translationText, 'two');
    });

    test(
      'mergeTracks uses global closest-first and referenceOriginal bridge',
      () {
        const orig = LyricDocument(
          lines: [
            LyricLine(startMs: 1000, originalText: 'A'),
            LyricLine(startMs: 1080, originalText: 'B'),
          ],
        );
        const trans = LyricDocument(
          lines: [
            LyricLine(startMs: 1050, originalText: 't1'),
            LyricLine(startMs: 1075, originalText: 't2'),
          ],
        );
        final closest = LyricParser.mergeTracks(
          original: orig,
          translation: trans,
        );
        expect(closest.lines[0].translationText, 't1');
        expect(closest.lines[1].translationText, 't2');

        const yrc = LyricDocument(
          lines: [LyricLine(startMs: 1600, originalText: '都是勇')],
        );
        const lrcRef = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: '都是勇 (合)')],
        );
        const drifted = LyricDocument(
          lines: [LyricLine(startMs: 1010, originalText: 'All brave')],
        );
        final bridged = LyricParser.mergeTracks(
          original: yrc,
          translation: drifted,
          referenceOriginal: lrcRef,
        );
        expect(bridged.lines.single.translationText, 'All brave');

        const chorusYrc = LyricDocument(
          lines: [
            LyricLine(startMs: 10500, originalText: 'Chorus'),
            LyricLine(startMs: 90500, originalText: 'Chorus'),
          ],
        );
        const chorusRef = LyricDocument(
          lines: [
            LyricLine(startMs: 10000, originalText: 'Chorus'),
            LyricLine(startMs: 90000, originalText: 'Chorus'),
          ],
        );
        const chorusTrans = LyricDocument(
          lines: [
            LyricLine(startMs: 10000, originalText: 'C1'),
            LyricLine(startMs: 90000, originalText: 'C2'),
          ],
        );
        final repeated = LyricParser.mergeTracks(
          original: chorusYrc,
          translation: chorusTrans,
          referenceOriginal: chorusRef,
        );
        expect(repeated.lines[0].translationText, 'C1');
        expect(repeated.lines[1].translationText, 'C2');

        final missingFirst = LyricParser.mergeTracks(
          original: const LyricDocument(
            lines: [LyricLine(startMs: 90500, originalText: 'Chorus')],
          ),
          translation: chorusTrans,
          referenceOriginal: chorusRef,
        );
        expect(missingFirst.lines.single.translationText, 'C2');
      },
    );

    test(
      'same-timestamp empty LRC line does not absorb lyric as translation',
      () {
        final doc = parse('[00:10.00]\n[00:10.00]你好\n[00:10.00]Hello');
        expect(doc.lines, hasLength(1));
        expect(doc.lines.single.originalText, '你好');
        expect(doc.lines.single.translationText, 'Hello');
      },
    );

    test('QRC blank word-timestamp line emits no phantom syllable', () {
      final doc = parse('[12000,500](12000,500)', hint: LyricFormat.qrc);
      expect(doc.lines.single.hasVerbatimTiming, isFalse);
      expect(doc.lines.single.originalText, isEmpty);
    });

    test(
      'TTML parses iTunesMetadata sidecar, amll:meta, and tts:ruby without gluing furigana',
      () {
        const ttml = '''
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata" xmlns:itunes="http://music.apple.com/lyric-ttml-internal" xmlns:amll="http://www.example.com/ns/amll" xmlns:tts="http://www.w3.org/ns/ttml#styling">
  <head><metadata>
    <amll:meta key="musicName" value="Ashita"/>
    <amll:meta key="artists" value="Aimer"/>
    <amll:meta key="album" value="Dawn"/>
    <amll:meta key="ttmlAuthorGithubLogin" value="alice"/>
    <iTunesMetadata xmlns="http://music.apple.com/lyric-ttml-internal">
      <translations><translation xml:lang="zh-Hans">
        <text for="L1">明天<span ttm:role="x-bg">回声</span></text>
      </translation></translations>
      <transliterations><transliteration xml:lang="ja-Latn">
        <text for="L1"><span begin="1s" end="2s">ashita</span><span ttm:role="x-bg">echo</span></text>
      </transliteration></transliterations>
    </iTunesMetadata>
  </metadata></head>
  <body><div>
    <p itunes:key="L1">
      <span tts:ruby="container"><span tts:ruby="base">明日</span><span tts:ruby="textContainer"><span tts:ruby="text" begin="1s" end="1.5s">あ</span><span tts:ruby="text" begin="1.5s" end="2s">した</span></span></span>
      <span ttm:role="x-bg"><span begin="2s" end="2.5s">Echo</span></span>
    </p>
  </div></body>
</tt>''';
        final doc = parse(ttml);
        expect(doc.metadata.title, 'Ashita');
        expect(doc.metadata.artist, 'Aimer');
        expect(doc.metadata.album, 'Dawn');
        expect(doc.metadata.by, 'alice');
        expect(doc.lines, hasLength(2));
        expect(doc.lines[0].startMs, 1000);
        expect(doc.lines[0].endMs, 2000);
        expect(doc.lines[0].originalText, '明日');
        expect(doc.lines[0].translationText, '明天');
        expect(doc.lines[0].romanizationText, 'ashita');
        expect(doc.lines[1].isBackgroundVocal, isTrue);
        expect(doc.lines[1].translationText, '回声');
        expect(doc.lines[1].romanizationText, 'echo');
      },
    );
  });
}
