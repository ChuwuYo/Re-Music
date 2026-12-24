import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../constants.dart';
import '../models/transcode_item.dart';
import '../models/transcode_request.dart';
import '../models/audio_probe_info.dart';
import '../services/ffmpeg_binary_service.dart';
import '../services/file_service.dart';
import '../services/file_task_coordinator.dart';
import '../services/probe_service.dart';
import '../services/transcode_command_builder.dart';
import '../services/transcode_rule_engine.dart';
import '../services/transcode_task_queue.dart';

part 'transcode_provider_execution.dart';

class TranscodeBatchSummary {
  const TranscodeBatchSummary({
    required this.succeeded,
    required this.failed,
    this.cancelled = false,
    this.outputDirectoryMissing = false,
  });

  final int succeeded;
  final int failed;
  final bool cancelled;
  final bool outputDirectoryMissing;
}

enum CustomBinaryPickResult {
  applied,
  cancelled,
  notFoundInFolder,
  incompleteFolder,
  invalidBinary,
}

class TranscodeProvider extends ChangeNotifier {
  final FileTaskCoordinator _coordinator;
  late final FileTaskListener _coordinatorListener;
  final FfmpegBinaryService _binaryService;
  final ValueNotifier<String?>? _customFfmpegPathNotifier;
  final TranscodeRuleEngine _ruleEngine;
  final TranscodeCommandBuilder _commandBuilder;
  final bool Function(String path) _directoryExists;
  final bool Function(String path) _fileExists;
  final ProbeCommandRunner? _probeRunner;
  final Future<List<String>> Function({List<String>? allowedExtensions})
  _pickFiles;
  final Future<String?> Function() _pickDirectory;
  final Future<String?> Function() _pickExecutableFile;
  final Future<List<String>> Function(
    String path, {
    List<String>? allowedExtensions,
  })
  _scanDirectory;

  static bool _defaultDirectoryExists(String path) =>
      Directory(path).existsSync();
  static bool _defaultFileExists(String path) => File(path).existsSync();

  FfmpegBinaryPaths? _binaryPaths;
  FfmpegToolStatus _ffmpegStatus = const FfmpegToolStatus.missing();
  FfmpegToolStatus _ffprobeStatus = const FfmpegToolStatus.missing();
  ProbeService? _probeService;
  String? _binaryError;
  FfmpegBinaryErrorKind? _binaryErrorKind;
  String? _binaryErrorPath;
  String? _customFfmpegPath;
  String? _customFfprobePath;
  String? _invalidCustomFfmpegPath;
  String? _invalidCustomFfprobePath;
  bool _pendingCustomFfmpegValidation = false;
  bool _pendingCustomFfprobeValidation = false;
  Future<void>? _activeBinaryRefresh;
  bool _isValidatingBinary = false;

  final List<TranscodeItem> _items = [];
  bool _isBusy = false;
  double _progress = 0.0;
  String? _outputDirectory;
  TranscodeItemFilter _filter = AppConstants.defaultTranscodeItemFilter;
  String _sortCriteria = AppConstants.defaultTranscodeSortCriteria;
  bool _sortAscending = AppConstants.defaultSortAscending;
  TranscodeOutputFormat _outputFormat =
      AppConstants.defaultTranscodeOutputFormat;
  TranscodeLosslessPreset _losslessPreset =
      AppConstants.defaultTranscodeLosslessPreset;
  int _mp3BitRateKbps = AppConstants.defaultTranscodeMp3BitRateKbps;
  bool _allowFormatOnlyConversion =
      AppConstants.defaultAllowFormatOnlyConversion;
  bool _enableDither = AppConstants.defaultEnableTranscodeDither;
  TranscodeOutputMode _outputMode = AppConstants.defaultTranscodeOutputMode;
  int _concurrency = AppConstants.defaultTranscodeConcurrency;
  List<TranscodeItem>? _cachedDisplayItems;

  @override
  void notifyListeners() {
    _cachedDisplayItems = null;
    super.notifyListeners();
  }

