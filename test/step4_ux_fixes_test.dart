import 'dart:async';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/l10n/app_localizations_en.dart';
import 'package:bragimint/l10n/app_localizations_zh.dart';
import 'package:bragimint/models/audio_probe_info.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/models/transcode_item.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/error_message_mapper.dart';
import 'package:bragimint/services/file_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/widgets/common/app_dropdown_menu.dart';
import 'package:bragimint/widgets/common/left_sidebar.dart';
import 'package:bragimint/widgets/common/list_state.dart';
import 'package:bragimint/widgets/common/selectable_card.dart';
import 'package:bragimint/widgets/common/smart_menu_anchor.dart';
import 'package:bragimint/widgets/home/rename_control_panel.dart';
import 'package:bragimint/widgets/home/file_list_item.dart';
import 'package:bragimint/widgets/lyrics/lyrics_bottom_panel.dart';
import 'package:bragimint/widgets/lyrics/lyrics_search_dialog.dart';
import 'package:bragimint/widgets/settings/rename_settings.dart';
import 'package:bragimint/widgets/transcode/transcode_item_card.dart';

import 'support/lyrics_fakes.dart';
import 'support/process_fakes.dart';

Widget _wrapApp(
  Widget child, {
  Locale locale = const Locale('en'),
  TextScaler? textScaler,
}) {
  Widget app = MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('zh')],
    home: Scaffold(body: child),
  );
  if (textScaler != null) {
    app = MediaQuery(
      data: MediaQueryData(size: const Size(800, 600), textScaler: textScaler),
      child: app,
    );
  }
  return app;
}

