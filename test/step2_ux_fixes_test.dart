import 'dart:async';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/services/cover_image_service.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/widgets/common/bragimint_snack_bar.dart';
import 'package:bragimint/widgets/lyrics/lyrics_editor_dialog.dart';
import 'package:bragimint/widgets/lyrics/lyrics_search_dialog.dart';
import 'package:bragimint/widgets/metadata/metadata_edit_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _ControlledIoService extends LyricsIoService {
  _ControlledIoService({required this.items, required this.onInspect});

  final Map<String, LyricTaskItem> items;
  final Future<LocalLyricInspection> Function(
    String path,
    String? sidecarDirectory,
  )
  onInspect;

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    return items[audioFilePath]!;
  }

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
  }) {
    return onInspect(audioFilePath, sidecarDirectory);
  }

  @override
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  }) async {
    return saveTarget == LyricSaveTarget.embedded ? null : '/written/track.lrc';
  }
}

class _FakeAudioProvider extends AudioProvider {
  _FakeAudioProvider({this.completer});

  final Completer<void>? completer;

  @override
  Future<void> updateMetadata(
    AudioFile file, {
    required String title,
    required String trackArtist,
    required String albumArtist,
    required String album,
    required String trackNumber,
    required String trackTotal,
    required String year,
    required String genre,
    required String comment,
    int? discNumber,
    int? discTotal,
    double? bpm,
    String? composer,
    String? lyricist,
    String? publisher,
    String? language,
    String? lyrics,
    Map<String, String>? customTags,
    bool updateCover = false,
    CoverImageData? cover,
  }) async {
    if (completer != null) {
      await completer!.future;
    }
  }
}

class _StaticSource extends LyricsSource {
  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async => const [
    LyricCandidate(
      sourceId: LyricSourceId.netease,
      id: '1',
      title: 'Song A',
      artists: ['Artist A'],
    ),
  ];

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async =>
      const LyricDocument(
        lines: [LyricLine(startMs: 1000, originalText: 'Hello')],
      );
}

