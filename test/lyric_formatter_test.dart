import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_formatter.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';

void main() {
  group('LyricFormatter timestamps', () {
    test('rounds centiseconds with carry-over', () {
      expect(LyricFormatter.formatTimestamp(59995), '01:00.00');
      expect(LyricFormatter.formatTimestamp(59994), '00:59.99');
      expect(LyricFormatter.formatTimestamp(-1), '00:00.00');
      expect(LyricFormatter.formatTimestamp(61234), '01:01.23');
    });

    test('supports millisecond precision', () {
      expect(LyricFormatter.formatTimestamp(59995, precision: 3), '00:59.995');
      expect(LyricFormatter.formatTimestamp(1234, precision: 3), '00:01.234');
    });

    test('formats TTML timestamps', () {
      expect(LyricFormatter.formatTtmlTimestamp(-1), '00:00.000');
      expect(LyricFormatter.formatTtmlTimestamp(61234), '01:01.234');
      expect(LyricFormatter.formatTtmlTimestamp(3661001), '01:01:01.001');
    });
  });

  group('LyricFormatter LRC', () {
    test(
      'formats verbatim lines with gaps, contiguous syllables and closing end',
      () {
        final document = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2600,
              originalText: 'abcd',
              syllables: const [
                LyricSyllable(startMs: 1000, endMs: 1400, text: 'a'),
                LyricSyllable(startMs: 1400, endMs: 1600, text: 'b'),
                LyricSyllable(startMs: 2000, endMs: 2400, text: 'c'),
                LyricSyllable(startMs: 2400, text: 'd'),
              ],
            ),
          ],
        );
        expect(
          LyricFormatter.format(document),
          '[00:01.00]a[00:01.40]b[00:01.60][00:02.00]c[00:02.40]d[00:02.60]',
        );
      },
    );

    test('clamps non-monotonic verbatim timestamps', () {
      final document = LyricDocument(
        lines: [
          LyricLine(
            startMs: 2000,
            originalText: 'abc',
            syllables: const [
              LyricSyllable(startMs: 1500, endMs: 1600, text: 'a'),
              LyricSyllable(startMs: 1400, endMs: 1800, text: 'b'),
              LyricSyllable(startMs: 1900, endMs: 1700, text: 'c'),
            ],
          ),
        ],
      );
      final formatted = LyricFormatter.format(document);
      expect(
        formatted,
        contains('[00:02.00]a[00:02.00]b[00:02.00]c[00:02.00]'),
      );
      final roundTrip = LyricParser.parse(formatted).lines.single;
      final starts = roundTrip.syllables.map((syllable) => syllable.startMs);
      expect(starts, orderedEquals([2000, 2000, 2000]));
    });

    test('auto-falls back to line LRC without syllables', () {
      final document = LyricDocument(
        lines: const [LyricLine(startMs: 1234, originalText: 'hello')],
      );
      expect(LyricFormatter.format(document), '[00:01.23]hello');
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.enhancedLrc,
          ),
        ),
        '[00:01.23]hello',
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.lineLrc,
          ),
        ),
        '[00:01.23]hello',
      );
    });

    test('formats enhanced LRC with monotonic timestamps', () {
      final document = LyricDocument(
        lines: [
          LyricLine(
            startMs: 12000,
            endMs: 13000,
            originalText: 'Hello',
            syllables: const [
              LyricSyllable(startMs: 11500, endMs: 12400, text: 'Hel'),
              LyricSyllable(startMs: 12300, endMs: 12900, text: 'lo'),
            ],
          ),
        ],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.enhancedLrc,
          ),
        ),
        '[00:12.00]<00:12.00>Hel<00:12.30>lo<00:13.00>',
      );
    });

    test('formats line LRC and ignores word timestamps', () {
      final document = LyricDocument(
        lines: [
          LyricLine(
            startMs: 1000,
            originalText: 'Hello',
            syllables: const [
              LyricSyllable(startMs: 1000, endMs: 1400, text: 'Hel'),
              LyricSyllable(startMs: 1400, endMs: 1500, text: 'lo'),
            ],
          ),
        ],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.lineLrc,
          ),
        ),
        '[00:01.00]Hello',
      );
    });

    test('emits metadata headers, source, tool/version, and offset', () {
      final document = LyricDocument(
        metadata: const LyricMetadata(
          title: 'Title',
          artist: 'Artist',
          album: 'Album',
          by: 'Me',
          source: 'netease',
          offsetMs: -150,
        ),
        lines: const [LyricLine(startMs: 1000, originalText: 'hello')],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(includeMetadataHeaders: true),
        ),
        '[ti:Title]\n[ar:Artist]\n[al:Album]\n'
        '[by:Me (NetEase Cloud Music)]\n'
        '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
        '[offset:-150]\n[00:01.00]hello',
      );
      expect(LyricFormatter.format(document), '[offset:-150]\n[00:01.00]hello');

      // Source alone populates [by:] when author is absent.
      final sourceOnly = LyricDocument(
        metadata: const LyricMetadata(title: 'Idol', source: 'amll'),
        lines: const [LyricLine(startMs: 1000, originalText: 'hello')],
      );
      expect(
        LyricFormatter.format(
          sourceOnly,
          options: const LyricFormatOptions(includeMetadataHeaders: true),
        ),
        '[ti:Idol]\n[by:AMLL-TTML-DB]\n'
        '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
        '[00:01.00]hello',
      );

      // TTML emits <head><metadata> when includeMetadataHeaders is enabled.
      final ttml = LyricFormatter.format(
        document,
        options: const LyricFormatOptions(
          outputFormat: LyricOutputFormat.ttml,
          includeMetadataHeaders: true,
        ),
      );
      expect(ttml, contains('<ttm:title>Title</ttm:title>'));
      expect(ttml, contains('<ttm:agent type="person" xml:id="v1"/>'));
      expect(ttml, contains('itunes:timing="Line"'));
      expect(ttml, contains('itunes:key="L1" ttm:agent="v1"'));
      expect(
        ttml,
        contains(
          'Generated by ${AppConstants.appName} ${AppConstants.appVersion}',
        ),
      );

      for (final entry in const {
        'migu': 'Migu Music',
        'qianqian': 'Qianqian Music',
        'joox': 'JOOX',
      }.entries) {
        final sourced = LyricDocument(
          metadata: LyricMetadata(title: 'Song', source: entry.key),
          lines: const [LyricLine(startMs: 1000, originalText: 'line')],
        );
        final formattedLrc = LyricFormatter.format(
          sourced,
          options: const LyricFormatOptions(includeMetadataHeaders: true),
        );
        expect(formattedLrc, contains('[by:${entry.value}]'));

        final formattedTtml = LyricFormatter.format(
          sourced,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.ttml,
            includeMetadataHeaders: true,
          ),
        );
        expect(formattedTtml, contains('Source: ${entry.value}'));
      }
    });

    test('sameTimestamp emits only non-empty auxiliary tracks', () {
      final document = LyricDocument(
        lines: const [
          LyricLine(
            startMs: 1000,
            originalText: '你好',
            translationText: 'hello',
            romanizationText: '//',
          ),
          LyricLine(startMs: 2000, originalText: '再见'),
        ],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            trackOrder: [
              LyricTrackType.original,
              LyricTrackType.translation,
              LyricTrackType.romanization,
            ],
          ),
        ),
        '[00:01.00]你好\n[00:01.00]hello\n[00:02.00]再见',
      );
    });

    test('slashInline joins tracks on one line', () {
      final document = LyricDocument(
        lines: const [
          LyricLine(
            startMs: 1000,
            originalText: '你好',
            translationText: 'hello',
            romanizationText: 'ni hao',
          ),
        ],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            translationLayout: LyricTranslationLayout.slashInline,
            trackOrder: [
              LyricTrackType.original,
              LyricTrackType.translation,
              LyricTrackType.romanization,
            ],
          ),
        ),
        '[00:01.00]你好 / hello / ni hao',
      );
    });

    test(
      'slashInline appends translation after verbatim closing timestamp',
      () {
        final document = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 1500,
              originalText: 'Hello',
              translationText: '你好',
              syllables: const [
                LyricSyllable(startMs: 1000, endMs: 1300, text: 'Hel'),
                LyricSyllable(startMs: 1300, endMs: 1500, text: 'lo'),
              ],
            ),
          ],
        );
        expect(
          LyricFormatter.format(
            document,
            options: const LyricFormatOptions(
              translationLayout: LyricTranslationLayout.slashInline,
            ),
          ),
          '[00:01.00]Hel[00:01.30]lo[00:01.50] / 你好',
        );
      },
    );

    test('none suppresses auxiliary tracks and custom order is respected', () {
      final document = LyricDocument(
        lines: const [
          LyricLine(
            startMs: 1000,
            originalText: '你好',
            translationText: 'hello',
            romanizationText: 'ni hao',
          ),
        ],
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            translationLayout: LyricTranslationLayout.none,
          ),
        ),
        '[00:01.00]你好',
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            translationLayout: LyricTranslationLayout.slashInline,
            trackOrder: [
              LyricTrackType.translation,
              LyricTrackType.original,
              LyricTrackType.translation,
            ],
          ),
        ),
        '[00:01.00]hello / 你好',
      );
    });

    test('plain lyrics are emitted without fake timestamps including TTML', () {
      final document = LyricDocument(
        lines: const [
          LyricLine(startMs: -1, originalText: 'first'),
          LyricLine(startMs: -1, originalText: 'second'),
        ],
      );
      expect(LyricFormatter.format(document), 'first\nsecond');
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.lineLrc,
          ),
        ),
        'first\nsecond',
      );
      expect(
        LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.ttml,
          ),
        ),
        'first\nsecond',
      );
    });

    test(
      'sameTimestamp keeps original track first for lossless round-trip',
      () {
        const document = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 2000,
              originalText: '你好',
              translationText: 'hello',
              romanizationText: 'ni hao',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 1500, text: '你'),
                LyricSyllable(startMs: 1500, endMs: 2000, text: '好'),
              ],
            ),
          ],
        );
        final formatted = LyricFormatter.format(
          document,
          options: const LyricFormatOptions(
            translationLayout: LyricTranslationLayout.sameTimestamp,
            trackOrder: [
              LyricTrackType.romanization,
              LyricTrackType.translation,
              LyricTrackType.original,
            ],
          ),
        );
        expect(
          formatted,
          '[00:01.00]你[00:01.50]好[00:02.00]\n[00:01.00]ni hao\n[00:01.00]hello',
        );
        final reparsed = LyricParser.parse(formatted);
        expect(reparsed.lines, hasLength(1));
        expect(reparsed.lines.single.originalText, '你好');
      },
    );

    test('empty document formats to empty string', () {
      expect(LyricFormatter.format(LyricDocument.empty), '');
    });
  });

  group('LyricFormatter TTML', () {
    test('escapes XML entities and emits syllable spans and roles', () {
      final document = LyricDocument(
        lines: [
          LyricLine(
            startMs: 1000,
            endMs: 2000,
            originalText: 'A&<>"\'',
            translationText: 'T&',
            romanizationText: 'R<',
            isBackgroundVocal: true,
            syllables: const [
              LyricSyllable(startMs: 1000, endMs: 1500, text: 'A&'),
              LyricSyllable(startMs: 1500, endMs: 2000, text: '<>"\''),
            ],
          ),
        ],
      );
      final formatted = LyricFormatter.format(
        document,
        options: const LyricFormatOptions(
          outputFormat: LyricOutputFormat.ttml,
          trackOrder: [
            LyricTrackType.original,
            LyricTrackType.translation,
            LyricTrackType.romanization,
          ],
        ),
      );
      expect(formatted, startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
      expect(formatted, contains('<tt xmlns="http://www.w3.org/ns/ttml"'));
      expect(
        formatted,
        contains('xmlns:itunes="http://music.apple.com/lyric-ttml-internal"'),
      );
      expect(formatted, contains('itunes:timing="Word"'));
      expect(formatted, contains('itunes:key="L1"'));
      expect(formatted, isNot(contains('ttm:agent=')));
      expect(formatted, contains('ttm:role="x-bg"'));
      expect(
        formatted,
        contains('<span begin="00:01.000" end="00:01.500">A&amp;</span>'),
      );
      expect(formatted, contains('&lt;&gt;&quot;&apos;'));
      expect(
        formatted,
        contains('<span ttm:role="x-translation">T&amp;</span>'),
      );
      expect(formatted, contains('<span ttm:role="x-roman">R&lt;</span>'));
      final parsed = LyricParser.parse(formatted);
      expect(parsed.lines.single.originalText, 'A&<>"\'');
      expect(parsed.lines.single.translationText, 'T&');
      expect(parsed.lines.single.romanizationText, 'R<');
      expect(parsed.lines.single.isBackgroundVocal, isTrue);
    });

    test('computes fallback end times from next line or fallback duration', () {
      final document = LyricDocument(
        lines: const [
          LyricLine(startMs: 1000, originalText: 'one'),
          LyricLine(startMs: 5000, originalText: 'two'),
          LyricLine(startMs: 9000, originalText: 'three'),
        ],
      );
      final formatted = LyricFormatter.format(
        document,
        options: const LyricFormatOptions(outputFormat: LyricOutputFormat.ttml),
      );
      expect(formatted, contains('begin="00:01.000" end="00:05.000"'));
      expect(formatted, contains('begin="00:05.000" end="00:09.000"'));
      expect(formatted, contains('begin="00:09.000" end="00:12.000"'));
    });

    test('uses last syllable end before next line fallback', () {
      final document = LyricDocument(
        lines: [
          LyricLine(
            startMs: 1000,
            originalText: 'one',
            syllables: const [
              LyricSyllable(startMs: 1000, endMs: 1600, text: 'o'),
              LyricSyllable(startMs: 1600, endMs: 2200, text: 'ne'),
            ],
          ),
          const LyricLine(startMs: 5000, originalText: 'two'),
        ],
      );
      final formatted = LyricFormatter.format(
        document,
        options: const LyricFormatOptions(outputFormat: LyricOutputFormat.ttml),
      );
      expect(formatted, contains('begin="00:01.000" end="00:02.200"'));
    });
  });

  group('Lyric round-trips', () {
    test('verbatim LRC parse-format-parse preserves timing and text', () {
      final raw =
          '[00:26.76]你[00:26.94]的[00:27.06]声[00:27.54]'
          '[00:27.57]音 [00:28.53][00:28.74]体[00:30.48]';
      final first = LyricParser.parse(raw);
      final formatted = LyricFormatter.format(first);
      final second = LyricParser.parse(formatted);
      expect(second.lines.single.startMs, first.lines.single.startMs);
      expect(second.lines.single.originalText, first.lines.single.originalText);
      expect(
        second.lines.single.syllables.map((syllable) => syllable.startMs),
        first.lines.single.syllables.map((syllable) => syllable.startMs),
      );
      expect(second.lines.single.syllables.last.endMs, 30480);
    });

    test('line LRC parse-format-parse preserves lines and metadata offset', () {
      final first = LyricParser.parse(
        '[offset:120]\n[00:01.00]one\n[00:02.00]two',
      );
      final second = LyricParser.parse(
        LyricFormatter.format(
          first,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.lineLrc,
          ),
        ),
      );
      expect(second.metadata.offsetMs, 120);
      expect(second.lines.map((line) => line.originalText), ['one', 'two']);
      expect(second.lines.map((line) => line.startMs), [1000, 2000]);
    });

    test('TTML parse-format-parse preserves content and timing', () {
      final raw = '''<tt xmlns="http://www.w3.org/ns/ttml"
 xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>
<p begin="00:01.000" end="00:02.000">
<span begin="00:01.000" end="00:01.500">A&amp;</span>
<span begin="00:01.500" end="00:02.000">B</span>
<span ttm:role="x-translation">hello</span>
</p></div></body></tt>''';
      final first = LyricParser.parse(raw);
      final formatted = LyricFormatter.format(
        first,
        options: const LyricFormatOptions(outputFormat: LyricOutputFormat.ttml),
      );
      final second = LyricParser.parse(formatted);
      expect(second.lines.single.originalText, first.lines.single.originalText);
      expect(second.lines.single.startMs, 1000);
      expect(second.lines.single.endMs, 2000);
      expect(second.lines.single.translationText, 'hello');
      expect(second.lines.single.syllables, hasLength(2));
      expect(second.lines.single.syllables.first.endMs, 1500);
      expect(second.lines.single.syllables.last.endMs, 2000);
    });

    test(
      'verbatimLrc sameTimestamp aligns auxiliary tracks with first syllable startMs',
      () {
        const doc = LyricDocument(
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 3000,
              originalText: 'Hello',
              syllables: [
                LyricSyllable(startMs: 1200, endMs: 1500, text: 'Hel'),
                LyricSyllable(startMs: 1500, endMs: 2200, text: 'lo'),
              ],
              translationText: '你好',
            ),
          ],
        );
        final formatted = LyricFormatter.format(doc);
        expect(formatted, '[00:01.20]Hel[00:01.50]lo[00:03.00]\n[00:01.20]你好');
        final reparsed = LyricParser.parse(formatted);
        expect(reparsed.lines, hasLength(1));
        expect(reparsed.lines.single.originalText, 'Hello');
        expect(reparsed.lines.single.translationText, '你好');
      },
    );

    test(
      'verbatimLrc avoids duplicate centisecond gap timestamps and sanitizes headers',
      () {
        const doc = LyricDocument(
          metadata: LyricMetadata(
            title: 'Song\nName]',
            artist: 'Artist\r\nTwo',
          ),
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 1800,
              originalText: 'Hello',
              syllables: [
                LyricSyllable(startMs: 1000, endMs: 1402, text: 'Hel'),
                LyricSyllable(startMs: 1404, endMs: 1800, text: 'lo'),
              ],
            ),
            LyricLine(startMs: 2000, originalText: '', translationText: '//'),
          ],
        );
        final formatted = LyricFormatter.format(
          doc,
          options: const LyricFormatOptions(includeMetadataHeaders: true),
        );
        expect(formatted, contains('[ti:Song Name]'));
        expect(formatted, contains('[ar:Artist Two]'));
        expect(formatted, isNot(contains('[00:01.40][00:01.40]')));
        expect(formatted, isNot(contains('[00:02.00]')));
      },
    );

    test(
      'TTML expands paragraph end to cover normalized syllables and round-trips title',
      () {
        const doc = LyricDocument(
          metadata: LyricMetadata(title: 'Moonlight'),
          lines: [
            LyricLine(
              startMs: 1000,
              endMs: 1500,
              originalText: 'Hi',
              syllables: [
                LyricSyllable(startMs: 1200, endMs: 1600, text: 'H'),
                LyricSyllable(startMs: 1400, endMs: 1500, text: 'i'),
              ],
            ),
          ],
        );
        final ttml = LyricFormatter.format(
          doc,
          options: const LyricFormatOptions(
            outputFormat: LyricOutputFormat.ttml,
            includeMetadataHeaders: true,
          ),
        );
        expect(ttml, contains('<ttm:title>Moonlight</ttm:title>'));
        final reparsed = LyricParser.parse(ttml);
        expect(reparsed.metadata.title, 'Moonlight');
        expect(reparsed.lines.single.endMs, greaterThanOrEqualTo(1600));
        expect(
          reparsed.lines.single.syllables.last.endMs,
          lessThanOrEqualTo(reparsed.lines.single.endMs!),
        );
      },
    );
  });
}
