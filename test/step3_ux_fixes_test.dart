import 'dart:async';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/models/audio_probe_info.dart';
import 'package:bragimint/models/transcode_decision.dart';
import 'package:bragimint/models/transcode_item.dart';
import 'package:bragimint/models/transcode_request.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/locale_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/navigation_provider.dart';
import 'package:bragimint/providers/theme_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/metadata_service.dart';
import 'package:bragimint/services/probe_service.dart';
import 'package:bragimint/services/transcode_command_builder.dart';
import 'package:bragimint/services/transcode_task_queue.dart';
import 'package:bragimint/widgets/common/left_sidebar.dart';
import 'package:bragimint/widgets/common/number_setting_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

class _CancellableFakeProcess implements TranscodeProcessHandle {
  _CancellableFakeProcess() : _stderrController = StreamController<List<int>>();

  final StreamController<List<int>> _stderrController;
  final Completer<int> _exitCompleter = Completer<int>();
  bool killed = false;

  @override
  Stream<List<int>> get stdout => const Stream<List<int>>.empty();

  @override
  Stream<List<int>> get stderr => _stderrController.stream;

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  bool kill() {
    killed = true;
    if (!_stderrController.isClosed) {
      _stderrController.close();
    }
    if (!_exitCompleter.isCompleted) {
      _exitCompleter.complete(-1);
    }
    return true;
  }
}

class _StubProbeService extends ProbeService {
  _StubProbeService() : super(ffprobeExecutablePath: 'ffprobe');

  @override
  Future<AudioProbeInfo> probeFile(String filePath) async {
    return AudioProbeInfo(
      path: filePath,
      extension: '.flac',
      codecName: 'flac',
      kind: AudioEncodingKind.flac,
      sampleRate: 48000,
      bitDepth: 24,
      durationSeconds: 10,
      bitRate: null,
    );
  }
}

