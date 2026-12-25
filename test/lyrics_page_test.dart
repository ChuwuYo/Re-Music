import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/screens/lyrics_page.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/widgets/common/app_menu_selector.dart';
import 'package:bragimint/widgets/common/smart_menu_anchor.dart';
import 'package:bragimint/widgets/lyrics/lyrics_editor_dialog.dart';
import 'package:bragimint/widgets/lyrics/lyrics_search_dialog.dart';

import 'support/lyrics_fakes.dart';

StubLyricsSource _defaultTestLyricsSource() => StubLyricsSource(
  candidates: const [
    LyricCandidate(
      sourceId: LyricSourceId.netease,
      id: '186016',
      title: '晴天',
      artists: ['周杰伦'],
      durationMs: 269000,
      hasVerbatimHint: true,
    ),
  ],
  documents: const {
    '186016': LyricDocument(
      lines: [
        LyricLine(
          startMs: 1000,
          endMs: 2000,
          originalText: '故事的小黄花',
          syllables: [
            LyricSyllable(startMs: 1000, endMs: 1500, text: '故事的'),
            LyricSyllable(startMs: 1500, endMs: 2000, text: '小黄花'),
          ],
        ),
      ],
    ),
  },
);

void main() {
  testWidgets(
    'LyricsPage renders empty state, track badges, and manual search dialog',
    (tester) async {
      final io = FakeLyricsIoService({
        '/music/sunny.flac': const LyricTaskItem(
          filePath: '/music/sunny.flac',
          fileName: 'sunny.flac',
          title: '晴天',
          artists: ['周杰伦'],
          album: '叶惠美',
          durationMs: 269000,
          localSyncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
        ),
      });
      final source = _defaultTestLyricsSource();
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: [source]),
        ioService: io,
      );
      addTearDown(lyricsProvider.dispose);
      final audioProvider = AudioProvider();
      addTearDown(audioProvider.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: audioProvider),
            ChangeNotifierProvider.value(value: lyricsProvider),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty state shown initially.
      expect(find.text('添加音频文件以检查或获取歌词'), findsOneWidget);

      // Add a track and verify status badges.
      await lyricsProvider.addFiles(['/music/sunny.flac']);
      await tester.pumpAndSettle();

      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('行级'), findsOneWidget);
      expect(find.text('内嵌'), findsOneWidget);
      expect(find.text('共 1 首曲目'), findsOneWidget);

      // Open manual search dialog, preview formatted verbatim lyrics, and apply.
      await tester.tap(find.byTooltip('手动搜词'));
      await tester.pumpAndSettle();

      const expectedOutput =
          '[ti:晴天]\n[ar:周杰伦]\n[al:叶惠美]\n[by:NetEase Cloud Music]\n'
          '[re:${AppConstants.appName}]\n[ve:${AppConstants.appVersion}]\n'
          '[00:01.00]故事的[00:01.50]小黄花[00:02.00]';
      expect(find.text('手动匹配歌词'), findsOneWidget);
      expect(find.text(expectedOutput), findsOneWidget);
      expect(source.capturedQueries, hasLength(1));
      expect(source.capturedQueries.single.title, '晴天');
      expect(source.capturedQueries.single.artists, ['周杰伦']);
      expect(source.capturedQueries.single.album, '叶惠美');

      await tester.tap(find.text('应用并保存'));
      await tester.pumpAndSettle();

      expect(io.writtenTexts['/music/sunny.flac'], expectedOutput);
      expect(find.text('逐字'), findsOneWidget);
      expect(find.text('已保存'), findsOneWidget);
      expect(find.text('已保存歌词：晴天'), findsOneWidget);
    },
  );

  testWidgets(
    'LyricsEditorDialog preserves TTML on offset and keeps drafts across source switches',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const ttmlText =
          '<tt xmlns="http://www.w3.org/ns/ttml"><body><div>'
          '<p begin="00:01.000" end="00:02.000">'
          '<span begin="00:01.000" end="00:02.000">Hello</span>'
          '</p></div></body></tt>';
      final io = FakeLyricsIoService(
        {
          '/music/dual.flac': const LyricTaskItem(
            filePath: '/music/dual.flac',
            fileName: 'dual.flac',
            title: 'Dual',
            artists: ['Artist'],
            localSyncType: LyricSyncType.verbatim,
            hasEmbeddedLyric: true,
            sidecarPath: '/music/dual.ttml',
            existingLyricsText: ttmlText,
          ),
        },
        {
          '/music/dual.flac': const LocalLyricInspection(
            syncType: LyricSyncType.verbatim,
            hasEmbeddedLyric: true,
            sidecarPath: '/music/dual.ttml',
            rawText: ttmlText,
            embeddedText: '[00:01.00]Embedded line',
            sidecarText: ttmlText,
          ),
        },
      );
      final audioProvider = AudioProvider();
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(audioProvider.dispose);
      addTearDown(lyricsProvider.dispose);

      await lyricsProvider.addFiles(['/music/dual.flac']);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: audioProvider),
            ChangeNotifierProvider.value(value: lyricsProvider),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('查看 / 编辑本地歌词'));
      await tester.pumpAndSettle();

      // Sidecar TTML is selected initially because verbatim > line.
      await tester.tap(find.text('+100 ms'));
      await tester.pumpAndSettle();

      // Switch to embedded, edit, then switch back to sidecar: draft preserved!
      final dialogFinder = find.byType(Dialog);
      final sidecarSegment = find
          .descendant(of: dialogFinder, matching: find.text('外挂文件'))
          .first;
      await tester.tap(
        find.descendant(of: dialogFinder, matching: find.text('内嵌歌词')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(of: dialogFinder, matching: find.byType(TextField))
            .last,
        '[00:01.00]Edited embedded',
      );
      await tester.tap(sidecarSegment);
      await tester.pumpAndSettle();
      // Shifted TTML draft should still be in place (00:01.100, TTML preserved).
      expect(
        (tester
                .widget<TextField>(
                  find
                      .descendant(
                        of: dialogFinder,
                        matching: find.byType(TextField),
                      )
                      .last,
                )
                .controller!
                .text)
            .contains('begin="00:01.100"'),
        isTrue,
      );

      // Switch back to embedded and verify edited embedded draft wasn't lost.
      await tester.tap(
        find.descendant(of: dialogFinder, matching: find.text('内嵌歌词')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find
                  .descendant(
                    of: dialogFinder,
                    matching: find.byType(TextField),
                  )
                  .last,
            )
            .controller!
            .text,
        '[00:01.00]Edited embedded',
      );

      // Switch back to TTML sidecar and save: format stays TTML and target is sidecar.
      await tester.tap(sidecarSegment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存（外挂文件）'));
      await tester.pumpAndSettle();

      expect(io.writtenTexts['/music/dual.flac'], contains('<tt'));
      expect(
        io.writtenTexts['/music/dual.flac'],
        contains('begin="00:01.100"'),
      );
      expect(io.writeLog.single.format, LyricOutputFormat.ttml);
      expect(io.writeLog.single.target, LyricSaveTarget.sidecar);
      expect(find.text('已保存歌词：Dual'), findsOneWidget);
    },
  );

  testWidgets(
    'Lyrics UI uses M3 MenuAnchor selectors, defers search past dialog open frame, and constrains offset input',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final source = _defaultTestLyricsSource();
      final io = FakeLyricsIoService(
        {
          '/music/track.flac': const LyricTaskItem(
            filePath: '/music/track.flac',
            fileName: 'track.flac',
            title: 'Track',
            artists: ['Artist'],
            localSyncType: LyricSyncType.line,
            hasEmbeddedLyric: true,
            existingLyricsText: '[00:01.00]Line',
          ),
        },
        {
          '/music/track.flac': const LocalLyricInspection(
            syncType: LyricSyncType.line,
            hasEmbeddedLyric: true,
            rawText: '[00:01.00]Line',
            embeddedText: '[00:01.00]Line',
          ),
        },
      );
      final audioProvider = AudioProvider();
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: [source]),
        ioService: io,
      );
      addTearDown(audioProvider.dispose);
      addTearDown(lyricsProvider.dispose);

      await lyricsProvider.addFiles(['/music/track.flac']);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: audioProvider),
            ChangeNotifierProvider.value(value: lyricsProvider),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Transfer menu uses SmartMenuAnchor.
      final transferMenuFinder = find.ancestor(
        of: find.byIcon(Icons.swap_horiz),
        matching: find.byType(SmartMenuAnchor),
      );
      expect(transferMenuFinder, findsOneWidget);

      // Opening manual search shows loading immediately and does not execute
      // search synchronously on the opening transition's first frame.
      await tester.tap(find.byTooltip('手动搜词'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(source.capturedQueries, isEmpty);

      await tester.pumpAndSettle();
      expect(source.capturedQueries, hasLength(1));

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // Open local lyrics editor: M3 AppMenuSelector present.
      await tester.tap(find.byTooltip('查看 / 编辑本地歌词'));
      await tester.pumpAndSettle();
      final dialogFinder = find.byType(Dialog);
      expect(
        find.descendant(
          of: dialogFinder,
          matching: find.byType(AppMenuSelector<LyricOutputFormat>),
        ),
        findsOneWidget,
      );

      // Custom offset field enforces signed bounded integer + persistent ms suffix.
      final offsetFieldFinder = find
          .descendant(of: dialogFinder, matching: find.byType(TextField))
          .first;
      final offsetWidget = tester.widget<TextField>(offsetFieldFinder);
      expect(offsetWidget.decoration?.suffixText, 'ms');

      await tester.enterText(offsetFieldFinder, 'abc');
      expect(offsetWidget.controller!.text, '');

      await tester.enterText(offsetFieldFinder, '600001');
      expect(offsetWidget.controller!.text, '');

      await tester.enterText(offsetFieldFinder, '-9223372036854775808');
      expect(offsetWidget.controller!.text, '');

      await tester.enterText(offsetFieldFinder, '0000000100');
      expect(offsetWidget.controller!.text, '');

      await tester.enterText(offsetFieldFinder, '-250');
      expect(offsetWidget.controller!.text, '-250');

      // Even when global outputFormat is TTML, shifting LRC must preserve LRC.
      lyricsProvider.setOutputFormat(LyricOutputFormat.ttml);
      await tester.tap(find.text('应用偏移'));
      await tester.pumpAndSettle();
      final bodyField = tester.widget<TextField>(
        find
            .descendant(of: dialogFinder, matching: find.byType(TextField))
            .last,
      );
      expect(bodyField.controller!.text, contains('[00:00.75]Line'));
      expect(bodyField.controller!.text, isNot(contains('<tt')));
    },
  );

  testWidgets(
    'LyricsSearchDialog downloads formatted lyric file via Save As callback without closing dialog',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const item = LyricTaskItem(
        filePath: '/music/Jay/sunny.flac',
        fileName: 'sunny.flac',
        title: '晴天',
        artists: ['周杰伦'],
        album: '叶惠美',
      );
      final source = _defaultTestLyricsSource();
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: [source]),
        ioService: FakeLyricsIoService({item.filePath: item}),
      );
      addTearDown(lyricsProvider.dispose);
      lyricsProvider.setSidecarDirectory('/custom/lyrics');

      String? capturedFileName;
      String? capturedDir;
      String? capturedContent;
      List<String>? capturedExts;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: lyricsProvider,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: LyricsSearchDialog(
                item: item,
                saveTextFile:
                    ({
                      required String fileName,
                      required String content,
                      String? dialogTitle,
                      String? initialDirectory,
                      List<String>? allowedExtensions,
                    }) async {
                      capturedFileName = fileName;
                      capturedDir = initialDirectory;
                      capturedContent = content;
                      capturedExts = allowedExtensions;
                      return '/custom/lyrics/$fileName';
                    },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Duration is shown on its own detail line to tell candidates apart.
      expect(find.text('4:29'), findsOneWidget);

      await tester.tap(find.text('下载文件'));
      await tester.pumpAndSettle();

      expect(capturedFileName, 'sunny.lrc');
      expect(capturedDir, '/custom/lyrics');
      expect(capturedExts, ['lrc']);
      expect(capturedContent, contains('[00:01.00]故事的[00:01.50]小黄花[00:02.00]'));
      expect(find.text('已保存歌词文件：sunny.lrc'), findsOneWidget);
      expect(find.byType(LyricsSearchDialog), findsOneWidget);
    },
  );

  testWidgets(
    'LyricsEditorDialog keeps dialog open and switches to remaining dirty carrier when both carriers were edited',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final io = FakeLyricsIoService(
        {
          '/music/dual2.flac': const LyricTaskItem(
            filePath: '/music/dual2.flac',
            fileName: 'dual2.flac',
            title: 'Dual2',
            artists: ['Artist'],
            localSyncType: LyricSyncType.line,
            hasEmbeddedLyric: true,
            sidecarPath: '/music/dual2.lrc',
            existingLyricsText: '[00:01.00]Embedded orig',
          ),
        },
        {
          '/music/dual2.flac': const LocalLyricInspection(
            syncType: LyricSyncType.line,
            hasEmbeddedLyric: true,
            sidecarPath: '/music/dual2.lrc',
            rawText: '[00:01.00]Embedded orig',
            embeddedText: '[00:01.00]Embedded orig',
            sidecarText: '[00:01.00]Sidecar orig',
          ),
        },
      );
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(lyricsProvider.dispose);
      await lyricsProvider.addFiles(['/music/dual2.flac']);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: lyricsProvider,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('查看 / 编辑本地歌词'));
      await tester.pumpAndSettle();

      final dialogFinder = find.byType(Dialog);
      final editorField = find
          .descendant(of: dialogFinder, matching: find.byType(TextField))
          .last;

      // Edit embedded carrier.
      await tester.enterText(editorField, '[00:01.00]Embedded edited');
      await tester.pump();

      // Switch to sidecar and edit it too.
      await tester.tap(
        find.descendant(of: dialogFinder, matching: find.text('外挂文件')).first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(editorField, '[00:02.00]Sidecar edited');
      await tester.pump();

      // Save sidecar: dialog must NOT close and must switch to dirty embedded tab.
      await tester.tap(find.text('保存（外挂文件）'));
      await tester.pumpAndSettle();

      expect(io.writeLog, hasLength(1));
      expect(io.writeLog.first.target, LyricSaveTarget.sidecar);
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        tester.widget<TextField>(editorField).controller!.text,
        '[00:01.00]Embedded edited',
      );
      expect(find.text('保存（内嵌标签）'), findsOneWidget);

      // Save embedded carrier: now both carriers are clean and dialog closes.
      await tester.tap(find.text('保存（内嵌标签）'));
      await tester.pumpAndSettle();

      expect(io.writeLog, hasLength(2));
      expect(io.writeLog.last.target, LyricSaveTarget.embedded);
      expect(io.writtenTexts['/music/dual2.flac'], '[00:01.00]Embedded edited');
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'LyricsEditorDialog stays read-only on inspect failure and recovers on Retry',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var failInspect = true;
      final io = _FlakyInspectLyricsIoService(
        shouldFail: () => failInspect,
        inspection: const LocalLyricInspection(
          syncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
          rawText: '[00:01.00]Recovered',
          embeddedText: '[00:01.00]Recovered',
        ),
      );
      final lyricsProvider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(lyricsProvider.dispose);
      await lyricsProvider.addFiles(['/music/flaky.flac']);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: lyricsProvider,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('View / edit local lyrics'));
      await tester.pumpAndSettle();

      // Failed load: shows Retry button, no editable TextField, Save disabled.
      expect(find.text('Retry'), findsOneWidget);
      final saveButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save (Embedded tag)'),
      );
      expect(saveButton.onPressed, isNull);

      // Retry succeeds and populates the editor.
      failInspect = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(find.text('[00:01.00]Recovered'), findsOneWidget);
    },
  );

  testWidgets(
    'LyricsEditorDialog guards import re-entrancy while file picker is pending',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var pickCalls = 0;
      final pickCompleter = Completer<List<String>>();
      final io = FakeLyricsIoService(const {}, const {
        '/music/import_guard.flac': LocalLyricInspection(
          syncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
          rawText: '[00:01.00]Hello',
          embeddedText: '[00:01.00]Hello',
        ),
      });
      final provider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
        pickFiles: ({List<String>? allowedExtensions}) {
          pickCalls++;
          return pickCompleter.future;
        },
      );
      addTearDown(provider.dispose);
      await provider.addFiles(['/music/import_guard.flac']);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: LyricsEditorDialog(item: provider.items.first),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import file'));
      await tester.pump();
      expect(pickCalls, 1);

      final importButton = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Import file'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(importButton.onPressed, isNull);

      pickCompleter.complete(const []);
      await tester.pumpAndSettle();

      final restoredButton = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Import file'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(restoredButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'LyricsEditorDialog shows error snackbar when saveRawLyricsToItem returns false',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final io = FakeLyricsIoService(const {}, const {
        '/music/orphan_editor.flac': LocalLyricInspection(
          syncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
          rawText: '[00:01.00]Hello',
          embeddedText: '[00:01.00]Hello',
        ),
      });
      final provider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(provider.dispose);
      const orphanItem = LyricTaskItem(
        filePath: '/music/orphan_editor.flac',
        fileName: 'orphan_editor.flac',
        title: 'Orphan',
        artists: ['Artist'],
      );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LyricsEditorDialog(item: orphanItem)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(FilledButton, 'Save (Embedded tag)'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LyricsEditorDialog), findsOneWidget);
      expect(
        find.text('Operation failed. Check logs for details.'),
        findsOneWidget,
      );
    },
  );
}

class _FlakyInspectLyricsIoService extends FakeLyricsIoService {
  _FlakyInspectLyricsIoService({
    required this.shouldFail,
    required this.inspection,
  });

  final bool Function() shouldFail;
  final LocalLyricInspection inspection;

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
    bool throwOnReadError = false,
  }) async {
    if (shouldFail()) {
      throw const FileSystemException('Read error');
    }
    return inspection;
  }
}