  TranscodeProvider({
    FileTaskCoordinator? coordinator,
    FfmpegBinaryService? binaryService,
    ValueNotifier<String?>? customFfmpegPathNotifier,
    TranscodeRuleEngine? ruleEngine,
    TranscodeCommandBuilder? commandBuilder,
    bool Function(String path)? directoryExists,
    bool Function(String path)? fileExists,
    ProbeCommandRunner? probeRunner,
    @visibleForTesting
    Future<List<String>> Function({List<String>? allowedExtensions})? pickFiles,
    @visibleForTesting Future<String?> Function()? pickDirectory,
    @visibleForTesting Future<String?> Function()? pickExecutableFile,
    @visibleForTesting
    Future<List<String>> Function(
      String path, {
      List<String>? allowedExtensions,
    })?
    scanDirectory,
  }) : _coordinator = coordinator ?? FileTaskCoordinator(),
       _binaryService = binaryService ?? const FfmpegBinaryService(),
       _customFfmpegPathNotifier = customFfmpegPathNotifier,
       _ruleEngine = ruleEngine ?? const TranscodeRuleEngine(),
       _commandBuilder = commandBuilder ?? const TranscodeCommandBuilder(),
       _directoryExists = directoryExists ?? _defaultDirectoryExists,
       _fileExists = fileExists ?? _defaultFileExists,
       _probeRunner = probeRunner,
       _pickFiles = pickFiles ?? FileService.pickFiles,
       _pickDirectory = pickDirectory ?? FileService.pickDirectory,
       _pickExecutableFile =
           pickExecutableFile ?? FileService.pickExecutableFile,
       _scanDirectory = scanDirectory ?? FileService.scanDirectory {
    _coordinatorListener = FileTaskListener(
      onFileRenamed: _handleCoordinatorFileRenamed,
    );
    _coordinator.addListener(_coordinatorListener);
    unawaited(refreshBinaryStatus());
  }

  List<TranscodeItem> get items => List.unmodifiable(_items);
  bool get isBusy => _isBusy;
  double get progress => _progress;
  String? get binaryError => _binaryError;
  FfmpegBinaryPaths? get binaryPaths => _binaryPaths;
  FfmpegToolStatus get ffmpegStatus => _ffmpegStatus;
  FfmpegToolStatus get ffprobeStatus => _ffprobeStatus;
  bool get isValidatingBinary => _isValidatingBinary;
  FfmpegBinaryErrorKind? get binaryErrorKind => _binaryErrorKind;
  String? get binaryErrorPath => _binaryErrorPath;
  String? get customFfmpegPath => _customFfmpegPath;
  String? get customFfprobePath => _customFfprobePath;
  bool get hasCustomBinaryPath =>
      _customFfmpegPath != null || _customFfprobePath != null;
  String? get outputDirectory => _outputDirectory;
  TranscodeOutputFormat get outputFormat => _outputFormat;
  TranscodeLosslessPreset get losslessPreset => _losslessPreset;
  int get mp3BitRateKbps => _mp3BitRateKbps;
  bool get allowFormatOnlyConversion => _allowFormatOnlyConversion;
  bool get enableDither => _enableDither;
  TranscodeOutputMode get outputMode => _outputMode;
  int get concurrency => _concurrency;
  int get totalFilesCount => _items.length;
  ListState get listState =>
      AppConstants.resolveListState(totalFilesCount, displayItems.length);
  int get runnableCount => _items.where((item) => item.canRun).length;
  TranscodeItemFilter get filter => _filter;
  String get sortCriteria => _sortCriteria;
  bool get sortAscending => _sortAscending;

