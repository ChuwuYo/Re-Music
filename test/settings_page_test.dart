import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/screens/settings_page.dart';
import 'package:bragimint/widgets/common/category_tab_bar.dart';
import 'package:bragimint/widgets/common/selectable_card.dart';
import 'package:bragimint/widgets/common/setting_item_header.dart';

import 'support/process_fakes.dart';

Widget _buildTestApp({
  required AudioProvider audioProvider,
  required LocaleController localeController,
  required ThemeController themeController,
  required TranscodeProvider transcodeProvider,
  required LyricsProvider lyricsProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: audioProvider),
      ChangeNotifierProvider.value(value: localeController),
      ChangeNotifierProvider.value(value: themeController),
      ChangeNotifierProvider.value(value: transcodeProvider),
      ChangeNotifierProvider.value(value: lyricsProvider),
      ChangeNotifierProvider(create: (_) => NavigationController()),
    ],
    child: const MaterialApp(
      locale: Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SettingsPage(),
    ),
  );
}

void main() {
  testWidgets('SettingsPage switches categories and edits custom artist settings', (
    tester,
  ) async {
    final audioProvider = AudioProvider();
    final localeController = LocaleController();
    final themeController = ThemeController();
    final transcodeProvider = TranscodeProvider(
      binaryService: const FakeBinaryService.found(),
    );
    final lyricsProvider = LyricsProvider();

    await tester.pumpWidget(
      _buildTestApp(
        audioProvider: audioProvider,
        localeController: localeController,
        themeController: themeController,
        transcodeProvider: transcodeProvider,
        lyricsProvider: lyricsProvider,
      ),
    );
    await tester.pumpAndSettle();

    // Starts on General category with language selector & unified file import mode.
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('文件导入方式'), findsOneWidget);
    expect(find.text('主题模式'), findsNothing);

    // Language selector updates LocaleController and uses active styling.
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(localeController.locale, const Locale('en'));

    // File add mode cards pass isActive: isSelected.
    final appendCard = tester.widget<SelectableCard>(
      find
          .ancestor(
            of: find.text('追加到列表').first,
            matching: find.byType(SelectableCard),
          )
          .first,
    );
    expect(appendCard.isSelected, isTrue);
    expect(appendCard.isActive, isTrue);

    // Switch to Appearance category and verify ThemeMode isActive + live hue slider sync while focused.
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(find.text('主题模式'), findsOneWidget);
    final systemCard = tester.widget<SelectableCard>(
      find
          .ancestor(of: find.text('自动'), matching: find.byType(SelectableCard))
          .first,
    );
    expect(systemCard.isSelected, isTrue);
    expect(systemCard.isActive, isTrue);

    // Focus hue TextField then drag slider — numeric input must update live.
    final hueField = find.byType(TextField);
    await tester.tap(hueField);
    await tester.pump();
    final slider = find.byType(Slider);
    final sliderCenter = tester.getCenter(slider);
    final gesture = await tester.startGesture(sliderCenter);
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    final liveText = tester.widget<TextField>(hueField).controller?.text;
    final sliderHue = tester.widget<Slider>(slider).value.round().toString();
    expect(liveText, isNot('80'));
    expect(liveText, sliderHue);
    await gesture.up();
    await tester.pumpAndSettle();

    // Switch to Tags & Rename settings category.
    await tester.tap(find.text('标签与重命名'));
    await tester.pumpAndSettle();
    expect(find.text('艺术家识别分隔符'), findsOneWidget);
    expect(find.text('文件名艺术家上限'), findsOneWidget);
    expect(find.text('主题模式'), findsNothing);

    // Add a custom delimiter.
    await tester.enterText(find.byType(TextField), 'feat.');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    expect(audioProvider.artistSplitDelimiters, contains('feat.'));
    expect(find.text('feat.'), findsOneWidget);
    expect(find.text('恢复默认'), findsOneWidget);

    // Reset back to defaults.
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(audioProvider.artistSplitDelimiters, isNot(contains('feat.')));

    // Unsaved delimiter draft survives switching categories and returning.
    await tester.enterText(find.byType(TextField), ' & ');
    await tester.ensureVisible(find.text('外观'));
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(find.text('主题模式'), findsOneWidget);

    await tester.tap(find.text('标签与重命名'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      ' & ',
    );

    // Verify localized max artists preview and switch overflow suffix.
    expect(find.text('示例：艺术家A_艺术家B…'), findsOneWidget);
    await tester.ensureVisible(find.text('等'));
    await tester.tap(find.text('等'));
    await tester.pumpAndSettle();
    expect(audioProvider.artistOverflowSuffix, '等');
    expect(find.text('示例：艺术家A_艺术家B等'), findsOneWidget);

    // Switch to unlimited hides overflow suffix choices and updates preview.
    await tester.ensureVisible(find.text('不限制'));
    await tester.tap(find.text('不限制'));
    await tester.pumpAndSettle();
    expect(audioProvider.maxArtistsInFileName, 0);
    expect(find.text('超出时的替代符号'), findsNothing);
    expect(find.text('示例：艺术家A_艺术家B_艺术家C'), findsOneWidget);

    // Edit cover quick-compression defaults under Tags & rename.
    await tester.ensureVisible(find.text('90%'));
    await tester.tap(find.text('90%'));
    await tester.pumpAndSettle();
    expect(audioProvider.coverCompressionQuality, 90);

    await tester.ensureVisible(find.text('原尺寸'));
    await tester.tap(find.text('原尺寸'));
    await tester.pumpAndSettle();
    expect(audioProvider.coverCompressionMaxDimension, 0);

    // Switch to Transcode settings category.
    await tester.ensureVisible(find.text('转码设置'));
    await tester.tap(find.text('转码设置'));
    await tester.pumpAndSettle();
    expect(find.text('启用三角概率密度抖动'), findsOneWidget);
    expect(find.text('FFmpeg 与 FFprobe 路径'), findsOneWidget);
    expect(find.byType(SettingItemHeader), findsNWidgets(3));

    // Switch to Lyrics settings category.
    await tester.ensureVisible(find.text('歌词设置'));
    await tester.tap(find.text('歌词设置'));
    await tester.pumpAndSettle();
    expect(find.text('保存方式'), findsOneWidget);
    expect(find.text('外挂歌词保存路径'), findsOneWidget);
    expect(find.text('导出格式'), findsOneWidget);
    expect(find.text('翻译排版'), findsOneWidget);
    expect(find.text('在线歌词源'), findsOneWidget);
    expect(find.text('免责声明与开源致谢'), findsOneWidget);

    // Original lyric track card is locked (onTap == null, isActive == false).
    final originalTrackCard = tester.widget<SelectableCard>(
      find
          .ancestor(of: find.text('原文'), matching: find.byType(SelectableCard))
          .first,
    );
    expect(originalTrackCard.onTap, isNull);
    expect(originalTrackCard.isActive, isFalse);

    // Enabled optional track (Translation) has isActive == true.
    final translationTrackCard = tester.widget<SelectableCard>(
      find
          .ancestor(of: find.text('译文'), matching: find.byType(SelectableCard))
          .first,
    );
    expect(translationTrackCard.onTap, isNotNull);
    expect(translationTrackCard.isActive, isTrue);

    // CategoryTabBar remains pinned at top when scrolling down lyrics settings.
    final tabTopBefore = tester.getTopLeft(
      find.byType(CategoryTabBar<SettingsCategory>),
    );
    await tester.ensureVisible(find.text('免责声明与开源致谢'));
    final tabTopAfter = tester.getTopLeft(
      find.byType(CategoryTabBar<SettingsCategory>),
    );
    expect(tabTopAfter, tabTopBefore);

    // Disabling a source shows the disabled section label and priority rank badges.
    expect(find.text('1'), findsAtLeastNWidgets(1));
    final switches = find.byType(Switch);
    await tester.ensureVisible(switches.last);
    await tester.tap(switches.last);
    await tester.pumpAndSettle();
    expect(find.text('已停用音源'), findsOneWidget);
    expect(find.text('1'), findsAtLeastNWidgets(1));

    await tester.ensureVisible(find.text('免责声明与开源致谢'));
    final disclaimerRow = find.ancestor(
      of: find.text('免责声明与开源致谢'),
      matching: find.byType(SettingItemHeader),
    );
    await tester.tap(
      find.descendant(
        of: disclaimerRow,
        matching: find.byIcon(Icons.info_outline),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('AMLL-TTML-DB'), findsAtLeastNWidgets(1));
    expect(find.textContaining('LRCLIB'), findsAtLeastNWidgets(1));
    expect(find.textContaining('LDDC'), findsOneWidget);

    await tester.ensureVisible(find.text('外挂文件'));
    await tester.tap(find.text('外挂文件'));
    await tester.pumpAndSettle();
    expect(lyricsProvider.saveTarget, LyricSaveTarget.sidecar);
    expect(find.text('外挂歌词保存路径'), findsOneWidget);
    expect(find.text('与音频同文件夹'), findsOneWidget);
    expect(find.text('自定义文件夹'), findsOneWidget);

    await tester.ensureVisible(find.text('同行 / 分隔'));
    await tester.tap(find.text('同行 / 分隔'));
    await tester.pumpAndSettle();
    expect(
      lyricsProvider.translationLayout,
      LyricTranslationLayout.slashInline,
    );
  });

  testWidgets(
    'CategoryTabBar shows scroll arrows and supports wheel scroll on overflow',
    (tester) async {
      var selected = 0;
      final items = List.generate(
        6,
        (index) => CategoryTabItem<int>(
          value: index,
          icon: Icons.tune,
          label: 'Category $index',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return CategoryTabBar<int>(
                      items: items,
                      selectedValue: selected,
                      onChanged: (value) => setState(() => selected = value),
                      scrollLeftTooltip: 'Left',
                      scrollRightTooltip: 'Right',
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Overflows to the right initially: right arrow shown, left arrow hidden.
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsNothing);

      // Click right chevron to scroll horizontally.
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);

      // Mouse wheel scroll works without error and shifts scroll offset.
      final center = tester.getCenter(find.byType(CategoryTabBar<int>));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    },
  );
}
