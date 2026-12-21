import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/providers/lyrics_provider.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/services/file_task_coordinator.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

class _StubLyricsIoService extends LyricsIoService {
  _StubLyricsIoService(this.items);

  final Map<String, LyricTaskItem> items;
  final List<String> writtenPaths = [];

  @override
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    return items[audioFilePath] ??
        LyricTaskItem(
          filePath: audioFilePath,
          fileName: p.basename(audioFilePath),
          title: p.basenameWithoutExtension(audioFilePath),
        );
  }

  @override
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
  }) async {
    return const LocalLyricInspection(
      syncType: LyricSyncType.none,
      hasEmbeddedLyric: false,
    );
  }

  @override
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  }) async {
    writtenPaths.add(audioFilePath);
    return null;
  }
}

class _StubBinaryService extends FfmpegBinaryService {
  const _StubBinaryService();

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) => const FfmpegBinaryResolution.found(
    FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
  );
}

class _GatedLyricsSource extends LyricsSource {
  _GatedLyricsSource(this.gate, {this.returnEmpty = false});

  final Completer<void> gate;
  final bool returnEmpty;

  @override
  LyricSourceId get id => LyricSourceId.netease;

  @override
  Future<List<LyricCandidate>> search(
    LyricSearchQuery query, {
    int limit = AppConstants.lyricSearchLimit,
  }) async {
    await gate.future;
    if (returnEmpty) return const [];
    return [
      LyricCandidate(
        sourceId: LyricSourceId.netease,
        id: '1',
        title: query.title,
      ),
    ];
  }

  @override
  Future<LyricDocument?> fetchLyrics(LyricCandidate candidate) async {
    return const LyricDocument(
      lines: [LyricLine(startMs: 1000, originalText: 'Hello')],
    );
  }
}

