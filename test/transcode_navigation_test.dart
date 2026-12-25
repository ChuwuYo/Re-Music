import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/main.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/widgets/transcode/transcode_control_panel.dart';

import 'support/process_fakes.dart';

void main() {
  testWidgets('navigates to transcode page and shows binary error', (
    WidgetTester tester,
  ) async {
    final audioProvider = AudioProvider();
    final localeController = LocaleController()..setLocale(const Locale('en'));
    final themeController = ThemeController();
    final navigationController = NavigationController()
      ..navigateTo(AppPage.transcode);
    final transcodeProvider = TranscodeProvider(
      binaryService: const FakeBinaryService.missing(),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: audioProvider),
          ChangeNotifierProvider.value(value: transcodeProvider),
          ChangeNotifierProvider.value(value: LyricsProvider()),
          ChangeNotifierProvider.value(value: localeController),
          ChangeNotifierProvider.value(value: themeController),
          ChangeNotifierProvider.value(value: navigationController),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TranscodeControlPanel), findsOneWidget);
    expect(find.text('FFmpeg binaries are missing'), findsOneWidget);
  });

  testWidgets('refresh rechecks FFmpeg binaries and clears the error', (
    WidgetTester tester,
  ) async {
    var available = false;
    final binaryService = FakeBinaryService(
      resolveCallback: (_, _) => available
          ? const FfmpegBinaryResolution.found(
              FfmpegBinaryPaths(
                ffmpegPath: 'ffmpeg.exe',
                ffprobePath: 'ffprobe.exe',
              ),
            )
          : const FfmpegBinaryResolution.error(FfmpegBinaryErrorKind.missing),
    );
    final transcodeProvider = TranscodeProvider(binaryService: binaryService);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: AudioProvider()),
          ChangeNotifierProvider.value(value: transcodeProvider),
          ChangeNotifierProvider.value(value: LyricsProvider()),
          ChangeNotifierProvider.value(
            value: LocaleController()..setLocale(const Locale('en')),
          ),
          ChangeNotifierProvider.value(value: ThemeController()),
          ChangeNotifierProvider.value(
            value: NavigationController()..navigateTo(AppPage.transcode),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FFmpeg binaries are missing'), findsOneWidget);
    expect(find.text('Refresh check'), findsOneWidget);

    available = true;
    await tester.tap(find.text('Refresh check'));
    await tester.pumpAndSettle();

    expect(find.text('FFmpeg binaries are missing'), findsNothing);
    expect(find.text('FFmpeg binaries detected'), findsOneWidget);
  });

  testWidgets(
    'TranscodeControlPanel skips rebuilds on unrelated TranscodeProvider notifications',
    (WidgetTester tester) async {
      final transcodeProvider = _NotifyingTranscodeProvider();
      addTearDown(transcodeProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TranscodeProvider>.value(
              value: transcodeProvider,
            ),
            ChangeNotifierProvider(create: (_) => NavigationController()),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: TranscodeControlPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      var panelBuilds = 0;
      final previousRebuildHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
        if (element.widget is TranscodeControlPanel) {
          panelBuilds++;
        }
        previousRebuildHook?.call(element, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = previousRebuildHook);

      transcodeProvider.triggerUnrelatedNotification();
      await tester.pump();
      expect(panelBuilds, 0);

      transcodeProvider.setOutputFormat(TranscodeOutputFormat.mp3);
      await tester.pump();
      expect(panelBuilds, 1);
    },
  );
}

class _NotifyingTranscodeProvider extends TranscodeProvider {
  _NotifyingTranscodeProvider()
    : super(binaryService: const FakeBinaryService.found());

  void triggerUnrelatedNotification() => notifyListeners();
}
