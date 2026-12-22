import 'dart:async';
import 'dart:io';

import 'package:bragimint/constants.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/services/transcode_task_queue.dart';

class FakeBinaryService extends FfmpegBinaryService {
  FakeBinaryService({
    FfmpegBinaryResolution? resolution,
    this.resolveCallback,
    this.valid = true,
    this.folderMatch = (ffmpegPath: null, ffprobePath: null),
    this.expectedTools,
  }) : _resolution =
           resolution ??
           const FfmpegBinaryResolution.found(
             FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
           );

  const FakeBinaryService.found({
    this.valid = true,
    this.folderMatch = (ffmpegPath: null, ffprobePath: null),
  }) : _resolution = const FfmpegBinaryResolution.found(
         FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe'),
       ),
       resolveCallback = null,
       expectedTools = null;

  const FakeBinaryService.missing()
    : _resolution = const FfmpegBinaryResolution.error(
        FfmpegBinaryErrorKind.missing,
      ),
      resolveCallback = null,
      valid = false,
      folderMatch = (ffmpegPath: null, ffprobePath: null),
      expectedTools = null;

  final FfmpegBinaryResolution _resolution;
  final FfmpegBinaryResolution Function(
    String? customFfmpegPath,
    String? customFfprobePath,
  )?
  resolveCallback;
  final bool valid;
  final ({String? ffmpegPath, String? ffprobePath}) folderMatch;
  final List<String>? expectedTools;

  @override
  FfmpegBinaryResolution resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
  }) {
    if (resolveCallback != null) {
      return resolveCallback!(customFfmpegPath, customFfprobePath);
    }
    return _resolution;
  }

  @override
  Future<bool> validateBinary(
    String path, {
    required String expectedTool,
    Duration timeout = AppConstants.ffmpegValidationTimeout,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
  }) async {
    expectedTools?.add(expectedTool);
    return valid;
  }

  @override
  ({String? ffmpegPath, String? ffprobePath}) matchBinariesInDirectory(
    String directoryPath,
  ) => folderMatch;
}

class FakeProcess implements Process {
  FakeProcess({
    int exitCode = 0,
    List<int> stdoutBytes = const [],
    Stream<List<int>>? stdoutStream,
    Stream<List<int>>? stderrStream,
    Completer<int>? exitCodeCompleter,
    bool hang = false,
    this.pid = 0,
  }) : _exitCode =
           exitCodeCompleter?.future ??
           (hang ? Completer<int>().future : Future.value(exitCode)),
       _stdout =
           stdoutStream ??
           (hang
               ? Completer<List<int>>().future.asStream()
               : Stream.fromIterable([stdoutBytes])),
       _stderr =
           stderrStream ??
           (hang
               ? Completer<List<int>>().future.asStream()
               : const Stream.empty());

  final Future<int> _exitCode;
  final Stream<List<int>> _stdout;
  final Stream<List<int>> _stderr;
  StreamController<List<int>>? _stdinController;
  IOSink? _stdin;

  @override
  IOSink get stdin {
    final existing = _stdin;
    if (existing != null) return existing;
    final controller = StreamController<List<int>>()..stream.listen((_) {});
    _stdinController = controller;
    return _stdin = IOSink(controller.sink);
  }

  Future<void> close() async {
    await _stdin?.close();
    await _stdinController?.close();
  }

  final List<ProcessSignal> killSignals = [];
  bool get killed => killSignals.isNotEmpty;

  @override
  final int pid;

  @override
  Future<int> get exitCode => _exitCode;

  @override
  Stream<List<int>> get stdout => _stdout;

  @override
  Stream<List<int>> get stderr => _stderr;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killSignals.add(signal);
    return true;
  }
}

class FakeProcessHandle implements TranscodeProcessHandle {
  FakeProcessHandle({
    Stream<List<int>>? stdout,
    required Stream<List<int>> stderr,
    int? exitCode,
    Future<int>? exitCodeFuture,
    void Function()? onKill,
  }) : _stdout = stdout ?? const Stream<List<int>>.empty(),
       _stderr = stderr,
       _exitCode = exitCodeFuture ?? Future<int>.value(exitCode ?? 0),
       _onKill = onKill;

  final Stream<List<int>> _stdout;
  final Stream<List<int>> _stderr;
  final Future<int> _exitCode;
  final void Function()? _onKill;
  bool killed = false;

  @override
  Stream<List<int>> get stdout => _stdout;

  @override
  Stream<List<int>> get stderr => _stderr;

  @override
  Future<int> get exitCode => _exitCode;

  @override
  bool kill() {
    killed = true;
    _onKill?.call();
    return true;
  }
}