  List<TranscodeItem> get displayItems {
    final cached = _cachedDisplayItems;
    if (cached != null) return cached;
    Iterable<TranscodeItem> result = _items;
    if (_filter != TranscodeItemFilter.all) {
      result = result.where(
        (item) => switch (_filter) {
          TranscodeItemFilter.ready => item.status == TranscodeItemStatus.ready,
          TranscodeItemFilter.skipped =>
            item.status == TranscodeItemStatus.skipped,
          TranscodeItemFilter.success =>
            item.status == TranscodeItemStatus.success,
          TranscodeItemFilter.error => item.status == TranscodeItemStatus.error,
          TranscodeItemFilter.all => true,
        },
      );
    }
    final list = result.toList();
    _sortItems(list);
    return _cachedDisplayItems = List<TranscodeItem>.unmodifiable(list);
  }

  bool get canStart =>
      !_isBusy &&
      runnableCount > 0 &&
      _binaryPaths != null &&
      !isOutputDirectoryMissing;

  bool get isOutputDirectoryMissing =>
      _outputMode == TranscodeOutputMode.outputDirectory &&
      _outputDirectory != null &&
      !_directoryExists(_outputDirectory!);

  String _pathKey(String path) => FileService.canonicalPathKey(path);

  TranscodeRequest get currentRequest => TranscodeRequest(
    outputFormat: _outputFormat,
    losslessPreset: _losslessPreset,
    mp3BitRateKbps: _mp3BitRateKbps,
    allowFormatOnlyConversion: _allowFormatOnlyConversion,
    enableDither: _enableDither,
    outputMode: _outputMode,
    outputDirectory: _outputDirectory,
    concurrency: _concurrency,
  );

  void setFilter(TranscodeItemFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _safeNotifyListeners();
  }

  void setSortCriteria(String criteria) {
    if (_sortCriteria == criteria) return;
    _sortCriteria = criteria;
    _safeNotifyListeners();
  }

  void setSortAscending(bool ascending) {
    if (_sortAscending == ascending) return;
    _sortAscending = ascending;
    _safeNotifyListeners();
  }

  Future<void> refreshBinaryStatus({bool validateCustom = false}) {
    if (_disposed) return Future.value();
    final generation = ++_binaryRefreshGeneration;
    late final Future<void> run;
    run =
        _runBinaryRefresh(
          generation: generation,
          validateCustom: validateCustom,
        ).whenComplete(() {
          if (identical(_activeBinaryRefresh, run)) {
            _activeBinaryRefresh = null;
          }
        });
    _activeBinaryRefresh = run;
    return run;
  }

  Future<void> _awaitSupersededRefresh(int generation) async {
    while (!_disposed && generation != _binaryRefreshGeneration) {
      final active = _activeBinaryRefresh;
      if (active == null) return;
      await active;
    }
  }

  bool _sameOptionalPath(String? a, String? b) =>
      a != null && b != null && _pathKey(a) == _pathKey(b);