void main() {
  group('Step 4A common widgets', () {
    testWidgets(
      'AppDropdownMenu keeps inner DropdownMenu state across selection updates',
      (WidgetTester tester) async {
        var selection = 'a';
        late StateSetter rebuild;

        await tester.pumpWidget(
          _wrapApp(
            StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return AppDropdownMenu<String>(
                  key: const ValueKey('outer-key'),
                  label: const Text('Format'),
                  initialSelection: selection,
                  entries: const [
                    DropdownMenuEntry(value: 'a', label: 'Alpha'),
                    DropdownMenuEntry(value: 'b', label: 'Beta'),
                  ],
                  onSelected: (v) {
                    if (v != null) setState(() => selection = v);
                  },
                );
              },
            ),
          ),
        );

        final elementBefore = tester.element(find.byType(DropdownMenu<String>));

        rebuild(() => selection = 'b');
        await tester.pump();

        final elementAfter = tester.element(find.byType(DropdownMenu<String>));
        expect(identical(elementBefore, elementAfter), isTrue);
      },
    );

    testWidgets(
      'LeftSidebar preserves sidebarExpanded when forcedCollapsed, has collapsed tooltips, and expands without overflow',
      (WidgetTester tester) async {
        final nav = NavigationController()..setSidebarExpanded(true);
        final audio = AudioProvider();
        final transcode = TranscodeProvider(
          binaryService: const FakeBinaryService.found(),
        );
        final lyrics = LyricsProvider();
        final locale = LocaleController()..setLocale(const Locale('en'));
        final theme = ThemeController();

        Future<void> pumpSidebarAtWidth(double width) async {
          await tester.binding.setSurfaceSize(Size(width, 800));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider.value(value: nav),
                ChangeNotifierProvider.value(value: audio),
                ChangeNotifierProvider.value(value: transcode),
                ChangeNotifierProvider.value(value: lyrics),
                ChangeNotifierProvider.value(value: locale),
                ChangeNotifierProvider.value(value: theme),
              ],
              child: _wrapApp(
                const Row(
                  children: [
                    LeftSidebar(),
                    Expanded(child: SizedBox()),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
        }

        // Narrow window forces collapse without overwriting user preference.
        await pumpSidebarAtWidth(900);
        final toggleBtn = tester.widget<IconButton>(
          find.ancestor(
            of: find.byIcon(Icons.menu),
            matching: find.byType(IconButton),
          ),
        );
        expect(toggleBtn.onPressed, isNull);
        expect(toggleBtn.tooltip, 'Window too narrow — resize to expand');
        expect(nav.sidebarExpanded, isTrue);

        // Collapsed icons all expose tooltips.
        for (final button in tester.widgetList<IconButton>(
          find.byType(IconButton),
        )) {
          expect(button.tooltip, isNotNull);
          expect(button.tooltip!.isNotEmpty, isTrue);
        }

        // Expanding on wide window animates cleanly with zero overflow frames.
        nav.setSidebarExpanded(false);
        await pumpSidebarAtWidth(1200);
        await tester.pumpAndSettle();

        nav.setSidebarExpanded(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SmartMenuAnchor scales menu width with MediaQuery textScaler',
      (WidgetTester tester) async {
        const labels = ['Sort by name'];

        await tester.pumpWidget(
          _wrapApp(
            const SmartMenuAnchor(
              icon: Icon(Icons.more_horiz),
              tooltip: 'Tools',
              widthEstimationLabels: labels,
              menuChildren: [MenuItemButton(child: Text('Item'))],
            ),
            textScaler: TextScaler.noScaling,
          ),
        );
        final baseWidth = tester
            .widget<MenuAnchor>(find.byType(MenuAnchor))
            .style!
            .minimumSize!
            .resolve({})!
            .width;

        await tester.pumpWidget(
          _wrapApp(
            const SmartMenuAnchor(
              icon: Icon(Icons.more_horiz),
              tooltip: 'Tools',
              widthEstimationLabels: labels,
              menuChildren: [MenuItemButton(child: Text('Item'))],
            ),
            textScaler: const TextScaler.linear(1.5),
          ),
        );
        final scaledWidth = tester
            .widget<MenuAnchor>(find.byType(MenuAnchor))
            .style!
            .minimumSize!
            .resolve({})!
            .width;

        expect(scaledWidth, greaterThan(baseWidth));
      },
    );

    testWidgets('ListPageScaffold allows scrolling in empty state', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrapApp(
          ListPageScaffold(
            listState: ListState.empty,
            controlPanel: const SizedBox(height: 200),
            empty: const SizedBox(height: 120, child: Text('Empty')),
            noMatch: const Text('No match'),
            itemCount: 0,
            itemBuilder: (_, _) => const SizedBox(),
            floatingPanel: const SizedBox(height: 56, width: 160),
          ),
        ),
      );

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(scrollView.physics, isNot(isA<NeverScrollableScrollPhysics>()));
    });

    testWidgets('ListStateSliver switches between empty, noMatch, and ready', (
      WidgetTester tester,
    ) async {
      Widget buildFor(ListState state) => _wrapApp(
        CustomScrollView(
          slivers: [
            ListStateSliver(
              state: state,
              empty: const Text('Empty'),
              noMatch: const Text('No match'),
              itemCount: 2,
              itemBuilder: (_, index) => Text('Item $index'),
            ),
          ],
        ),
      );

      await tester.pumpWidget(buildFor(ListState.empty));
      expect(find.text('Empty'), findsOneWidget);
      expect(find.text('No match'), findsNothing);

      await tester.pumpWidget(buildFor(ListState.noMatch));
      expect(find.text('No match'), findsOneWidget);
      expect(find.text('Empty'), findsNothing);

      await tester.pumpWidget(buildFor(ListState.ready));
      expect(find.text('Item 0'), findsOneWidget);
      expect(find.text('Item 1'), findsOneWidget);
    });

    testWidgets(
      'RenameControlPanel updates filter, sort criteria, and sort direction',
      (WidgetTester tester) async {
        final audioProvider = AudioProvider();
        addTearDown(audioProvider.dispose);
        final l10n = AppLocalizationsEn();

        await tester.pumpWidget(
          ChangeNotifierProvider<AudioProvider>.value(
            value: audioProvider,
            child: _wrapApp(const RenameControlPanel()),
          ),
        );

        await tester.tap(find.byTooltip(l10n.filter));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.showNeedRename));
        await tester.pumpAndSettle();
        expect(audioProvider.filter, FileFilter.invalid);

        await tester.tap(find.byTooltip(l10n.sort));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.sortByTitle));
        await tester.pumpAndSettle();
        expect(audioProvider.sortCriteria, 'title');

        expect(audioProvider.sortAscending, isTrue);
        await tester.tap(find.byTooltip(l10n.sortAscending));
        await tester.pumpAndSettle();
        expect(audioProvider.sortAscending, isFalse);
      },
    );
  });

  group('Step 4B error mapping and resilient scan', () {
    test('ErrorMessageMapper localizes technical errors cleanly in zh and en', () {
      final zh = AppLocalizationsZh();
      final en = AppLocalizationsEn();

      expect(
        ErrorMessageMapper.format(
          const PathAccessException('/restricted', OSError('Access denied', 5)),
          zh,
        ),
        zh.errorPermissionDenied,
      );
      expect(
        ErrorMessageMapper.format(
          const SocketException('Failed host lookup'),
          zh,
        ),
        zh.errorNetworkFailed,
      );
      expect(
        ErrorMessageMapper.format(
          const CertificateException('Invalid certificate'),
          zh,
        ),
        zh.errorNetworkFailed,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'TlsException: TLS handshake failed',
          en,
        ),
        en.errorNetworkFailed,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'CertificateException: Invalid certificate',
          en,
        ),
        en.errorNetworkFailed,
      );
      expect(
        ErrorMessageMapper.format(TimeoutException('timed out'), en),
        en.errorTimeout,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'ProcessException: ffprobe.exe -v error ... exited with code 1',
          zh,
        ),
        zh.errorAudioProcessFailed,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'metadataWriteFailed:PathAccessException: Access is denied',
          zh,
        ),
        '${zh.metadataWriteFailed}: ${zh.errorPermissionDenied}',
      );
      expect(
        ErrorMessageMapper.formatMessage(
          AppConstants.transcodeSkipOutputDirectoryMissing,
          en,
        ),
        en.transcodeOutputDirectoryMissing,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'FormatException: Invalid ffprobe output',
          zh,
        ),
        zh.errorInvalidFormat,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          'FileSystemException: Cannot open file, path = "D:\\ffmpeg\\song.mp3"',
          zh,
        ),
        zh.errorOperationFailed,
      );
      expect(
        ErrorMessageMapper.formatMessage(
          '[aac @ 0x1234] Some obscure ffmpeg stderr line',
          zh,
          fallback: zh.errorAudioProcessFailed,
        ),
        zh.errorAudioProcessFailed,
      );
      expect(
        ErrorMessageMapper.format(Exception('internal failure'), zh),
        zh.errorOperationFailed,
      );
      // Exact errno matching: errno = 32 must not match errno = 3.
      expect(
        ErrorMessageMapper.formatMessage(
          'OS Error: Broken pipe, errno = 32',
          en,
          fallback: en.errorOperationFailed,
        ),
        en.errorOperationFailed,
      );
      // Unrecognized non-Exception objects must return fallback instead of raw toString().
      expect(ErrorMessageMapper.format(Object(), en), en.errorOperationFailed);
      // Platform-aware errno 13: EACCES on POSIX, ERROR_INVALID_DATA on Windows.
      final errno13Mapped = ErrorMessageMapper.format(
        const FileSystemException('err', '', OSError('err', 13)),
        en,
      );
      expect(
        errno13Mapped,
        Platform.isWindows ? en.errorOperationFailed : en.errorPermissionDenied,
      );
      // Platform-aware errno 3: ERROR_PATH_NOT_FOUND on Windows, ESRCH on POSIX.
      final errno3Mapped = ErrorMessageMapper.format(
        const FileSystemException('err', '', OSError('err', 3)),
        en,
      );
      expect(
        errno3Mapped,
        Platform.isWindows ? en.errorFileNotFound : en.errorOperationFailed,
      );
      // Platform-aware errno 5: ERROR_ACCESS_DENIED on Windows, EIO on POSIX.
      final errno5Mapped = ErrorMessageMapper.format(
        const FileSystemException('err', '', OSError('err', 5)),
        en,
      );
      expect(
        errno5Mapped,
        Platform.isWindows ? en.errorPermissionDenied : en.errorOperationFailed,
      );
    });

    test(
      'FileService.scanDirectory finds nested audio files and handles missing roots',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'bragimint_scan_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final subDir = Directory(p.join(tempDir.path, 'sub'));
        await subDir.create();
        final mp3 = File(p.join(subDir.path, 'track.mp3'));
        final txt = File(p.join(subDir.path, 'notes.txt'));
        await mp3.writeAsBytes(const [1, 2, 3]);
        await txt.writeAsString('ignore');

        final found = await FileService.scanDirectory(tempDir.path);
        expect(found, [mp3.path]);

        final missing = await FileService.scanDirectory(
          p.join(tempDir.path, 'does_not_exist'),
        );
        expect(missing, isEmpty);
      },
    );
  });

  group('Step 4B Home, Transcode, and Lyrics cross-page consistency', () {
    testWidgets(
      'FileListItem uses Text.rich, tooltips, and per-item remove button',
      (WidgetTester tester) async {
        final tempDir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('bragimint_home_'),
        );
        addTearDown(() => tempDir!.delete(recursive: true));
        final filePath = p.join(tempDir!.path, 'old_song_name.mp3');
        await tester.runAsync(() => File(filePath).writeAsBytes(const [0, 1]));

        final provider = AudioProvider();
        await tester.runAsync(() => provider.addFiles([filePath]));
        final item = provider.files.single;
        item.status = ProcessingStatus.success;
        item.newFileName = 'Artist - New Title.mp3';

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(FileListItem(file: item)),
          ),
        );

        expect(find.byType(Tooltip), findsAtLeastNWidgets(2));
        expect(find.byIcon(Icons.close), findsOneWidget);

        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        expect(provider.totalFilesCount, 0);
      },
    );

    test(
      'TranscodeProvider validates missing output directory, recovers on re-pick, supports removeItem, replace guard, and re-evaluates completed items',
      () async {
        var dirExists = true;
        final existingFiles = <String>{'C:/music/a.flac', 'C:/music/b.flac'};
        final provider = TranscodeProvider(
          binaryService: const FakeBinaryService.found(),
          directoryExists: (_) => dirExists,
          fileExists: existingFiles.contains,
          probeRunner: (executable, arguments) async {
            return '''
codec_type=audio
codec_name=flac
sample_fmt=s32
sample_rate=96000
bits_per_raw_sample=24
duration=120.0
''';
          },
        );
        provider.setOutputMode(TranscodeOutputMode.outputDirectory);
        provider.setOutputDirectory('C:/fake/output');

        await provider.addFiles(const ['C:/music/a.flac', 'C:/music/b.flac']);
        expect(provider.totalFilesCount, 2);
        expect(
          provider.items.every((i) => i.status == TranscodeItemStatus.ready),
          isTrue,
        );

        // Non-empty list must survive an empty replace call.
        await provider.addFiles(const [], replace: true);
        expect(provider.totalFilesCount, 2);

        // removeItem removes a single track.
        provider.removeItem('C:/music/b.flac');
        expect(provider.totalFilesCount, 1);
        expect(provider.items.single.inputPath, 'C:/music/a.flac');

        // Missing directory marks outputDirectoryMissing, skips items, and blocks startTranscoding.
        dirExists = false;
        expect(provider.isOutputDirectoryMissing, isTrue);
        expect(provider.canStart, isFalse);
        final missingSummary = await provider.startTranscoding();
        expect(missingSummary.outputDirectoryMissing, isTrue);
        expect(
          provider.items.single.message,
          AppConstants.transcodeSkipOutputDirectoryMissing,
        );

        // Recreating the same folder and re-picking it recovers items to ready.
        dirExists = true;
        provider.setOutputDirectory('C:/fake/output');
        expect(provider.isOutputDirectoryMissing, isFalse);
        expect(provider.items.single.status, TranscodeItemStatus.ready);
        expect(provider.canStart, isTrue);

        // Completed item is re-evaluated when output format changes.
        provider.items.single.status = TranscodeItemStatus.success;
        provider.items.single.actualOutputPath = 'C:/fake/output/a.flac';
        provider.setOutputFormat(TranscodeOutputFormat.mp3);
        expect(provider.items.single.status, TranscodeItemStatus.ready);
        expect(provider.items.single.actualOutputPath, isNull);

        // Same-path replaceOriginal updated probeInfo does not upsample on preset change.
        provider.setOutputFormat(TranscodeOutputFormat.flac);
        provider.setOutputMode(TranscodeOutputMode.replaceOriginal);
        provider.items.single.probeInfo = const AudioProbeInfo(
          path: 'C:/music/a.flac',
          extension: 'flac',
          codecName: 'flac',
          kind: AudioEncodingKind.flac,
          sampleRate: 44100,
          bitDepth: 16,
        );
        provider.items.single.status = TranscodeItemStatus.success;
        provider.items.single.actualOutputPath = 'C:/music/a.flac';
        provider.setLosslessPreset(TranscodeLosslessPreset.cd24);
        expect(provider.items.single.status, TranscodeItemStatus.skipped);

        // Replace mode replaces list when non-empty.
        await provider.addFiles(const ['C:/music/b.flac'], replace: true);
        expect(provider.totalFilesCount, 1);
        expect(provider.items.single.inputPath, 'C:/music/b.flac');
      },
    );

    test(
      'AudioProvider.removeFile recalculates index-based preview names',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('bragimint_rm_');
        addTearDown(() => tempDir.delete(recursive: true));
        final fileA = p.join(tempDir.path, 'a.mp3');
        final fileB = p.join(tempDir.path, 'b.mp3');
        await File(fileA).writeAsBytes(const [1]);
        await File(fileB).writeAsBytes(const [2]);

        final provider = AudioProvider();
        await provider.addFiles([fileA, fileB]);
        for (final f in provider.files) {
          f.status = ProcessingStatus.success;
          f.metadata = AudioMetadata(file: File(f.path))
            ..title = p.basenameWithoutExtension(f.path);
        }
        provider.setPattern('{index} - {title}');
        expect(provider.files[0].newFileName, '01 - a.mp3');
        expect(provider.files[1].newFileName, '02 - b.mp3');

        provider.removeFile(provider.files.first);
        expect(provider.totalFilesCount, 1);
        expect(provider.files.single.path, fileB);
        expect(provider.files.single.newFileName, '01 - b.mp3');
      },
    );

    testWidgets(
      'TranscodeItemCard hides output for skipped, shows spinner for probing, and removes item',
      (WidgetTester tester) async {
        final provider = TranscodeProvider(
          binaryService: const FakeBinaryService.found(),
        );
        final skippedItem = TranscodeItem(
          inputPath: 'C:/music/a.mp3',
          status: TranscodeItemStatus.skipped,
          message: AppConstants.transcodeSkipLossyToLossless,
          probeInfo: const AudioProbeInfo(
            path: 'C:/music/a.mp3',
            extension: 'mp3',
            codecName: 'mp3',
            kind: AudioEncodingKind.mp3,
            sampleRate: 44100,
            bitRate: 320000,
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(TranscodeItemCard(item: skippedItem)),
          ),
        );

        expect(find.textContaining('Output:'), findsNothing);
        expect(find.byIcon(Icons.close), findsOneWidget);

        final probingItem = TranscodeItem(
          inputPath: 'C:/music/b.flac',
          status: TranscodeItemStatus.probing,
        );
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(TranscodeItemCard(item: probingItem)),
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets(
      'LyricsProvider preserves list on empty replace and LyricsBottomPanel shows filtered count summary',
      (WidgetTester tester) async {
        final provider = LyricsProvider(
          ioService: FakeLyricsIoService(),
          repository: LyricsRepository(sources: const []),
        );
        await provider.addFiles(const ['C:/music/song1.flac']);
        expect(provider.totalFilesCount, 1);

        // Empty replace must NOT wipe existing tracks.
        await provider.addFiles(const [], replace: true);
        expect(provider.totalFilesCount, 1);

        provider.setFilter(LyricItemFilter.saved);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(const LyricsBottomPanel()),
          ),
        );
        expect(find.text('Showing 0 / 1 tracks (matches all)'), findsOneWidget);
      },
    );

    testWidgets(
      'LyricsSearchDialog blocks empty manual search instead of silently falling back',
      (WidgetTester tester) async {
        final spySource = StubLyricsSource();
        final provider = LyricsProvider(
          ioService: FakeLyricsIoService(),
          repository: LyricsRepository(sources: [spySource]),
        );
        const item = LyricTaskItem(
          filePath: 'C:/music/track.flac',
          fileName: 'track.flac',
          title: 'Initial Song',
          artists: ['Artist A'],
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(const LyricsSearchDialog(item: item)),
          ),
        );
        await tester.pumpAndSettle();
        final callsAfterOpen = spySource.searchAttempts;
        expect(callsAfterOpen, greaterThanOrEqualTo(1));

        // Clear keyword: search button disables, Enter shows validation hint and does not search.
        await tester.enterText(find.byType(TextField), '   ');
        await tester.pump();

        final searchButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Search'),
        );
        expect(searchButton.onPressed, isNull);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(find.text('Enter a search keyword'), findsOneWidget);
        expect(spySource.searchAttempts, callsAfterOpen);
      },
    );

    test(
      'AudioProvider.renameAll removes already-correct files even on partial failure',
      () async {
        final dir = await Directory.systemTemp.createTemp('bragimint_renall_');
        addTearDown(() => dir.delete(recursive: true));
        final alreadyCorrect = p.join(dir.path, 'Correct.mp3');
        final missingSource = p.join(dir.path, 'Missing.mp3');
        await File(alreadyCorrect).writeAsBytes(const [1]);
        await File(missingSource).writeAsBytes(const [2]);

        final provider = AudioProvider();
        await provider.addFiles([alreadyCorrect, missingSource]);
        for (final f in provider.files) {
          f.status = ProcessingStatus.success;
          f.metadata = AudioMetadata(file: File(f.path))
            ..title = p.basenameWithoutExtension(f.path);
        }
        provider.setPattern('{title}');
        final missingItem = provider.files.firstWhere(
          (f) => f.path == missingSource,
        );
        missingItem.newFileName = 'Renamed.mp3';
        // Delete missingSource before renameAll so it fails while alreadyCorrect needs no rename.
        await File(missingSource).delete();

        final result = await provider.renameAll();
        expect(result.renamed, 0);
        expect(result.failed, 1);
        expect(provider.files.map((f) => f.path), [missingSource]);
      },
    );

    testWidgets(
      'RenameSettings passes onTap: null for the last locked artist separator',
      (WidgetTester tester) async {
        final audioProvider = AudioProvider();
        addTearDown(audioProvider.dispose);
        expect(audioProvider.allowedArtistSeparators, ['_']);

        await tester.pumpWidget(
          ChangeNotifierProvider<AudioProvider>.value(
            value: audioProvider,
            child: _wrapApp(
              const SingleChildScrollView(child: RenameSettings()),
            ),
          ),
        );

        final lockedCard = tester.widget<SelectableCard>(
          find.ancestor(
            of: find.text('_'),
            matching: find.byType(SelectableCard),
          ),
        );
        expect(lockedCard.isSelected, isTrue);
        expect(lockedCard.onTap, isNull);
      },
    );

    testWidgets(
      'LyricsSearchDialog shows error snackbar when applyDocumentToItem returns false',
      (WidgetTester tester) async {
        const candidate = LyricCandidate(
          sourceId: LyricSourceId.netease,
          id: 'c1',
          title: 'Initial Song',
          artists: ['Artist A'],
        );
        const doc = LyricDocument(
          lines: [LyricLine(startMs: 1000, originalText: 'Line 1')],
        );
        final spySource = StubLyricsSource(
          candidates: const [candidate],
          documents: const {'c1': doc},
        );
        final provider = LyricsProvider(
          ioService: FakeLyricsIoService(),
          repository: LyricsRepository(sources: [spySource]),
        );
        addTearDown(provider.dispose);
        // Item is NOT in provider.items, so applyDocumentToItem returns false.
        const item = LyricTaskItem(
          filePath: 'C:/music/orphan.flac',
          fileName: 'orphan.flac',
          title: 'Initial Song',
          artists: ['Artist A'],
        );

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: _wrapApp(const LyricsSearchDialog(item: item)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Apply & Save'));
        await tester.pumpAndSettle();

        expect(find.byType(LyricsSearchDialog), findsOneWidget);
        expect(
          find.text('Operation failed. Check logs for details.'),
          findsOneWidget,
        );
      },
    );
  });
}
