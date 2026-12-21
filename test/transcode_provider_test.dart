import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/services/file_task_coordinator.dart';

class _TestBinaryService extends FfmpegBinaryService {
  const _TestBinaryService();

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) => const FfmpegBinaryResolution.found(
    FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
  );
}

class _ValidatingBinaryService extends FfmpegBinaryService {
  final bool valid;
  final ({String? ffmpegPath, String? ffprobePath}) folderMatch;

  const _ValidatingBinaryService({
    this.valid = true,
    this.folderMatch = (ffmpegPath: null, ffprobePath: null),
  });

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) {
    if (customFfmpegPath == 'bad_ffmpeg') {
      return const FfmpegBinaryResolution.error(
        FfmpegBinaryErrorKind.customFfmpegInvalid,
        errorPath: 'bad_ffmpeg',
      );
    }
    return FfmpegBinaryResolution.found(
      FfmpegBinaryPaths(
        ffmpegPath: customFfmpegPath ?? 'auto_ffmpeg',
        ffprobePath: customFfprobePath ?? 'auto_ffprobe',
        ffmpegSource: customFfmpegPath != null
            ? FfmpegBinarySource.custom
            : FfmpegBinarySource.systemPath,
        ffprobeSource: customFfprobePath != null
            ? FfmpegBinarySource.custom
            : FfmpegBinarySource.systemPath,
      ),
    );
  }

  @override
  Future<bool> validateBinary(
    String path, {
    required String expectedTool,
    Duration timeout = AppConstants.ffmpegValidationTimeout,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
  }) async => valid;

  @override
  ({String? ffmpegPath, String? ffprobePath}) matchBinariesInDirectory(
    String directoryPath,
  ) => folderMatch;
}

void main() {
  group('numeric setting input', () {
    test('accepts allowed MP3 bitrate', () {
      final provider = TranscodeProvider();
      addTearDown(provider.dispose);

      provider.setMp3BitRateKbps(192);
      expect(provider.mp3BitRateKbps, 192);
    });

    test('accepts concurrency in range and rejects out-of-range values', () {
      final provider = TranscodeProvider();
      addTearDown(provider.dispose);

      expect(provider.trySetConcurrency(' 4 '), isTrue);
      expect(provider.concurrency, 4);

      expect(provider.trySetConcurrency('0'), isFalse);
      expect(provider.trySetConcurrency('6'), isFalse);
      expect(provider.concurrency, 4);
    });
  });

  test(
    'updates queued TranscodeItem inputPath on coordinator rename',
    () async {
      final coordinator = FileTaskCoordinator();
      final provider = TranscodeProvider(
        coordinator: coordinator,
        binaryService: const _TestBinaryService(),
        probeRunner: (_, args) async =>
            '{"format":{"format_name":"flac","duration":"120.0"},'
            '"streams":[{"codec_type":"audio","codec_name":"flac",'
            '"sample_rate":"96000","bits_per_raw_sample":"24"}]}',
      );
      addTearDown(provider.dispose);

      await provider.addFiles(['C:/Music/queued.flac']);
      final item = provider.items.single;
      item.status = TranscodeItemStatus.queued;

      coordinator.notifyFileRenamed(
        'C:/Music/queued.flac',
        'C:/Music/renamed.flac',
      );
      expect(identical(provider.items.single, item), isTrue);
      expect(item.inputPath, 'C:/Music/renamed.flac');
      expect(item.probeInfo?.path, 'C:/Music/renamed.flac');
    },
  );

  group('custom binary paths', () {
    test('sets and resets custom paths and surfaces invalid error', () {
      final provider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(),
      );
      addTearDown(provider.dispose);

      expect(provider.hasCustomBinaryPath, isFalse);
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.systemPath);

      provider.setCustomBinaryPaths(ffmpegPath: 'custom_ffmpeg');
      expect(provider.hasCustomBinaryPath, isTrue);
      expect(provider.customFfmpegPath, 'custom_ffmpeg');
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.custom);

      provider.setCustomBinaryPaths(ffmpegPath: 'bad_ffmpeg');
      expect(provider.binaryError, AppConstants.transcodeCustomFfmpegInvalid);
      expect(provider.binaryErrorPath, 'bad_ffmpeg');
      expect(provider.binaryPaths, isNull);

      provider.resetCustomBinaryPaths();
      expect(provider.hasCustomBinaryPath, isFalse);
      expect(provider.binaryError, isNull);
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.systemPath);
    });

    test('rejects invalid binary selected by picker', () async {
      final provider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(valid: false),
        pickExecutableFile: () async => 'C:/not_ffmpeg.exe',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomFfmpeg();
      expect(result, CustomBinaryPickResult.invalidBinary);
      expect(provider.customFfmpegPath, isNull);
    });

    test('applies valid binaries found in chosen folder', () async {
      final provider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(
          folderMatch: (
            ffmpegPath: 'C:/ff/ffmpeg.exe',
            ffprobePath: 'C:/ff/ffprobe.exe',
          ),
        ),
        pickDirectory: () async => 'C:/ff',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomBinaryFolder();
      expect(result, CustomBinaryPickResult.applied);
      expect(provider.customFfmpegPath, 'C:/ff/ffmpeg.exe');
      expect(provider.customFfprobePath, 'C:/ff/ffprobe.exe');
    });

    test('rejects folder containing only one executable', () async {
      final provider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(
          folderMatch: (ffmpegPath: 'C:/ff/ffmpeg.exe', ffprobePath: null),
        ),
        pickDirectory: () async => 'C:/ff',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomBinaryFolder();
      expect(result, CustomBinaryPickResult.incompleteFolder);
      expect(provider.customFfmpegPath, isNull);
      expect(provider.customFfprobePath, isNull);
    });

    test('sets custom ffprobe path and handles empty folder', () async {
      final ffprobeProvider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(valid: true),
        pickExecutableFile: () async => 'C:/ff/ffprobe.exe',
      );
      addTearDown(ffprobeProvider.dispose);

      final picked = await ffprobeProvider.pickAndSetCustomFfprobe();
      expect(picked, CustomBinaryPickResult.applied);
      expect(ffprobeProvider.customFfprobePath, 'C:/ff/ffprobe.exe');

      final emptyFolderProvider = TranscodeProvider(
        binaryService: const _ValidatingBinaryService(
          folderMatch: (ffmpegPath: null, ffprobePath: null),
        ),
        pickDirectory: () async => 'C:/empty',
      );
      addTearDown(emptyFolderProvider.dispose);

      final folderResult = await emptyFolderProvider
          .pickAndSetCustomBinaryFolder();
      expect(folderResult, CustomBinaryPickResult.notFoundInFolder);
    });

    test(
      'syncs customFfmpegPathNotifier across set, pick, and reset',
      () async {
        final notifier = ValueNotifier<String?>(null);
        addTearDown(notifier.dispose);
        final provider = TranscodeProvider(
          binaryService: const _ValidatingBinaryService(valid: true),
          customFfmpegPathNotifier: notifier,
          pickExecutableFile: () async => 'C:/picked/ffmpeg.exe',
        );
        addTearDown(provider.dispose);

        provider.setCustomBinaryPaths(ffmpegPath: 'C:/set/ffmpeg.exe');
        expect(notifier.value, 'C:/set/ffmpeg.exe');

        final picked = await provider.pickAndSetCustomFfmpeg();
        expect(picked, CustomBinaryPickResult.applied);
        expect(notifier.value, 'C:/picked/ffmpeg.exe');

        provider.resetCustomBinaryPaths();
        expect(notifier.value, isNull);
      },
    );
  });
}