  Future<void> _runBinaryRefresh({
    required int generation,
    required bool validateCustom,
  }) async {
    if (_disposed) return;
    final customFfmpeg = _customFfmpegPath;
    final customFfprobe = _customFfprobePath;
    _customFfmpegPathNotifier?.value = customFfmpeg;

    var resolution = await _binaryService.resolveDetailed(
      customFfmpegPath: customFfmpeg,
      customFfprobePath: customFfprobe,
    );
    if (_disposed) return;
    if (generation != _binaryRefreshGeneration) {
      await _awaitSupersededRefresh(generation);
      return;
    }

    if (resolution.isFound) {
      final paths = resolution.paths!;
      if (customFfmpeg != null &&
          (validateCustom || _pendingCustomFfmpegValidation)) {
        final valid = await _binaryService.validateBinary(
          paths.ffmpegPath,
          expectedTool: AppConstants.ffmpegBaseName,
        );
        if (_disposed) return;
        if (generation != _binaryRefreshGeneration) {
          await _awaitSupersededRefresh(generation);
          return;
        }
        _pendingCustomFfmpegValidation = false;
        if (!valid) {
          _invalidCustomFfmpegPath = customFfmpeg;
        } else if (_sameOptionalPath(_invalidCustomFfmpegPath, customFfmpeg)) {
          _invalidCustomFfmpegPath = null;
        }
      }
      if (customFfprobe != null &&
          (validateCustom || _pendingCustomFfprobeValidation)) {
        final valid = await _binaryService.validateBinary(
          paths.ffprobePath,
          expectedTool: AppConstants.ffprobeBaseName,
        );
        if (_disposed) return;
        if (generation != _binaryRefreshGeneration) {
          await _awaitSupersededRefresh(generation);
          return;
        }
        _pendingCustomFfprobeValidation = false;
        if (!valid) {
          _invalidCustomFfprobePath = customFfprobe;
        } else if (_sameOptionalPath(
          _invalidCustomFfprobePath,
          customFfprobe,
        )) {
          _invalidCustomFfprobePath = null;
        }
      }
      final ffmpegInvalid = _sameOptionalPath(
        _invalidCustomFfmpegPath,
        customFfmpeg,
      );
      final ffprobeInvalid = _sameOptionalPath(
        _invalidCustomFfprobePath,
        customFfprobe,
      );
      if (ffmpegInvalid) {
        resolution = FfmpegBinaryResolution.error(
          FfmpegBinaryErrorKind.customFfmpegInvalid,
          errorPath: paths.ffmpegPath,
          ffmpegStatus: FfmpegToolStatus.invalid(paths.ffmpegPath),
          ffprobeStatus: ffprobeInvalid
              ? FfmpegToolStatus.invalid(paths.ffprobePath)
              : resolution.effectiveFfprobeStatus,
        );
      } else if (ffprobeInvalid) {
        resolution = FfmpegBinaryResolution.error(
          FfmpegBinaryErrorKind.customFfprobeInvalid,
          errorPath: paths.ffprobePath,
          ffmpegStatus: resolution.effectiveFfmpegStatus,
          ffprobeStatus: FfmpegToolStatus.invalid(paths.ffprobePath),
        );
      }
    }

    if (_disposed) return;
    if (generation != _binaryRefreshGeneration) {
      await _awaitSupersededRefresh(generation);
      return;
    }
    _binaryPaths = resolution.paths;
    _ffmpegStatus = resolution.effectiveFfmpegStatus;
    _ffprobeStatus = resolution.effectiveFfprobeStatus;
    _probeService = _binaryPaths == null
        ? null
        : ProbeService(
            ffprobeExecutablePath: _binaryPaths!.ffprobePath,
            runner: _probeRunner,
          );
    _binaryErrorKind = resolution.errorKind;
    _binaryErrorPath = resolution.errorPath;
    _binaryError = resolution.errorMessage;
    _customFfmpegPathNotifier?.value = _customFfmpegPath;
    if (!_isBusy && _items.isNotEmpty) {
      _refreshDecisions(reevaluateCompleted: true);
      return;
    }
    _safeNotifyListeners();
  }

  Future<void> setCustomBinaryPaths({
    String? ffmpegPath,
    String? ffprobePath,
    bool validateExecutable = false,
  }) async {
    if (_isBusy || _disposed) return;
    final nextFfmpeg = FfmpegBinaryService.normalizeOptionalPath(ffmpegPath);
    final nextFfprobe = FfmpegBinaryService.normalizeOptionalPath(ffprobePath);
    final shouldValidate =
        validateExecutable && (nextFfmpeg != null || nextFfprobe != null);
    if (nextFfmpeg == _customFfmpegPath &&
        nextFfprobe == _customFfprobePath &&
        !shouldValidate) {
      return;
    }
    if (nextFfmpeg != _customFfmpegPath) {
      _invalidCustomFfmpegPath = null;
      _pendingCustomFfmpegValidation = validateExecutable && nextFfmpeg != null;
    } else if (validateExecutable && nextFfmpeg != null) {
      _pendingCustomFfmpegValidation = true;
    }
    if (nextFfprobe != _customFfprobePath) {
      _invalidCustomFfprobePath = null;
      _pendingCustomFfprobeValidation =
          validateExecutable && nextFfprobe != null;
    } else if (validateExecutable && nextFfprobe != null) {
      _pendingCustomFfprobeValidation = true;
    }
    _customFfmpegPath = nextFfmpeg;
    _customFfprobePath = nextFfprobe;
    _customFfmpegPathNotifier?.value = _customFfmpegPath;
    await refreshBinaryStatus(validateCustom: shouldValidate);
  }

