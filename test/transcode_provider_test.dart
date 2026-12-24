import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/services/file_task_coordinator.dart';

import 'support/process_fakes.dart';

FfmpegBinaryResolution _validatingResolve(
  String? customFfmpegPath,
  String? customFfprobePath,
) {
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

FakeBinaryService _validatingBinaryService({
  bool valid = true,
  ({String? ffmpegPath, String? ffprobePath}) folderMatch = (
    ffmpegPath: null,
    ffprobePath: null,
  ),
  List<String>? expectedTools,
}) => FakeBinaryService(
  resolveCallback: _validatingResolve,
  valid: valid,
  folderMatch: folderMatch,
  expectedTools: expectedTools,
);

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
        binaryService: const FakeBinaryService.found(),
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
    test('sets and resets custom paths and surfaces invalid error', () async {
      final provider = TranscodeProvider(
        binaryService: _validatingBinaryService(),
      );
      addTearDown(provider.dispose);

      await provider.refreshBinaryStatus();
      expect(provider.hasCustomBinaryPath, isFalse);
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.systemPath);

      await provider.setCustomBinaryPaths(ffmpegPath: 'custom_ffmpeg');
      expect(provider.hasCustomBinaryPath, isTrue);
      expect(provider.customFfmpegPath, 'custom_ffmpeg');
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.custom);

      await provider.setCustomBinaryPaths(ffmpegPath: 'bad_ffmpeg');
      expect(provider.binaryError, AppConstants.transcodeCustomFfmpegInvalid);
      expect(provider.binaryErrorPath, 'bad_ffmpeg');
      expect(provider.binaryPaths, isNull);

      await provider.resetCustomBinaryPaths();
      expect(provider.hasCustomBinaryPath, isFalse);
      expect(provider.binaryError, isNull);
      expect(provider.binaryPaths?.ffmpegSource, FfmpegBinarySource.systemPath);
    });

    test(
      'flags unexecutable persisted custom binary when validateExecutable is true',
      () async {
        final expectedTools = <String>[];
        final provider = TranscodeProvider(
          binaryService: _validatingBinaryService(
            valid: false,
            expectedTools: expectedTools,
          ),
        );
        addTearDown(provider.dispose);

        await provider.setCustomBinaryPaths(
          ffmpegPath: 'custom_ffmpeg',
          validateExecutable: true,
        );
        expect(provider.binaryPaths, isNull);
        expect(provider.binaryError, AppConstants.transcodeCustomFfmpegInvalid);
        expect(provider.binaryErrorPath, 'custom_ffmpeg');
        expect(expectedTools, [AppConstants.ffmpegBaseName]);
      },
    );

    test('rejects invalid binary selected by picker', () async {
      final expectedTools = <String>[];
      final provider = TranscodeProvider(
        binaryService: _validatingBinaryService(
          valid: false,
          expectedTools: expectedTools,
        ),
        pickExecutableFile: () async => 'C:/not_ffmpeg.exe',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomFfmpeg();
      expect(result, CustomBinaryPickResult.invalidBinary);
      expect(provider.customFfmpegPath, isNull);
      expect(expectedTools, [AppConstants.ffmpegBaseName]);
    });

    test('applies valid binaries found in chosen folder', () async {
      final expectedTools = <String>[];
      final provider = TranscodeProvider(
        binaryService: _validatingBinaryService(
          folderMatch: (
            ffmpegPath: 'C:/ff/ffmpeg.exe',
            ffprobePath: 'C:/ff/ffprobe.exe',
          ),
          expectedTools: expectedTools,
        ),
        pickDirectory: () async => 'C:/ff',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomBinaryFolder();
      expect(result, CustomBinaryPickResult.applied);
      expect(provider.customFfmpegPath, 'C:/ff/ffmpeg.exe');
      expect(provider.customFfprobePath, 'C:/ff/ffprobe.exe');
      expect(expectedTools, [
        AppConstants.ffmpegBaseName,
        AppConstants.ffprobeBaseName,
      ]);
    });

    test('rejects folder containing only one executable', () async {
      final expectedTools = <String>[];
      final provider = TranscodeProvider(
        binaryService: _validatingBinaryService(
          folderMatch: (ffmpegPath: 'C:/ff/ffmpeg.exe', ffprobePath: null),
          expectedTools: expectedTools,
        ),
        pickDirectory: () async => 'C:/ff',
      );
      addTearDown(provider.dispose);

      final result = await provider.pickAndSetCustomBinaryFolder();
      expect(result, CustomBinaryPickResult.incompleteFolder);
      expect(provider.customFfmpegPath, isNull);
      expect(provider.customFfprobePath, isNull);
      expect(expectedTools, isEmpty);
    });

    test('sets custom ffprobe path and handles empty folder', () async {
      final expectedTools = <String>[];
      final ffprobeProvider = TranscodeProvider(
        binaryService: _validatingBinaryService(
          valid: true,
          expectedTools: expectedTools,
        ),
        pickExecutableFile: () async => 'C:/ff/ffprobe.exe',
      );
      addTearDown(ffprobeProvider.dispose);

      final picked = await ffprobeProvider.pickAndSetCustomFfprobe();
      expect(picked, CustomBinaryPickResult.applied);
      expect(ffprobeProvider.customFfprobePath, 'C:/ff/ffprobe.exe');
      expect(expectedTools, [AppConstants.ffprobeBaseName]);

      final emptyFolderTools = <String>[];
      final emptyFolderProvider = TranscodeProvider(
        binaryService: _validatingBinaryService(
          folderMatch: (ffmpegPath: null, ffprobePath: null),
          expectedTools: emptyFolderTools,
        ),
        pickDirectory: () async => 'C:/empty',
      );
      addTearDown(emptyFolderProvider.dispose);

      final folderResult = await emptyFolderProvider
          .pickAndSetCustomBinaryFolder();
      expect(folderResult, CustomBinaryPickResult.notFoundInFolder);
      expect(emptyFolderTools, isEmpty);
    });

    test(
      'syncs customFfmpegPathNotifier across set, pick, and reset',
      () async {
        final expectedTools = <String>[];
        final notifier = ValueNotifier<String?>(null);
        addTearDown(notifier.dispose);
        final provider = TranscodeProvider(
          binaryService: _validatingBinaryService(
            valid: true,
            expectedTools: expectedTools,
          ),
          customFfmpegPathNotifier: notifier,
          pickExecutableFile: () async => 'C:/picked/ffmpeg.exe',
        );
        addTearDown(provider.dispose);

        await provider.setCustomBinaryPaths(ffmpegPath: 'C:/set/ffmpeg.exe');
        expect(notifier.value, 'C:/set/ffmpeg.exe');

        final picked = await provider.pickAndSetCustomFfmpeg();
        expect(picked, CustomBinaryPickResult.applied);
        expect(notifier.value, 'C:/picked/ffmpeg.exe');
        expect(expectedTools, [AppConstants.ffmpegBaseName]);

        await provider.resetCustomBinaryPaths();
        expect(notifier.value, isNull);
      },
    );

    test(
      'retains custom binary invalid state across ordinary refresh and recovers on explicit revalidation',
      () async {
        var isExecutableValid = false;
        final service = _MutableValidatingBinaryService(
          isValid: () => isExecutableValid,
        );
        final provider = TranscodeProvider(binaryService: service);
        addTearDown(provider.dispose);

        await provider.setCustomBinaryPaths(
          ffmpegPath: 'C:/custom/ffmpeg.exe',
          validateExecutable: true,
        );
        expect(
          provider.binaryErrorKind,
          FfmpegBinaryErrorKind.customFfmpegInvalid,
        );
        expect(provider.binaryPaths, isNull);

        // Ordinary refresh must not clear the invalid state for the same path.
        await provider.refreshBinaryStatus();
        expect(
          provider.binaryErrorKind,
          FfmpegBinaryErrorKind.customFfmpegInvalid,
        );
        expect(provider.binaryPaths, isNull);

        // Once repaired at the same path, explicit Refresh revalidates and recovers.
        isExecutableValid = true;
        await provider.refreshBinaryStatus(validateCustom: true);
        expect(provider.binaryErrorKind, isNull);
        expect(provider.binaryPaths?.ffmpegPath, 'C:/custom/ffmpeg.exe');
      },
    );

    test(
      'superseded refreshBinaryStatus awaits the latest refresh before returning',
      () async {
        final first = Completer<FfmpegBinaryResolution>();
        final second = Completer<FfmpegBinaryResolution>();
        var call = 0;
        final service = _SequencedBinaryService(() {
          call++;
          if (call == 1) {
            return Future.value(
              const FfmpegBinaryResolution.error(FfmpegBinaryErrorKind.missing),
            );
          }
          return call == 2 ? first.future : second.future;
        });
        final provider = TranscodeProvider(binaryService: service);
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);

        final firstRefresh = provider.refreshBinaryStatus();
        final secondRefresh = provider.refreshBinaryStatus();

        first.complete(
          const FfmpegBinaryResolution.error(FfmpegBinaryErrorKind.missing),
        );
        var firstFinished = false;
        unawaited(firstRefresh.then((_) => firstFinished = true));
        await Future<void>.delayed(Duration.zero);
        expect(firstFinished, isFalse);

        second.complete(
          const FfmpegBinaryResolution.found(
            FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
          ),
        );
        await Future.wait([firstRefresh, secondRefresh]);
        expect(firstFinished, isTrue);
        expect(provider.binaryPaths?.ffmpegPath, 'ffmpeg');
      },
    );

    test(
      'addFiles reserves busy ownership before awaiting refreshBinaryStatus',
      () async {
        final refreshGate = Completer<FfmpegBinaryResolution>();
        var resolveCalls = 0;
        var probeCalls = 0;
        final service = _SequencedBinaryService(() {
          resolveCalls++;
          if (resolveCalls == 1) {
            return Future.value(
              const FfmpegBinaryResolution.found(
                FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
              ),
            );
          }
          return refreshGate.future;
        });
        final provider = TranscodeProvider(
          binaryService: service,
          probeRunner: (_, _) async {
            probeCalls++;
            return 'codec_name=flac\nsample_fmt=s16\nsample_rate=44100\nbits_per_raw_sample=16\nduration=3.0\n';
          },
        );
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);

        final firstAdd = provider.addFiles(const ['a.flac']);
        expect(provider.isBusy, isTrue);
        final concurrentAdd = provider.addFiles(const ['b.flac']);
        await concurrentAdd;

        refreshGate.complete(
          const FfmpegBinaryResolution.found(
            FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
          ),
        );
        await firstAdd;

        expect(provider.isBusy, isFalse);
        expect(probeCalls, 1);
        expect(provider.items.map((e) => e.inputPath), ['a.flac']);
      },
    );

    test(
      'setCustomBinaryPaths with null paths and validateExecutable skips redundant refresh',
      () async {
        var resolveCalls = 0;
        final service = _SequencedBinaryService(() {
          resolveCalls++;
          return Future.value(
            const FfmpegBinaryResolution.found(
              FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
            ),
          );
        });
        final provider = TranscodeProvider(binaryService: service);
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);
        expect(resolveCalls, 1);

        await provider.setCustomBinaryPaths(
          ffmpegPath: null,
          ffprobePath: null,
          validateExecutable: true,
        );
        expect(resolveCalls, 1);
      },
    );

    test(
      'ordinary refresh during in-flight custom validation still enforces invalid result',
      () async {
        final validationGate = Completer<bool>();
        final service = _GatedValidatingBinaryService(validationGate.future);
        final provider = TranscodeProvider(binaryService: service);
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);

        final setFuture = provider.setCustomBinaryPaths(
          ffmpegPath: 'C:/custom/ffmpeg.exe',
          validateExecutable: true,
        );
        await Future<void>.delayed(Duration.zero);
        final ordinaryRefresh = provider.refreshBinaryStatus();

        validationGate.complete(false);
        await Future.wait([setFuture, ordinaryRefresh]);

        expect(
          provider.binaryErrorKind,
          FfmpegBinaryErrorKind.customFfmpegInvalid,
        );
        expect(provider.binaryPaths, isNull);
      },
    );

    test(
      'pickAndScanDirectory and startTranscoding reserve busy ownership before first await',
      () async {
        final dirGate = Completer<String?>();
        var pickCalls = 0;
        final provider = TranscodeProvider(
          binaryService: const FakeBinaryService.found(),
          pickDirectory: () {
            pickCalls++;
            return dirGate.future;
          },
        );
        addTearDown(provider.dispose);
        await Future<void>.delayed(Duration.zero);

        final firstPick = provider.pickAndScanDirectory();
        expect(provider.isBusy, isTrue);
        final concurrentPick = await provider.pickAndScanDirectory();
        final concurrentStart = await provider.startTranscoding();

        expect(concurrentPick.cancelled, isTrue);
        expect(concurrentStart.succeeded, 0);
        expect(pickCalls, 1);

        dirGate.complete(null);
        await firstPick;
        expect(provider.isBusy, isFalse);
      },
    );
  });
}

