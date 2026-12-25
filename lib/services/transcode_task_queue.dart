import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../constants.dart';
import '../models/audio_probe_info.dart';
import '../models/transcode_decision.dart';
import '../models/transcode_item.dart';
import '../models/transcode_request.dart';
import '../models/transcode_result.dart';
import 'file_service.dart';
import 'file_task_coordinator.dart';
import 'probe_service.dart';
import 'process_utils.dart';
import 'transcode_command_builder.dart';

abstract class TranscodeProcessHandle {
  Stream<List<int>> get stdout;
  Stream<List<int>> get stderr;
  Future<int> get exitCode;
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]);
}

class IoTranscodeProcessHandle implements TranscodeProcessHandle {
  final Process _process;

  IoTranscodeProcessHandle(this._process);

  @override
  Stream<List<int>> get stdout => _process.stdout;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) =>
      _process.kill(signal);
}

typedef TranscodeProcessStarter =
    Future<TranscodeProcessHandle> Function(
      String executable,
      List<String> arguments,
    );

class TranscodeTaskQueue {
  final String ffmpegExecutablePath;
  final ProbeService probeService;
  final TranscodeCommandBuilder commandBuilder;
  final FileTaskCoordinator? coordinator;
  final TranscodeProcessStarter _processStarter;
  final Duration _idleTimeout;
  final Duration _maxTimeout;
  final Duration _killGracePeriod;
  final RegExp _progressPattern = RegExp(r'time=(\d+):(\d+):(\d+(?:\.\d+)?)');
  final Set<TranscodeProcessHandle> _activeProcesses = {};
  final Map<TranscodeProcessHandle, Future<void>> _terminatingProcesses = {};
  Completer<void>? _cancelSignal;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  Future<void> _terminateHandle(TranscodeProcessHandle process) =>
      _terminatingProcesses.putIfAbsent(
        process,
        () => terminateProcessCallbacks(
          kill: process.kill,
          exitCode: process.exitCode,
          gracePeriod: _killGracePeriod,
        ),
      );

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final cancelSignal = _cancelSignal;
    if (cancelSignal != null && !cancelSignal.isCompleted) {
      cancelSignal.complete();
    }
    for (final process in List<TranscodeProcessHandle>.of(_activeProcesses)) {
      unawaited(_terminateHandle(process));
    }
  }

  TranscodeTaskQueue({
    required this.ffmpegExecutablePath,
    required this.probeService,
    required this.commandBuilder,
    this.coordinator,
    TranscodeProcessStarter? processStarter,
    Duration idleTimeout = AppConstants.transcodeIdleTimeout,
    Duration maxTimeout = AppConstants.transcodeMaxTimeout,
    Duration killGracePeriod = AppConstants.processKillGracePeriod,
  }) : _processStarter = processStarter ?? _defaultProcessStarter,
       _idleTimeout = idleTimeout,
       _maxTimeout = maxTimeout,
       _killGracePeriod = killGracePeriod;

  Future<List<TranscodeResult>> run({
    required List<TranscodeItem> items,
    required TranscodeRequest request,
    required void Function(TranscodeItem item) onItemUpdated,
  }) async {
    _cancelled = false;
    _cancelSignal = Completer<void>();
    _activeProcesses.clear();
    _terminatingProcesses.clear();
    final runnable = items.where((item) => item.canRun).toList(growable: false);
    final results = <TranscodeResult>[];
    if (runnable.isEmpty) return results;

    for (final item in runnable) {
      item.status = TranscodeItemStatus.queued;
      item.progress = 0.0;
      item.message = null;
    }

    final concurrency = request.concurrency
        .clamp(
          AppConstants.transcodeConcurrencyMin,
          AppConstants.transcodeConcurrencyMax,
        )
        .toInt();
    final reservedOutputPaths = <String>{};
    var nextIndex = 0;

    Future<void> worker() async {
      while (true) {
        if (_cancelled || nextIndex >= runnable.length) return;
        final item = runnable[nextIndex++];
        final result = await _runSingle(
          item: item,
          request: request,
          reservedOutputPaths: reservedOutputPaths,
          onItemUpdated: onItemUpdated,
        );
        if (result != null) {
          results.add(result);
        }
      }
    }

    await Future.wait(
      List.generate(
        concurrency > runnable.length ? runnable.length : concurrency,
        (_) => worker(),
      ),
    );
    if (_cancelled) {
      for (final item in runnable) {
        if (item.status == TranscodeItemStatus.queued) {
          item.status = TranscodeItemStatus.ready;
          item.progress = null;
          onItemUpdated(item);
        }
      }
    }
    return results;
  }

  Future<TranscodeResult?> _runSingle({
    required TranscodeItem item,
    required TranscodeRequest request,
    required Set<String> reservedOutputPaths,
    required void Function(TranscodeItem item) onItemUpdated,
  }) async {
    if (_cancelled) return null;
    final probeInfo = item.probeInfo;
    final decision = item.decision;
    if (probeInfo == null || decision == null) {
      item.status = TranscodeItemStatus.error;
      item.message = 'Transcode task is missing probe info or decision.';
      onItemUpdated(item);
      return TranscodeResult(
        inputPath: item.inputPath,
        status: item.status,
        errorMessage: item.message,
      );
    }

    TranscodeCommandPlan? plan;
    try {
      plan = commandBuilder.build(
        probeInfo: probeInfo,
        decision: decision,
        request: request,
        reservedOutputPaths: reservedOutputPaths,
      );
      if (_cancelled) {
        _unreservePaths(plan, reservedOutputPaths);
        return null;
      }
      var activePlan = plan;
      bool rebuildPlanIfTargetExists() {
        if (FileService.canonicalPathKey(activePlan.finalOutputPath) ==
                FileService.canonicalPathKey(item.inputPath) ||
            !File(activePlan.finalOutputPath).existsSync()) {
          return false;
        }
        final previousOutputKey = FileService.canonicalPathKey(
          activePlan.finalOutputPath,
        );
        _unreservePaths(activePlan, reservedOutputPaths);
        activePlan = commandBuilder.build(
          probeInfo: item.probeInfo ?? probeInfo,
          decision: decision,
          request: request,
          reservedOutputPaths: reservedOutputPaths,
        );
        plan = activePlan;
        return FileService.canonicalPathKey(activePlan.finalOutputPath) !=
            previousOutputKey;
      }

      Future<TranscodeResult?> executePlan() async {
        if (_cancelled) {
          _unreservePaths(activePlan, reservedOutputPaths);
          return null;
        }
        item.plannedOutputPath = activePlan.finalOutputPath;
        item.tempOutputPath = activePlan.commandOutputPath;
        item.status = TranscodeItemStatus.queued;
        item.progress = 0.0;
        item.message = null;
        onItemUpdated(item);

        final process = await _processStarter(
          ffmpegExecutablePath,
          activePlan.arguments,
        );
        _activeProcesses.add(process);
        if (_cancelled) {
          unawaited(_terminateHandle(process));
        }

        var exitCode = -1;
        var timedOut = false;
        String? timeoutReason;
        final stderrBuffer = StringBuffer();
        StreamSubscription<List<int>>? stdoutSubscription;
        StreamSubscription<List<int>>? stderrSubscription;
        Timer? idleTimer;
        Timer? maxTimer;
        final stdoutDone = Completer<void>();
        final stderrDone = Completer<void>();
        void completeStreams() {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
          if (!stderrDone.isCompleted) stderrDone.complete();
        }

        void triggerTimeout(String reason) {
          if (_cancelled || timedOut) return;
          timedOut = true;
          timeoutReason = reason;
          completeStreams();
          unawaited(_terminateHandle(process));
        }

        void resetIdleTimer() {
          idleTimer?.cancel();
          if (_cancelled || timedOut) return;
          idleTimer = Timer(
            _idleTimeout,
            () => triggerTimeout(
              'ffmpeg produced no output for ${_idleTimeout.inSeconds}s.',
            ),
          );
        }

        try {
          if (!_cancelled) {
            item.status = TranscodeItemStatus.running;
            onItemUpdated(item);
            resetIdleTimer();
            maxTimer = Timer(
              _maxTimeout,
              () => triggerTimeout(
                'ffmpeg exceeded max duration of ${_maxTimeout.inSeconds}s.',
              ),
            );
          }

          stdoutSubscription = process.stdout.listen(
            (_) => resetIdleTimer(),
            onDone: () {
              if (!stdoutDone.isCompleted) stdoutDone.complete();
            },
            onError: (Object _) {
              if (!stdoutDone.isCompleted) stdoutDone.complete();
            },
          );

          stderrSubscription = process.stderr.listen(
            (chunk) {
              resetIdleTimer();
              final text = utf8.decode(chunk, allowMalformed: true);
              stderrBuffer.write(text);
              _updateProgressFromChunk(item, text, probeInfo.durationSeconds);
              onItemUpdated(item);
            },
            onDone: () {
              if (!stderrDone.isCompleted) stderrDone.complete();
            },
            onError: (Object err, StackTrace st) {
              if (!stderrDone.isCompleted) stderrDone.completeError(err, st);
            },
          );
          final stderrFuture = stderrDone.future.catchError((Object _) {});

          exitCode = await process.exitCode;
          if (_cancelled || timedOut) {
            await _terminatingProcesses[process];
          } else {
            final drainFuture = Future.wait<void>([
              stdoutDone.future,
              stderrFuture,
            ]);
            final cancelFuture = _cancelSignal?.future;
            if (cancelFuture != null) {
              await Future.any<void>([drainFuture, cancelFuture]);
              if (_cancelled || timedOut) {
                await _terminatingProcesses[process];
              }
            } else {
              await drainFuture;
            }
          }
        } finally {
          idleTimer?.cancel();
          maxTimer?.cancel();
          final termination = _terminatingProcesses.remove(process);
          if (termination != null) {
            await termination;
          }
          _activeProcesses.remove(process);
          await stdoutSubscription?.cancel();
          await stderrSubscription?.cancel();
        }

        if (_cancelled) {
          await _cleanupOutput(
            activePlan.commandOutputPath,
            keepIfMatches: item.inputPath,
          );
          _unreservePaths(activePlan, reservedOutputPaths);
          item.status = TranscodeItemStatus.ready;
          item.progress = null;
          item.message = null;
          onItemUpdated(item);
          return null;
        }

        if (timedOut) {
          await _cleanupOutput(
            activePlan.commandOutputPath,
            keepIfMatches: item.inputPath,
          );
          _unreservePaths(activePlan, reservedOutputPaths);
          item.status = TranscodeItemStatus.error;
          item.message = timeoutReason ?? 'ffmpeg timed out.';
          _appendTranscodeErrorLog(
            item: item,
            stage: 'timeout',
            message: item.message!,
            rawOutput: stderrBuffer.toString(),
          );
          onItemUpdated(item);
          return TranscodeResult(
            inputPath: item.inputPath,
            status: item.status,
            errorMessage: item.message,
          );
        }

        if (exitCode != 0) {
          await _cleanupOutput(
            activePlan.commandOutputPath,
            keepIfMatches: item.inputPath,
          );
          _unreservePaths(activePlan, reservedOutputPaths);
          item.status = TranscodeItemStatus.error;
          item.message = _trimMessage(stderrBuffer.toString());
          _appendTranscodeErrorLog(
            item: item,
            stage: 'ffmpeg',
            message: item.message ?? 'ffmpeg exited with an error',
            rawOutput: stderrBuffer.toString(),
          );
          onItemUpdated(item);
          return TranscodeResult(
            inputPath: item.inputPath,
            status: item.status,
            errorMessage: item.message,
          );
        }

        try {
          final outputProbe = await probeService.probeFile(
            activePlan.commandOutputPath,
          );
          if (_cancelled) {
            await _cleanupOutput(
              activePlan.commandOutputPath,
              keepIfMatches: item.inputPath,
            );
            _unreservePaths(activePlan, reservedOutputPaths);
            item.status = TranscodeItemStatus.ready;
            item.progress = null;
            item.message = null;
            onItemUpdated(item);
            return null;
          }
          final validationError = _validateOutput(outputProbe, decision);
          if (validationError != null) {
            await _cleanupOutput(
              activePlan.commandOutputPath,
              keepIfMatches: item.inputPath,
            );
            _unreservePaths(activePlan, reservedOutputPaths);
            item.status = TranscodeItemStatus.error;
            item.message = validationError;
            _appendTranscodeErrorLog(
              item: item,
              stage: 'validate',
              message: validationError,
              rawOutput:
                  'output=${activePlan.commandOutputPath}\nexpected=${decision.outputFormat}/${decision.targetSampleRate}/${decision.targetBitDepth}/${decision.targetBitRateKbps}',
            );
            onItemUpdated(item);
            return TranscodeResult(
              inputPath: item.inputPath,
              status: item.status,
              errorMessage: validationError,
            );
          }

          if (request.outputMode == TranscodeOutputMode.replaceOriginal) {
            await FileService.replaceFileAtomically(
              activePlan.commandOutputPath,
              activePlan.finalOutputPath,
            );
            await _deleteSupersededInput(
              inputPath: item.inputPath,
              outputPath: activePlan.finalOutputPath,
            );
            if (TranscodeCommandBuilder.normalizePath(
                  activePlan.finalOutputPath,
                ) ==
                TranscodeCommandBuilder.normalizePath(item.inputPath)) {
              item.probeInfo = outputProbe;
            }
          }

          item.actualOutputPath = activePlan.finalOutputPath;
          item.progress = 1.0;
          item.status = TranscodeItemStatus.success;
          item.message = null;
          onItemUpdated(item);
          return TranscodeResult(
            inputPath: item.inputPath,
            outputPath: item.actualOutputPath,
            status: item.status,
            outputProbeInfo: outputProbe,
          );
        } catch (error) {
          await _cleanupOutput(
            activePlan.commandOutputPath,
            keepIfMatches: item.inputPath,
          );
          _unreservePaths(activePlan, reservedOutputPaths);
          if (_cancelled) {
            item.status = TranscodeItemStatus.ready;
            item.progress = null;
            item.message = null;
            onItemUpdated(item);
            return null;
          }
          item.status = TranscodeItemStatus.error;
          item.message = '$error';
          _appendTranscodeErrorLog(
            item: item,
            stage: 'exception',
            message: item.message ?? 'Unexpected transcode exception',
            rawOutput: 'output=${activePlan.commandOutputPath}',
          );
          onItemUpdated(item);
          return TranscodeResult(
            inputPath: item.inputPath,
            status: item.status,
            errorMessage: item.message,
          );
        }
      }

      final activeCoordinator = coordinator;
      if (activeCoordinator != null) {
        const maxRelockAttempts = 8;
        for (var attempt = 0; attempt < maxRelockAttempts; attempt++) {
          var needsRelock = false;
          final result = await activeCoordinator.withFileLocks(
            [item.inputPath, activePlan.finalOutputPath],
            () async {
              if (_cancelled) {
                _unreservePaths(activePlan, reservedOutputPaths);
                return null;
              }
              if (rebuildPlanIfTargetExists()) {
                needsRelock = true;
                return null;
              }
              return await executePlan();
            },
          );
          if (!needsRelock) {
            return result;
          }
        }
        throw FileSystemException(
          'Target output path kept conflicting during transcode lock retry',
          activePlan.finalOutputPath,
        );
      }
      if (_cancelled) {
        _unreservePaths(activePlan, reservedOutputPaths);
        return null;
      }
      rebuildPlanIfTargetExists();
      return await executePlan();
    } catch (error) {
      final failedPlan = plan;
      if (failedPlan != null) {
        await _cleanupOutput(
          failedPlan.commandOutputPath,
          keepIfMatches: item.inputPath,
        );
        _unreservePaths(failedPlan, reservedOutputPaths);
      }
      if (_cancelled) {
        item.status = TranscodeItemStatus.ready;
        item.progress = null;
        item.message = null;
        onItemUpdated(item);
        return null;
      }
      item.status = TranscodeItemStatus.error;
      item.message = '$error';
      _appendTranscodeErrorLog(
        item: item,
        stage: 'prepare',
        message: item.message ?? 'Failed before ffmpeg execution',
        rawOutput: 'ffmpeg=$ffmpegExecutablePath\ninput=${item.inputPath}',
      );
      onItemUpdated(item);
      return TranscodeResult(
        inputPath: item.inputPath,
        status: item.status,
        errorMessage: item.message,
      );
    }
  }

  void _updateProgressFromChunk(
    TranscodeItem item,
    String chunk,
    double? durationSeconds,
  ) {
    if (durationSeconds == null || durationSeconds <= 0) {
      item.progress = null;
      return;
    }

    for (final match in _progressPattern.allMatches(chunk)) {
      final hours = int.parse(match.group(1)!);
      final minutes = int.parse(match.group(2)!);
      final seconds = double.parse(match.group(3)!);
      final totalSeconds = hours * 3600 + minutes * 60 + seconds;
      item.progress = (totalSeconds / durationSeconds)
          .clamp(0.0, 0.99)
          .toDouble();
    }
  }

  void _unreservePaths(
    TranscodeCommandPlan plan,
    Set<String> reservedOutputPaths,
  ) {
    reservedOutputPaths.remove(
      TranscodeCommandBuilder.normalizePath(plan.commandOutputPath),
    );
    reservedOutputPaths.remove(
      TranscodeCommandBuilder.normalizePath(plan.finalOutputPath),
    );
  }

  String? _validateOutput(
    AudioProbeInfo outputProbe,
    TranscodeDecision decision,
  ) {
    if (outputProbe.outputFormatEquivalent != decision.outputFormat) {
      return 'Output format does not match the requested format.';
    }
    if (decision.targetSampleRate != null &&
        outputProbe.sampleRate != decision.targetSampleRate) {
      return 'Output sample rate does not match the requested target.';
    }
    if (decision.outputFormat == TranscodeOutputFormat.mp3) {
      final bitRate = outputProbe.bitRate != null
          ? (outputProbe.bitRate! / 1000).round()
          : null;
      final targetBitRate = decision.targetBitRateKbps;
      if (bitRate != null && targetBitRate != null) {
        // ffprobe MP3 bitrate can vary slightly depending on frame stats.
        if ((bitRate - targetBitRate).abs() > 16) {
          return 'Output bitrate does not match the requested target.';
        }
      }
      return null;
    }
    if (decision.targetBitDepth != null) {
      final outputBitDepth = outputProbe.bitDepth;
      // ffprobe may omit bits_per_* for some containers and report only s32/s32p.
      // In that case the effective depth is ambiguous; do not fail hard.
      if (outputBitDepth != null && outputBitDepth != decision.targetBitDepth) {
        return 'Output bit depth does not match the requested target.';
      }
    }
    return null;
  }

  Future<void> _deleteSupersededInput({
    required String inputPath,
    required String outputPath,
  }) async {
    if (inputPath.toLowerCase() == outputPath.toLowerCase()) {
      return;
    }
    final inputFile = File(inputPath);
    if (await inputFile.exists()) {
      await inputFile.delete();
    }
  }

  Future<void> _cleanupOutput(
    String outputPath, {
    required String keepIfMatches,
  }) async {
    if (outputPath.toLowerCase() == keepIfMatches.toLowerCase()) return;
    try {
      final file = File(outputPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup: on Windows a freshly terminated ffmpeg handle or
      // AV scanner may briefly lock the temp file.
    }
  }

  String _trimMessage(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'ffmpeg exited with an error.';
    }
    final lines = trimmed.split(RegExp(r'\r?\n'));
    return lines.reversed.firstWhere(
      (line) => line.trim().isNotEmpty,
      orElse: () => trimmed,
    );
  }

  static Future<TranscodeProcessHandle> _defaultProcessStarter(
    String executable,
    List<String> arguments,
  ) async {
    final process = await Process.start(executable, arguments);
    return IoTranscodeProcessHandle(process);
  }

  static void resetTranscodeErrorLog() =>
      ProbeService.resetDiagnosticLog(AppConstants.transcodeErrorLogFileName);

  static void _appendTranscodeErrorLog({
    required TranscodeItem item,
    required String stage,
    required String message,
    required String rawOutput,
  }) => ProbeService.appendDiagnosticLog(
    fileName: AppConstants.transcodeErrorLogFileName,
    stage: stage,
    fields: {
      'input': item.inputPath,
      'planned': item.plannedOutputPath ?? '',
      'temp': item.tempOutputPath ?? '',
      'message': message,
    },
    rawOutput: rawOutput,
    maxPreviewChars: 6000,
  );
}
