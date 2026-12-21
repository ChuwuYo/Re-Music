import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/main.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/widgets/transcode/transcode_control_panel.dart';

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
      binaryService: const _MissingBinaryService(),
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
    final binaryService = _ToggleBinaryService();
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

    binaryService.available = true;
    await tester.tap(find.text('Refresh check'));
    await tester.pumpAndSettle();

    expect(find.text('FFmpeg binaries are missing'), findsNothing);
    expect(find.text('FFmpeg binaries detected'), findsOneWidget);
  });
}

class _MissingBinaryService extends FfmpegBinaryService {
  const _MissingBinaryService();

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) => const FfmpegBinaryResolution.error(FfmpegBinaryErrorKind.missing);
}

class _ToggleBinaryService extends FfmpegBinaryService {
  bool available = false;

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) => available
      ? const FfmpegBinaryResolution.found(
          FfmpegBinaryPaths(
            ffmpegPath: 'ffmpeg.exe',
            ffprobePath: 'ffprobe.exe',
          ),
        )
      : const FfmpegBinaryResolution.error(FfmpegBinaryErrorKind.missing);
}