  Future<void> resetCustomBinaryPaths() {
    if (_isBusy || _disposed) return Future.value();
    return setCustomBinaryPaths(ffmpegPath: null, ffprobePath: null);
  }

  Future<CustomBinaryPickResult> _runBinaryPick(
    Future<CustomBinaryPickResult> Function() action,
  ) async {
    if (_isBusy || _isValidatingBinary || _disposed) {
      return CustomBinaryPickResult.cancelled;
    }
    _isValidatingBinary = true;
    _safeNotifyListeners();
    var applied = false;
    try {
      final result = await action();
      applied = result == CustomBinaryPickResult.applied;
      return result;
    } finally {
      _isValidatingBinary = false;
      if (applied) {
        await refreshBinaryStatus();
      } else {
        _safeNotifyListeners();
      }
    }
  }

  Future<CustomBinaryPickResult> _pickAndSetCustomBinary(
    String expectedTool,
    void Function(String path) assign,
  ) => _runBinaryPick(() async {
    final selected = FfmpegBinaryService.normalizeOptionalPath(
      await _pickExecutableFile(),
    );
    if (_disposed || selected == null) return CustomBinaryPickResult.cancelled;
    final valid = await _binaryService.validateBinary(
      selected,
      expectedTool: expectedTool,
    );
    if (_disposed) return CustomBinaryPickResult.cancelled;
    if (!valid) return CustomBinaryPickResult.invalidBinary;
    assign(selected);
    return CustomBinaryPickResult.applied;
  });

  Future<CustomBinaryPickResult> pickAndSetCustomFfmpeg() =>
      _pickAndSetCustomBinary(AppConstants.ffmpegBaseName, (path) {
        _customFfmpegPath = path;
        _invalidCustomFfmpegPath = null;
        _pendingCustomFfmpegValidation = false;
      });

  Future<CustomBinaryPickResult> pickAndSetCustomFfprobe() =>
      _pickAndSetCustomBinary(AppConstants.ffprobeBaseName, (path) {
        _customFfprobePath = path;
        _invalidCustomFfprobePath = null;
        _pendingCustomFfprobeValidation = false;
      });

  Future<CustomBinaryPickResult> pickAndSetCustomBinaryFolder() =>
      _runBinaryPick(() async {
        final selectedDir = FfmpegBinaryService.normalizeOptionalPath(
          await _pickDirectory(),
        );
        if (_disposed || selectedDir == null) {
          return CustomBinaryPickResult.cancelled;
        }
        final matched = await _binaryService.matchBinariesInDirectory(
          selectedDir,
        );
        if (matched.ffmpegPath == null && matched.ffprobePath == null) {
          return CustomBinaryPickResult.notFoundInFolder;
        }
        if (matched.ffmpegPath == null || matched.ffprobePath == null) {
          return CustomBinaryPickResult.incompleteFolder;
        }
        final ffmpegValid = await _binaryService.validateBinary(
          matched.ffmpegPath!,
          expectedTool: AppConstants.ffmpegBaseName,
        );
        if (_disposed) return CustomBinaryPickResult.cancelled;
        if (!ffmpegValid) return CustomBinaryPickResult.invalidBinary;
        final ffprobeValid = await _binaryService.validateBinary(
          matched.ffprobePath!,
          expectedTool: AppConstants.ffprobeBaseName,
        );
        if (_disposed) return CustomBinaryPickResult.cancelled;
        if (!ffprobeValid) return CustomBinaryPickResult.invalidBinary;
        _customFfmpegPath = matched.ffmpegPath;
        _customFfprobePath = matched.ffprobePath;
        _invalidCustomFfmpegPath = null;
        _invalidCustomFfprobePath = null;
        _pendingCustomFfmpegValidation = false;
        _pendingCustomFfprobeValidation = false;
        return CustomBinaryPickResult.applied;
      });