void main() {
  group('FileTaskCoordinator', () {
    test('serializes overlapping locks on same canonical path', () async {
      final coordinator = FileTaskCoordinator();
      final events = <String>[];
      final firstGate = Completer<void>();

      final first = coordinator.withFileLock('C:/Music/Track.flac', () async {
        events.add('first-start');
        await firstGate.future;
        events.add('first-end');
      });

      await Future<void>.delayed(Duration.zero);
      expect(coordinator.isFileLocked(r'c:\music\track.flac'), isTrue);

      final second = coordinator.withFileLock(r'c:\music\track.flac', () async {
        events.add('second-start');
        events.add('second-end');
      });

      await Future<void>.delayed(Duration.zero);
      expect(events, ['first-start']);

      firstGate.complete();
      await Future.wait([first, second]);
      expect(events, [
        'first-start',
        'first-end',
        'second-start',
        'second-end',
      ]);
      expect(coordinator.isFileLocked('C:/Music/Track.flac'), isFalse);
    });

    test(
      'multi-path withFileLocks acquires in sorted order with real async overlap',
      () async {
        final coordinator = FileTaskCoordinator();
        final events = <String>[];
        final firstGate = Completer<void>();

        final first = coordinator.withFileLocks(
          ['C:/a.flac', 'C:/b.flac'],
          () async {
            events.add('ab-start');
            await firstGate.future;
            events.add('ab-end');
          },
        );
        await Future<void>.delayed(Duration.zero);
        expect(coordinator.isFileLocked('C:/a.flac'), isTrue);
        expect(coordinator.isFileLocked('C:/b.flac'), isTrue);

        final second = coordinator.withFileLocks(
          ['C:/b.flac', 'C:/a.flac'],
          () async {
            events.add('ba-start');
            events.add('ba-end');
          },
        );
        await Future<void>.delayed(Duration.zero);
        expect(events, ['ab-start']);

        firstGate.complete();
        await Future.wait([first, second]);

        expect(events, ['ab-start', 'ab-end', 'ba-start', 'ba-end']);
        expect(coordinator.isFileLocked('C:/a.flac'), isFalse);
        expect(coordinator.isFileLocked('C:/b.flac'), isFalse);
      },
    );
  });

  group('Cross-provider coordination', () {
    test(
      'rename, metadata, lyrics, and delimiter updates sync across providers',
      () async {
        final coordinator = FileTaskCoordinator();
        final io = _StubLyricsIoService({
          'C:/Music/01.flac': const LyricTaskItem(
            filePath: 'C:/Music/01.flac',
            fileName: '01.flac',
            title: 'Old Title',
            artists: ['A / B'],
            rawArtists: ['A / B'],
            album: 'Old Album',
          ),
        });
        final audioProvider = AudioProvider(coordinator: coordinator);
        final lyricsProvider = LyricsProvider(
          coordinator: coordinator,
          repository: LyricsRepository(sources: const []),
          ioService: io,
        );
        final transcodeProvider = TranscodeProvider(
          coordinator: coordinator,
          binaryService: const _StubBinaryService(),
          probeRunner: (_, args) async =>
              '{"format":{"format_name":"flac","duration":"120.0"},'
              '"streams":[{"codec_type":"audio","codec_name":"flac",'
              '"sample_rate":"96000","bits_per_raw_sample":"24"}]}',
        );
        addTearDown(() {
          audioProvider.dispose();
          lyricsProvider.dispose();
          transcodeProvider.dispose();
        });

        await lyricsProvider.addFiles(['C:/Music/01.flac']);
        await transcodeProvider.addFiles(['C:/Music/01.flac']);

        // 1. Artist delimiter change re-splits loaded lyrics items live.
        audioProvider.setArtistSplitDelimiters(const ['/']);
        expect(lyricsProvider.items.single.artists, ['A', 'B']);

        // 2. Metadata change updates lyrics item metadata.
        coordinator.notifyMetadataChanged(
          filePath: r'c:\music\01.flac',
          title: 'New Title',
          artists: ['Artist X / Artist Y'],
          rawArtists: ['Artist X / Artist Y'],
          album: 'New Album',
        );
        expect(lyricsProvider.items.single.title, 'New Title');
        expect(lyricsProvider.items.single.artists, ['Artist X', 'Artist Y']);
        expect(lyricsProvider.items.single.album, 'New Album');

        // 3. Rename event updates both LyricsProvider and TranscodeProvider paths.
        coordinator.notifyFileRenamed(
          'C:/Music/01.flac',
          'C:/Music/New Title.flac',
        );
        expect(lyricsProvider.items.single.filePath, 'C:/Music/New Title.flac');
        expect(lyricsProvider.items.single.fileName, 'New Title.flac');
        expect(
          transcodeProvider.items.single.inputPath,
          'C:/Music/New Title.flac',
        );
        expect(
          transcodeProvider.items.single.probeInfo?.path,
          'C:/Music/New Title.flac',
        );

        // 4. Canonical path lookup in LyricsProvider handles slash/case variants.
        final saved = await lyricsProvider.saveRawLyricsToItem(
          r'c:\music\new title.flac',
          '[00:01.00]Synced',
          saveTarget: LyricSaveTarget.embedded,
        );
        expect(saved, isTrue);
        expect(io.writtenPaths, ['C:/Music/New Title.flac']);
      },
    );

    test(
      'pickAndScanDirectory locks provider busy state during slow directory scan',
      () async {
        final scanGate = Completer<List<String>>();
        var scanCalls = 0;
        final audioProvider = AudioProvider(
          pickDirectory: () async => 'C:/Music',
          scanDirectory: (_) {
            scanCalls++;
            return scanGate.future;
          },
        );
        addTearDown(audioProvider.dispose);

        final first = audioProvider.pickAndScanDirectory();
        await Future<void>.delayed(Duration.zero);
        expect(audioProvider.isProcessing, isTrue);

        // Overlapping scan call must be rejected while busy.
        final second = await audioProvider.pickAndScanDirectory();
        expect(second.cancelled, isTrue);
        expect(scanCalls, 1);

        scanGate.complete(const []);
        final result = await first;
        expect(result.cancelled, isFalse);
        expect(result.foundCount, 0);
        expect(audioProvider.isProcessing, isFalse);
      },
    );

    test(
      'AudioProvider delegates shared preferences to FileTaskCoordinator as single source of truth',
      () {
        final coordinator = FileTaskCoordinator()
          ..singleFileAddMode = FileAddMode.replace
          ..directoryAddMode = FileAddMode.append;
        coordinator.updateArtistSplitDelimiters(const ['/']);

        final audioProvider = AudioProvider(coordinator: coordinator);
        addTearDown(audioProvider.dispose);

        expect(audioProvider.singleFileAddMode, FileAddMode.replace);
        expect(audioProvider.directoryAddMode, FileAddMode.append);
        expect(audioProvider.artistSplitDelimiters, const ['/']);
      },
    );

    test(
      'LyricsProvider.startBatchFetch remaps path moved mid-search and writes to new path',
      () async {
        final coordinator = FileTaskCoordinator();
        final gate = Completer<void>();
        final io = _StubLyricsIoService({
          'C:/Music/old.flac': const LyricTaskItem(
            filePath: 'C:/Music/old.flac',
            fileName: 'old.flac',
            title: 'Song',
          ),
        });
        final lyricsProvider = LyricsProvider(
          coordinator: coordinator,
          repository: LyricsRepository(sources: [_GatedLyricsSource(gate)]),
          ioService: io,
        );
        addTearDown(lyricsProvider.dispose);

        await lyricsProvider.addFiles(['C:/Music/old.flac']);
        final batchFuture = lyricsProvider.startBatchFetch();
        await Future<void>.delayed(Duration.zero);

        coordinator.notifyFileRenamed('C:/Music/old.flac', 'C:/Music/new.flac');
        gate.complete();

        final summary = await batchFuture;
        expect(summary.saved, 1);
        expect(io.writtenPaths, ['C:/Music/new.flac']);
      },
    );

    test(
      'LyricsProvider.startBatchFetch updates status on notFound after mid-search rename',
      () async {
        final coordinator = FileTaskCoordinator();
        final gate = Completer<void>();
        final io = _StubLyricsIoService({
          'C:/Music/old.flac': const LyricTaskItem(
            filePath: 'C:/Music/old.flac',
            fileName: 'old.flac',
            title: 'Song',
          ),
        });
        final lyricsProvider = LyricsProvider(
          coordinator: coordinator,
          repository: LyricsRepository(
            sources: [_GatedLyricsSource(gate, returnEmpty: true)],
          ),
          ioService: io,
        );
        addTearDown(lyricsProvider.dispose);

        await lyricsProvider.addFiles(['C:/Music/old.flac']);
        final batchFuture = lyricsProvider.startBatchFetch();
        await Future<void>.delayed(Duration.zero);

        coordinator.notifyFileRenamed('C:/Music/old.flac', 'C:/Music/new.flac');
        gate.complete();

        final summary = await batchFuture;
        expect(summary.notFound, 1);
        expect(lyricsProvider.items.single.filePath, 'C:/Music/new.flac');
        expect(lyricsProvider.items.single.status, LyricItemStatus.notFound);
      },
    );

    test(
      'LyricsIoService.writeLyrics(both) does not mutate embedded tag when sidecar staging fails',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-lyrics-both-stage-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        // Create a regular file where sidecarDirectory expects a directory.
        final blockingFile = File(p.join(tempDir.path, 'not_a_dir'));
        await blockingFile.writeAsString('block');

        var embeddedCalled = false;
        final ioService = LyricsIoService(
          embeddedWriter: (_, _) async {
            embeddedCalled = true;
          },
        );

        await expectLater(
          ioService.writeLyrics(
            audioFilePath: p.join(tempDir.path, 'track.flac'),
            formattedText: '[00:01.00]Test',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
            sidecarDirectory: blockingFile.path,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(embeddedCalled, isFalse);
      },
    );
  });
}
