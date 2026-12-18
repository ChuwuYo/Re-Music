import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:bragimint/main.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';

void main() {
  testWidgets('App builds and shows title', (WidgetTester tester) async {
    final audioProvider = AudioProvider();
    final localeController = LocaleController();
    final themeController = ThemeController();
    final navigationController = NavigationController();
    final transcodeProvider = TranscodeProvider();
    final lyricsProvider = LyricsProvider();
    addTearDown(() {
      audioProvider.dispose();
      transcodeProvider.dispose();
      lyricsProvider.dispose();
      localeController.dispose();
      themeController.dispose();
      navigationController.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: audioProvider),
          ChangeNotifierProvider.value(value: transcodeProvider),
          ChangeNotifierProvider.value(value: lyricsProvider),
          ChangeNotifierProvider.value(value: localeController),
          ChangeNotifierProvider.value(value: themeController),
          ChangeNotifierProvider.value(value: navigationController),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BragiMint'), findsWidgets);
    expect(find.byIcon(Icons.language), findsOneWidget);
  });
}