  Future<bool> openBinaryDownloadPage() async {
    return _binaryService.openDownloadPage();
  }

  Future<bool> openBinaryFolder() async {
    return _binaryService.openBinaryFolder();
  }

  void setOutputFormat(TranscodeOutputFormat format) {
    if (_outputFormat == format) return;
    _outputFormat = format;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setLosslessPreset(TranscodeLosslessPreset preset) {
    if (_losslessPreset == preset) return;
    _losslessPreset = preset;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setMp3BitRateKbps(int value) {
    if (_mp3BitRateKbps == value) return;
    _mp3BitRateKbps = value;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setAllowFormatOnlyConversion(bool value) {
    if (_allowFormatOnlyConversion == value) return;
    _allowFormatOnlyConversion = value;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setEnableDither(bool value) {
    if (_enableDither == value) return;
    _enableDither = value;
    _safeNotifyListeners();
  }

  void setOutputMode(TranscodeOutputMode mode) {
    if (_outputMode == mode) return;
    _outputMode = mode;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setOutputDirectory(String? path) {
    final normalized = path?.trim();
    final effective = normalized?.isEmpty == true ? null : normalized;
    final unchanged = _outputDirectory == effective;
    if (unchanged &&
        (_outputMode != TranscodeOutputMode.outputDirectory ||
            effective == null)) {
      return;
    }
    _outputDirectory = effective;
    _refreshDecisions(reevaluateCompleted: true);
  }

  void setConcurrency(int value) {
    final normalized = value
        .clamp(
          AppConstants.transcodeConcurrencyMin,
          AppConstants.transcodeConcurrencyMax,
        )
        .toInt();
    if (_concurrency == normalized) return;
    _concurrency = normalized;
    _safeNotifyListeners();
  }

  bool trySetConcurrency(String text) {
    final value = int.tryParse(text.trim());
    if (value == null ||
        value < AppConstants.transcodeConcurrencyMin ||
        value > AppConstants.transcodeConcurrencyMax) {
      return false;
    }
    setConcurrency(value);
    return true;
  }

  Future<void> clearItems() async {
    if (_isBusy) return;
    _items.clear();
    _progress = 0.0;
    _safeNotifyListeners();
  }

  void removeItem(String inputPath) {
    if (_isBusy || _disposed) return;
    final before = _items.length;
    _items.removeWhere(
      (item) => _pathKey(item.inputPath) == _pathKey(inputPath),
    );
    if (_items.length != before) {
      _refreshDecisions();
    }
  }

  Future<void> addFiles(List<String> paths, {bool replace = false}) async {
    if (_isBusy || _disposed || paths.isEmpty) return;
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();

    try {
      await refreshBinaryStatus();
      if (_disposed || _probeService == null) {
        return;
      }
      await _ingestPaths(paths, replace: replace);
    } finally {
      _isBusy = false;
      _progress = 0.0;
      _safeNotifyListeners();
    }
  }

  Future<void> _ingestPaths(List<String> paths, {required bool replace}) async {
    final existingPaths = replace
        ? <String>{}
        : _items.map((item) => _pathKey(item.inputPath)).toSet();
    final newItems = <TranscodeItem>[];
    for (final path in paths) {
      if (existingPaths.add(_pathKey(path))) {
        newItems.add(
          TranscodeItem(inputPath: path, status: TranscodeItemStatus.probing),
        );
      }
    }
    if (newItems.isEmpty) return;

    ProbeService.resetProbeErrorLog();

    if (replace) {
      _items.clear();
    }
    _items.addAll(newItems);
    _safeNotifyListeners();

    var completed = 0;
    for (
      int index = 0;
      index < newItems.length;
      index += AppConstants.transcodeProbeConcurrency
    ) {
      final chunk = newItems
          .skip(index)
          .take(AppConstants.transcodeProbeConcurrency)
          .toList(growable: false);
      await Future.wait(chunk.map(_probeAndDecide));
      if (_disposed) return;
      completed += chunk.length;
      _progress = completed / newItems.length;
      _safeNotifyListeners();
    }

    if (!_disposed) {
      _refreshDecisions();
    }
  }

  Future<void> pickAndAddFiles() async {
    if (_isBusy || _disposed) return;
    final paths = await _pickFiles(
      allowedExtensions: AppConstants.supportedTranscodeInputExtensions,
    );
    if (_disposed || _isBusy || paths.isEmpty) return;
    await addFiles(
      paths,
      replace: _coordinator.singleFileAddMode == FileAddMode.replace,
    );
  }

  Future<({bool cancelled, int foundCount})> pickAndScanDirectory() async {
    if (_isBusy || _disposed) return (cancelled: true, foundCount: 0);
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();
    try {
      final dirPath = await _pickDirectory();
      if (dirPath == null || _disposed) {
        return (cancelled: true, foundCount: 0);
      }
      await refreshBinaryStatus();
      if (_disposed || _probeService == null) {
        return (cancelled: true, foundCount: 0);
      }
      final files = await _scanDirectory(
        dirPath,
        allowedExtensions: AppConstants.supportedTranscodeInputExtensions,
      );
      if (_disposed) return (cancelled: true, foundCount: 0);
      if (files.isEmpty) {
        return (cancelled: false, foundCount: 0);
      }
      await _ingestPaths(
        files,
        replace: _coordinator.directoryAddMode == FileAddMode.replace,
      );
      return (cancelled: false, foundCount: files.length);
    } finally {
      _isBusy = false;
      _progress = 0.0;
      _safeNotifyListeners();
    }
  }

  Future<void> pickOutputDirectory() async {
    if (_isBusy || _disposed) return;
    final path = await _pickDirectory();
    if (_disposed || path == null) return;
    setOutputDirectory(path);
  }

  TranscodeTaskQueue? _activeQueue;
  bool _cancelRequested = false;
  bool _disposed = false;
  int _binaryRefreshGeneration = 0;

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _handleCoordinatorFileRenamed(String oldPath, String newPath) {
    if (_disposed) return;
    final oldKey = _pathKey(oldPath);
    final index = _items.indexWhere(
      (item) => _pathKey(item.inputPath) == oldKey,
    );
    if (index < 0) return;
    final current = _items[index];
    if (current.status == TranscodeItemStatus.running) {
      return;
    }
    final newKey = _pathKey(newPath);
    if (oldKey != newKey &&
        _items.any((item) => _pathKey(item.inputPath) == newKey)) {
      if (current.status == TranscodeItemStatus.queued) {
        return;
      }
      _items.removeAt(index);
      _refreshDecisions();
      return;
    }
    final oldProbe = current.probeInfo;
    final updatedProbe = oldProbe == null
        ? null
        : AudioProbeInfo(
            path: newPath,
            extension: p.extension(newPath),
            codecName: oldProbe.codecName,
            kind: oldProbe.kind,
            sampleFormat: oldProbe.sampleFormat,
            sampleRate: oldProbe.sampleRate,
            bitDepth: oldProbe.bitDepth,
            bitRate: oldProbe.bitRate,
            durationSeconds: oldProbe.durationSeconds,
          );
    if (current.status == TranscodeItemStatus.queued) {
      current.updateQueuedInput(newPath, updatedProbe: updatedProbe);
      _safeNotifyListeners();
      return;
    }
    _items[index] = TranscodeItem(
      inputPath: newPath,
      probeInfo: updatedProbe,
      decision: current.decision,
      plannedOutputPath: current.plannedOutputPath,
      tempOutputPath: current.tempOutputPath,
      actualOutputPath: current.actualOutputPath,
      status: current.status,
      progress: current.progress,
      message: current.message,
    );
    _refreshDecisions();
  }

  @override
  void dispose() {
    _disposed = true;
    _coordinator.removeListener(_coordinatorListener);
    _activeQueue?.cancel();
    super.dispose();
  }
}