void main() {
  test('formatNewFileName sanitizes invalid template characters and dots', () {
    final slashName = MetadataService.formatNewFileName(
      artist: 'Artist',
      title: 'Title',
      extension: '.flac',
      pattern: '{artist}/{title}: test?',
      unknownArtist: 'Unknown Artist',
      unknownTitle: 'Unknown Title',
      unknownAlbum: 'Unknown Album',
      untitledTrack: 'Untitled',
    );
    expect(slashName, isNot(contains('/')));
    expect(slashName, isNot(contains(':')));
    expect(slashName, isNot(contains('?')));
    expect(slashName, endsWith('.flac'));

    final dotFallback = MetadataService.formatNewFileName(
      artist: 'Artist',
      title: '..',
      extension: '.flac',
      pattern: '{title}',
      unknownArtist: 'Unknown Artist',
      unknownTitle: 'Unknown Title',
      unknownAlbum: 'Unknown Album',
      untitledTrack: 'Untitled',
    );
    expect(dotFallback, 'Artist.flac');

    final reservedFallback = MetadataService.formatNewFileName(
      artist: 'Artist',
      title: 'CON',
      extension: '.flac',
      pattern: '{title}',
      unknownArtist: 'Unknown Artist',
      unknownTitle: 'Unknown Title',
      unknownAlbum: 'Unknown Album',
      untitledTrack: 'Untitled',
    );
    expect(reservedFallback, 'Artist.flac');

    final ctrlSanitized = MetadataService.formatNewFileName(
      artist: 'Art\nist',
      title: 'Song\t1',
      extension: '.flac',
      pattern: '{artist} - {title}',
      unknownArtist: 'Unknown Artist',
      unknownTitle: 'Unknown Title',
      unknownAlbum: 'Unknown Album',
      untitledTrack: 'Untitled',
    );
    expect(ctrlSanitized, isNot(contains('\n')));
    expect(ctrlSanitized, isNot(contains('\t')));
  });

  test(
    'AudioProvider deduplicates imported paths and preserves errors in invalid filter',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('bragimint_step3_');
      addTearDown(() => tempDir.delete(recursive: true));
      final filePath = p.join(tempDir.path, 'sample.mp3');
      await File(filePath).writeAsBytes(const [0, 1, 2, 3]);

      final provider = AudioProvider();
      addTearDown(provider.dispose);

      await provider.addFiles([filePath, filePath]);
      expect(provider.totalFilesCount, 1);

      // Adding the same file again (including different casing on Windows) must not duplicate.
      await provider.addFiles([
        Platform.isWindows ? filePath.toUpperCase() : filePath,
      ]);
      expect(provider.totalFilesCount, 1);

      // Failed item must stay visible when filtering to "needs rename" (FileFilter.invalid).
      provider.files.single.status = ProcessingStatus.error;
      provider.files.single.errorMessage = 'renameFailed';
      provider.setFilter(FileFilter.invalid);
      expect(provider.files, hasLength(1));
    },
  );

  testWidgets('LeftSidebar disables clear list on Settings page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final nav = NavigationController();
    final audio = AudioProvider();
    final transcode = TranscodeProvider();
    final lyrics = LyricsProvider();
    final locale = LocaleController();
    final theme = ThemeController();
    Directory? tempDir;
    addTearDown(() async {
      nav.dispose();
      audio.dispose();
      transcode.dispose();
      lyrics.dispose();
      locale.dispose();
      theme.dispose();
      if (tempDir != null && await tempDir!.exists()) {
        await tempDir!.delete(recursive: true);
      }
    });

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('bragimint_sidebar_');
      final filePath = p.join(tempDir!.path, 'track.mp3');
      await File(filePath).writeAsBytes(const [0, 1, 2, 3]);
      await audio.addFiles([filePath]);
    });
    expect(audio.totalFilesCount, 1);

    nav.navigateTo(AppPage.settings);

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
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: LeftSidebar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tapping clear list on Settings must NOT clear Home files.
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();
    expect(audio.totalFilesCount, 1);
  });

  testWidgets(
    'NumberSettingField commits edited value on focus loss and syncs external value',
    (tester) async {
      var submitted = <String>[];
      var currentVal = 2;

      late StateSetter rebuildHost;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuildHost = setState;
                return Column(
                  children: [
                    NumberSettingField(
                      label: 'Concurrency',
                      value: currentVal,
                      errorText: 'Invalid',
                      onSubmit: (text) {
                        submitted.add(text);
                        final parsed = int.tryParse(text);
                        if (parsed == null || parsed < 1 || parsed > 8) {
                          return false;
                        }
                        currentVal = parsed;
                        return true;
                      },
                    ),
                    const TextField(key: Key('other')),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '4');
      // Move focus away without pressing Enter -> must auto-commit!
      await tester.tap(find.byKey(const Key('other')));
      await tester.pumpAndSettle();

      expect(submitted, ['4']);
      expect(currentVal, 4);

      // External value update syncs text when unfocused.
      rebuildHost(() => currentVal = 6);
      await tester.pump();
      expect(find.text('6'), findsOneWidget);
    },
  );

  test(
    'TranscodeItem.canRun allows retrying error items and TranscodeTaskQueue.cancel kills active process & cleans temp output',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'bragimint_cancel_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final input1 = p.join(tempDir.path, 'a.flac');
      final input2 = p.join(tempDir.path, 'b.flac');
      await File(input1).writeAsBytes(const [1, 2, 3]);
      await File(input2).writeAsBytes(const [4, 5, 6]);

      const decision = TranscodeDecision(
        shouldTranscode: true,
        outputFormat: TranscodeOutputFormat.flac,
        targetSampleRate: 44100,
        targetBitDepth: 16,
        targetBitRateKbps: null,
        requiresFormatChange: false,
        requiresSampleRateChange: true,
        requiresBitDepthChange: true,
      );
      final probe1 = AudioProbeInfo(
        path: input1,
        extension: '.flac',
        codecName: 'flac',
        kind: AudioEncodingKind.flac,
        sampleRate: 96000,
        bitDepth: 24,
        durationSeconds: 10,
        bitRate: null,
      );
      final probe2 = AudioProbeInfo(
        path: input2,
        extension: '.flac',
        codecName: 'flac',
        kind: AudioEncodingKind.flac,
        sampleRate: 96000,
        bitDepth: 24,
        durationSeconds: 10,
        bitRate: null,
      );

      final item1 = TranscodeItem(
        inputPath: input1,
        probeInfo: probe1,
        decision: decision,
        status: TranscodeItemStatus.error,
      );
      final item2 = TranscodeItem(
        inputPath: input2,
        probeInfo: probe2,
        decision: decision,
        status: TranscodeItemStatus.ready,
      );
      // Error item with valid transcode decision must be retryable!
      expect(item1.canRun, isTrue);

      final startedPaths = <String>[];
      final firstProcessStarted = Completer<void>();
      late _CancellableFakeProcess activeProcess;
      late String createdTempOutput;

      final queue = TranscodeTaskQueue(
        ffmpegExecutablePath: 'ffmpeg',
        probeService: _StubProbeService(),
        commandBuilder: const TranscodeCommandBuilder(),
        processStarter: (_, args) async {
          createdTempOutput = args.last;
          startedPaths.add(createdTempOutput);
          await File(createdTempOutput).writeAsBytes(const [9, 9, 9]);
          activeProcess = _CancellableFakeProcess();
          if (!firstProcessStarted.isCompleted) firstProcessStarted.complete();
          return activeProcess;
        },
      );

      final runFuture = queue.run(
        items: [item1, item2],
        request: TranscodeRequest(
          outputFormat: TranscodeOutputFormat.flac,
          losslessPreset: TranscodeLosslessPreset.cd16,
          mp3BitRateKbps: 320,
          allowFormatOnlyConversion: false,
          enableDither: false,
          outputMode: TranscodeOutputMode.outputDirectory,
          outputDirectory: tempDir.path,
          concurrency: 1,
        ),
        onItemUpdated: (_) {},
      );

      await firstProcessStarted.future;
      queue.cancel();
      final results = await runFuture;

      expect(queue.isCancelled, isTrue);
      expect(activeProcess.killed, isTrue);
      expect(startedPaths, hasLength(1));
      expect(results, isEmpty);
      expect(item1.status, TranscodeItemStatus.ready);
      expect(item2.status, TranscodeItemStatus.ready);
      expect(await File(createdTempOutput).exists(), isFalse);
    },
  );
}