void main() {
  tearDown(BragiMintSnackBar.dismissCurrent);

  testWidgets(
    'BragiMintSnackBar renders above open Dialog, handles rapid calls, and dismisses via close icon',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => Dialog(
                      child: ElevatedButton(
                        onPressed: () {
                          // Two rapid same-frame calls must not trip OverlayEntry asserts.
                          BragiMintSnackBar.showFloating(
                            dialogContext,
                            message: 'First toast',
                          );
                          BragiMintSnackBar.showFloating(
                            dialogContext,
                            message: 'Second toast',
                            adaptiveHorizontalMargin: true,
                          );
                        },
                        child: const Text('Trigger'),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();

      expect(find.text('First toast'), findsNothing);
      expect(find.text('Second toast'), findsOneWidget);

      // Tap close button on the overlay toast (must be clickable above the dialog barrier).
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Second toast'), findsNothing);
    },
  );

  testWidgets(
    'LyricsEditorDialog guards unsaved edits on Esc, allows revert-to-clean, and honors Keep vs Discard',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final io = _ControlledIoService(
        items: {
          '/music/a.flac': const LyricTaskItem(
            filePath: '/music/a.flac',
            fileName: 'a.flac',
            title: 'Song A',
            artists: ['Artist A'],
            localSyncType: LyricSyncType.line,
            hasEmbeddedLyric: true,
          ),
        },
        onInspect: (_, _) async => const LocalLyricInspection(
          syncType: LyricSyncType.line,
          hasEmbeddedLyric: true,
          rawText: '[00:01.00]Initial line',
          embeddedText: '[00:01.00]Initial line',
        ),
      );
      final provider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(provider.dispose);
      await provider.addFiles(['/music/a.flac']);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          LyricsEditorDialog(item: provider.items.single),
                    );
                  },
                  child: const Text('Open Editor'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      // Edit existing line (sync type & hasContent stay unchanged).
      final editorField = find
          .descendant(of: find.byType(Dialog), matching: find.byType(TextField))
          .last;
      await tester.enterText(editorField, '[00:01.00]Modified line');
      await tester.pump();

      // Pressing Esc must open discard confirmation instead of closing directly.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的修改？'), findsOneWidget);

      // Keep editing returns to the editor with edits intact.
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsEditorDialog), findsOneWidget);

      // Reverting text back to initial value allows clean close without prompt.
      await tester.enterText(editorField, '[00:01.00]Initial line');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的修改？'), findsNothing);
      expect(find.byType(LyricsEditorDialog), findsNothing);
    },
  );

  testWidgets(
    'LyricsSearchDialog prompts on Esc after keyword edit and closes on Discard',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final provider = LyricsProvider(
        repository: LyricsRepository(sources: [_StaticSource()]),
        ioService: _ControlledIoService(
          items: {
            '/music/a.flac': const LyricTaskItem(
              filePath: '/music/a.flac',
              fileName: 'a.flac',
              title: 'Song A',
              artists: ['Artist A'],
            ),
          },
          onInspect: (_, _) async => const LocalLyricInspection(
            syncType: LyricSyncType.none,
            hasEmbeddedLyric: false,
          ),
        ),
      );
      addTearDown(provider.dispose);
      await provider.addFiles(['/music/a.flac']);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (_) =>
                          LyricsSearchDialog(item: provider.items.single),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Search'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Custom Query');
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('放弃未保存的修改？'), findsOneWidget);

      await tester.tap(find.text('放弃修改'));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsSearchDialog), findsNothing);
    },
  );

  test(
    'LyricsProvider.setSidecarDirectory rescans local status including decoding warning and cancels stale rescan on save',
    () async {
      final slowInspect = Completer<LocalLyricInspection>();
      var inspectCalls = 0;
      final io = _ControlledIoService(
        items: {
          '/music/a.flac': const LyricTaskItem(
            filePath: '/music/a.flac',
            fileName: 'a.flac',
            title: 'Song A',
            localSyncType: LyricSyncType.none,
          ),
        },
        onInspect: (_, sidecarDir) {
          inspectCalls++;
          if (sidecarDir == '/custom/dir') {
            return Future.value(
              const LocalLyricInspection(
                syncType: LyricSyncType.line,
                hasEmbeddedLyric: false,
                sidecarPath: '/custom/dir/a.lrc',
                rawText: '[00:01.00]From custom dir',
                hasDecodingWarning: true,
              ),
            );
          }
          return slowInspect.future;
        },
      );
      final provider = LyricsProvider(
        repository: LyricsRepository(sources: const []),
        ioService: io,
      );
      addTearDown(provider.dispose);
      await provider.addFiles(['/music/a.flac']);

      provider.setSidecarDirectory('/custom/dir');
      await Future<void>.delayed(Duration.zero);
      expect(inspectCalls, 1);
      expect(provider.items.single.sidecarPath, '/custom/dir/a.lrc');
      expect(provider.items.single.hasDecodingWarning, isTrue);

      // Start a slow rescan, then save newer lyrics before it finishes.
      provider.setSidecarDirectory('/slow/dir');
      final saved = await provider.saveRawLyricsToItem(
        '/music/a.flac',
        '[00:01.00]Fresh saved lyrics',
        saveTarget: LyricSaveTarget.embedded,
      );
      expect(saved, isTrue);

      // Completing the stale rescan must NOT overwrite the freshly saved item.
      slowInspect.complete(
        const LocalLyricInspection(
          syncType: LyricSyncType.none,
          hasEmbeddedLyric: false,
          hasDecodingWarning: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(provider.items.single.hasEmbeddedLyric, isTrue);
      expect(provider.items.single.hasDecodingWarning, isFalse);
      expect(
        provider.items.single.existingLyricsText,
        '[00:01.00]Fresh saved lyrics',
      );
    },
  );

  testWidgets(
    'MetadataEditDialog locks controls while submitting, shows Apply toast and Comment session hint',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final completer = Completer<void>();
      final audioProvider = _FakeAudioProvider(completer: completer);
      addTearDown(audioProvider.dispose);
      final file = AudioFile(
        path: '/music/test.flac',
        newFileName: 'test.flac',
        extension: 'flac',
        size: 1024,
        modified: DateTime(2026),
        status: ProcessingStatus.pending,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AudioProvider>.value(
          value: audioProvider,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (_) => MetadataEditDialog(file: file),
                    );
                  },
                  child: const Text('Open Meta'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Meta'));
      await tester.pumpAndSettle();

      // Comment field displays session-only hint.
      expect(find.textContaining('仅在本次会话内存中保留'), findsOneWidget);

      // Apply starts disabled until a tag or cover actually changes.
      final applyBeforeEdit = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, '应用'),
      );
      expect(applyBeforeEdit.onPressed, isNull);

      // Modify a field so Apply becomes enabled, then verify in-flight lock.
      await tester.enterText(find.byType(TextFormField).first, 'Updated Song');
      await tester.pump();

      await tester.tap(find.text('应用'));
      await tester.pump();

      final closeButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.close),
      );
      expect(closeButton.onPressed, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(MetadataEditDialog), findsOneWidget);

      // Complete save -> toast appears above the open dialog.
      completer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MetadataEditDialog), findsOneWidget);
      expect(find.text('标签已保存'), findsOneWidget);
    },
  );
}
