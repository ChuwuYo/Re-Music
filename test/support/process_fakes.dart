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
  Future<FfmpegBinaryResolution> resolveDetailed({
    String? customFfmpegPath,
    String? customFfprobePath,
    Future<Process> Function(String executable, List<String> arguments)?
    startProcess,
    Duration pathLookupTimeout = AppConstants.ffmpegPathLookupTimeout,
  }) async {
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
  Future<({String? ffmpegPath, String? ffprobePath})> matchBinariesInDirectory(
    String directoryPath,
  ) async => folderMatch;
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
  }) : assert(
         !hang || exitCodeCompleter == null,
         'Do not combine hang: true with exitCodeCompleter',
       ) {
    if (hang) {
      final exitCompleter = Completer<int>();
      _hungExitCode = exitCompleter;
      _exitCode = exitCompleter.future;
    } else {
      _exitCode = exitCodeCompleter?.future ?? Future.value(exitCode);
    }
    if (stdoutStream != null) {
      _stdout = stdoutStream;
    } else if (hang) {
      final controller = StreamController<List<int>>();
      _hungStdout = controller;
      _stdout = controller.stream;
    } else {
      _stdout = Stream.fromIterable([stdoutBytes]);
    }
    if (stderrStream != null) {
      _stderr = stderrStream;
    } else if (hang) {
      final controller = StreamController<List<int>>();
      _hungStderr = controller;
      _stderr = controller.stream;
    } else {
      _stderr = const Stream.empty();
    }
  }

  late final Future<int> _exitCode;
  late final Stream<List<int>> _stdout;
  late final Stream<List<int>> _stderr;
  Completer<int>? _hungExitCode;
  StreamController<List<int>>? _hungStdout;
  StreamController<List<int>>? _hungStderr;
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

  /// Records [signal]. When `hang` is true, `SIGTERM` is ignored so timeout
  /// escalation tests observe `SIGKILL`, which completes [exitCode] with `-9`
  /// and closes hung stdio streams.
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killSignals.add(signal);
    if (signal == ProcessSignal.sigkill) {
      final exitCompleter = _hungExitCode;
      if (exitCompleter != null && !exitCompleter.isCompleted) {
        exitCompleter.complete(-9);
      }
      final stdoutController = _hungStdout;
      if (stdoutController != null && !stdoutController.isClosed) {
        stdoutController.close();
      }
      final stderrController = _hungStderr;
      if (stderrController != null && !stderrController.isClosed) {
        stderrController.close();
      }
    }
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
  final List<ProcessSignal> killSignals = [];
  bool killed = false;

  @override
  Stream<List<int>> get stdout => _stdout;

  @override
  Stream<List<int>> get stderr => _stderr;

  @override
  Future<int> get exitCode => _exitCode;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    killSignals.add(signal);
    _onKill?.call();
    return true;
  }
}