class _GatedValidatingBinaryService extends FfmpegBinaryService {
  _GatedValidatingBinaryService(this._validationResult);

  final Future<bool> _validationResult;

  @override
  Future<FfmpegBinaryResolution> resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
    Duration pathLookupTimeout = AppConstants.ffmpegPathLookupTimeout,
  }) async {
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
  }) => _validationResult;
}

class _MutableValidatingBinaryService extends FfmpegBinaryService {
  _MutableValidatingBinaryService({required this.isValid});

  final bool Function() isValid;

  @override
  Future<FfmpegBinaryResolution> resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
    Duration pathLookupTimeout = AppConstants.ffmpegPathLookupTimeout,
  }) async {
    return FfmpegBinaryResolution.found(
      FfmpegBinaryPaths(
        ffmpegPath: customFfmpegPath ?? 'ffmpeg',
        ffprobePath: customFfprobePath ?? 'ffprobe',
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
  }) async => isValid();
}

class _SequencedBinaryService extends FfmpegBinaryService {
  _SequencedBinaryService(this._next);

  final Future<FfmpegBinaryResolution> Function() _next;

  @override
  Future<FfmpegBinaryResolution> resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
    Duration pathLookupTimeout = AppConstants.ffmpegPathLookupTimeout,
  }) => _next();
}
