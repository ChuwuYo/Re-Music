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
    refreshBinaryStatus();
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
    notifyListeners();
  }

  void setSortCriteria(String criteria) {
    if (_sortCriteria == criteria) return;
    _sortCriteria = criteria;
    notifyListeners();
  }

  void setSortAscending(bool ascending) {
    if (_sortAscending == ascending) return;
    _sortAscending = ascending;
    notifyListeners();
  }

  void refreshBinaryStatus() {
    if (_disposed) return;
    final resolution = _binaryService.resolveDetailed(
      customFfmpegPath: _customFfmpegPath,
      customFfprobePath: _customFfprobePath,
    );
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
    _binaryError = switch (resolution.errorKind) {
      null => null,
      FfmpegBinaryErrorKind.missing => AppConstants.transcodeSkipBinaryMissing,
      FfmpegBinaryErrorKind.customFfmpegInvalid =>
        AppConstants.transcodeCustomFfmpegInvalid,
      FfmpegBinaryErrorKind.customFfprobeInvalid =>
        AppConstants.transcodeCustomFfprobeInvalid,
    };
    if (!_isBusy && _items.isNotEmpty) {
      _refreshDecisions(reevaluateCompleted: true);
      return;
    }
    _safeNotifyListeners();
  }

  static String? _normalizeOptionalPath(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void setCustomBinaryPaths({String? ffmpegPath, String? ffprobePath}) {
    if (_isBusy || _disposed) return;
    final nextFfmpeg = _normalizeOptionalPath(ffmpegPath);
    final nextFfprobe = _normalizeOptionalPath(ffprobePath);
    if (nextFfmpeg == _customFfmpegPath && nextFfprobe == _customFfprobePath) {
      return;
    }
    _customFfmpegPath = nextFfmpeg;
    _customFfprobePath = nextFfprobe;
    refreshBinaryStatus();
  }

  void resetCustomBinaryPaths() {
    if (_isBusy || _disposed) return;
    setCustomBinaryPaths(ffmpegPath: null, ffprobePath: null);
  }

  Future<CustomBinaryPickResult> pickAndSetCustomFfmpeg() async {
    if (_isBusy || _isValidatingBinary || _disposed) {
      return CustomBinaryPickResult.cancelled;
    }
    _isValidatingBinary = true;
    _safeNotifyListeners();
    var applied = false;
    try {
      final selected = _normalizeOptionalPath(await _pickExecutableFile());
      if (_disposed || selected == null) {
        return CustomBinaryPickResult.cancelled;
      }
      final valid = await _binaryService.validateBinary(
        selected,
        expectedTool: AppConstants.ffmpegBaseName,
      );
      if (_disposed) return CustomBinaryPickResult.cancelled;
      if (!valid) return CustomBinaryPickResult.invalidBinary;
      _customFfmpegPath = selected;
      applied = true;
      return CustomBinaryPickResult.applied;
    } finally {
      _isValidatingBinary = false;
      if (applied) {
        refreshBinaryStatus();
      } else {
        _safeNotifyListeners();
      }
    }
  }

  Future<CustomBinaryPickResult> pickAndSetCustomFfprobe() async {
    if (_isBusy || _isValidatingBinary || _disposed) {
      return CustomBinaryPickResult.cancelled;
    }
    _isValidatingBinary = true;
    _safeNotifyListeners();
    var applied = false;
    try {
      final selected = _normalizeOptionalPath(await _pickExecutableFile());
      if (_disposed || selected == null) {
        return CustomBinaryPickResult.cancelled;
      }
      final valid = await _binaryService.validateBinary(
        selected,
        expectedTool: AppConstants.ffprobeBaseName,
      );
      if (_disposed) return CustomBinaryPickResult.cancelled;
      if (!valid) return CustomBinaryPickResult.invalidBinary;
      _customFfprobePath = selected;
      applied = true;
      return CustomBinaryPickResult.applied;
    } finally {
      _isValidatingBinary = false;
      if (applied) {
        refreshBinaryStatus();
      } else {
        _safeNotifyListeners();
      }
    }
  }

  Future<CustomBinaryPickResult> pickAndSetCustomBinaryFolder() async {
    if (_isBusy || _isValidatingBinary || _disposed) {
      return CustomBinaryPickResult.cancelled;
    }
    _isValidatingBinary = true;
    _safeNotifyListeners();
    var applied = false;
    try {
      final selectedDir = _normalizeOptionalPath(await _pickDirectory());
      if (_disposed || selectedDir == null) {
        return CustomBinaryPickResult.cancelled;
      }
      final matched = _binaryService.matchBinariesInDirectory(selectedDir);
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
      applied = true;
      return CustomBinaryPickResult.applied;
    } finally {
      _isValidatingBinary = false;
      if (applied) {
        refreshBinaryStatus();
      } else {
        _safeNotifyListeners();
      }
    }
  }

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
    notifyListeners();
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
    notifyListeners();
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
    notifyListeners();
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
    refreshBinaryStatus();
    if (_probeService == null) {
      _safeNotifyListeners();
      return;
    }

    _isBusy = true;
    _progress = 0.0;
    notifyListeners();

    try {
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
    notifyListeners();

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
    final dirPath = await _pickDirectory();
    if (dirPath == null || _disposed || _isBusy) {
      return (cancelled: true, foundCount: 0);
    }
    refreshBinaryStatus();
    if (_probeService == null) {
      _safeNotifyListeners();
      return (cancelled: true, foundCount: 0);
    }
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();
    try {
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

  bool get canCancel => _isBusy && _activeQueue != null && !_cancelRequested;
  bool get isCancelling => _cancelRequested;

  void cancelTranscode() {
    if (!canCancel || _disposed) return;
    _cancelRequested = true;
    _activeQueue?.cancel();
    _safeNotifyListeners();
  }

  Future<TranscodeBatchSummary> startTranscoding() async {
    if (_isBusy || _disposed) {
      return const TranscodeBatchSummary(succeeded: 0, failed: 0);
    }

    refreshBinaryStatus();
    if (_binaryPaths == null || _probeService == null) {
      return const TranscodeBatchSummary(succeeded: 0, failed: 0);
    }

    if (isOutputDirectoryMissing) {
      _refreshDecisions();
      return const TranscodeBatchSummary(
        succeeded: 0,
        failed: 0,
        outputDirectoryMissing: true,
      );
    }

    final runnable = _items
        .where((item) => item.canRun)
        .toList(growable: false);
    if (runnable.isEmpty) {
      return const TranscodeBatchSummary(succeeded: 0, failed: 0);
    }

    TranscodeTaskQueue.resetTranscodeErrorLog();

    final queue = TranscodeTaskQueue(
      ffmpegExecutablePath: _binaryPaths!.ffmpegPath,
      probeService: _probeService!,
      commandBuilder: _commandBuilder,
      coordinator: _coordinator,
    );
    _activeQueue = queue;
    _cancelRequested = false;
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();
    final notifiedReplacements = <TranscodeItem>{};
    final requestSnapshot = currentRequest;
    try {
      final results = await queue.run(
        items: _items,
        request: requestSnapshot,
        onItemUpdated: (item) {
          _progress = _calculateExecutionProgress(runnable);
          if (requestSnapshot.outputMode ==
                  TranscodeOutputMode.replaceOriginal &&
              item.status == TranscodeItemStatus.success &&
              item.actualOutputPath != null &&
              notifiedReplacements.add(item)) {
            _coordinator.notifyFileReplaced(
              item.inputPath,
              item.actualOutputPath!,
            );
          }
          _safeNotifyListeners();
        },
      );

      _progress = queue.isCancelled ? 0.0 : 1.0;
      final succeeded = results.where((result) => result.isSuccess).length;
      final failed = results
          .where((result) => result.status == TranscodeItemStatus.error)
          .length;
      return TranscodeBatchSummary(
        succeeded: succeeded,
        failed: failed,
        cancelled: queue.isCancelled,
      );
    } finally {
      _activeQueue = null;
      _cancelRequested = false;
      _isBusy = false;
      _safeNotifyListeners();
    }
  }

  Future<void> _probeAndDecide(TranscodeItem item) async {
    try {
      final probeInfo = await _probeService!.probeFile(item.inputPath);
      item.probeInfo = probeInfo;
      _applyDecision(item);
    } catch (error) {
      debugPrint('Error probing ${item.inputPath}: $error');
      item.status = TranscodeItemStatus.error;
      item.message = '$error';
    }
  }

  void _refreshDecisions({bool reevaluateCompleted = false}) {
    final reservedOutputPaths = _buildReservedOutputPaths(
      includeCompleted: !reevaluateCompleted,
    );
    for (final item in _items) {
      if (item.probeInfo == null) continue;
      if (item.status == TranscodeItemStatus.running ||
          item.status == TranscodeItemStatus.queued) {
        continue;
      }
      if (item.status == TranscodeItemStatus.success) {
        if (!reevaluateCompleted) continue;
        final replacedOnDisk =
            item.actualOutputPath != null &&
            _pathKey(item.actualOutputPath!) != _pathKey(item.inputPath) &&
            !_fileExists(item.inputPath);
        if (replacedOnDisk) continue;
        item.actualOutputPath = null;
      }
      _applyDecision(item, reservedOutputPaths: reservedOutputPaths);
    }
    notifyListeners();
  }

  void _applyDecision(TranscodeItem item, {Set<String>? reservedOutputPaths}) {
    final probeInfo = item.probeInfo;
    if (probeInfo == null) return;

    final decision = _ruleEngine.evaluate(
      probeInfo: probeInfo,
      request: currentRequest,
    );
    item.decision = decision;
    if (isOutputDirectoryMissing) {
      item.plannedOutputPath = null;
      item.tempOutputPath = null;
      item.progress = 0.0;
      item.status = TranscodeItemStatus.skipped;
      item.message = AppConstants.transcodeSkipOutputDirectoryMissing;
      return;
    }
    if (decision.shouldTranscode && _binaryPaths != null) {
      final plan = _commandBuilder.build(
        probeInfo: probeInfo,
        decision: decision,
        request: currentRequest,
        reservedOutputPaths: reservedOutputPaths,
      );
      item.plannedOutputPath = plan.finalOutputPath;
      item.tempOutputPath = plan.commandOutputPath;
      item.status = TranscodeItemStatus.ready;
      item.message = null;
      item.progress = 0.0;
      return;
    }

    item.plannedOutputPath = null;
    item.tempOutputPath = null;
    item.progress = 0.0;
    item.status = decision.shouldTranscode
        ? TranscodeItemStatus.ready
        : TranscodeItemStatus.skipped;
    item.message = decision.skipReasonKey ?? binaryError;
  }

  Set<String> _buildReservedOutputPaths({bool includeCompleted = true}) {
    final reserved = <String>{};
    for (final item in _items) {
      if (item.status == TranscodeItemStatus.running ||
          item.status == TranscodeItemStatus.queued ||
          (includeCompleted && item.status == TranscodeItemStatus.success)) {
        final planned = item.plannedOutputPath;
        final temp = item.tempOutputPath;
        if (planned != null && planned.isNotEmpty) {
          reserved.add(TranscodeCommandBuilder.normalizePath(planned));
        }
        if (temp != null && temp.isNotEmpty) {
          reserved.add(TranscodeCommandBuilder.normalizePath(temp));
        }
      }
    }
    return reserved;
  }

  void _sortItems(List<TranscodeItem> list) {
    list.sort((a, b) {
      final cmp = switch (_sortCriteria) {
        'format' => (a.probeInfo?.kind.index ?? 99).compareTo(
          b.probeInfo?.kind.index ?? 99,
        ),
        'sampleRate' => (a.probeInfo?.sampleRate ?? 0).compareTo(
          b.probeInfo?.sampleRate ?? 0,
        ),
        'status' => a.status.index.compareTo(b.status.index),
        _ => a.fileName.compareTo(b.fileName),
      };
      return _sortAscending ? cmp : -cmp;
    });
  }

  double _calculateExecutionProgress(List<TranscodeItem> runnable) {
    if (runnable.isEmpty) return 0.0;
    var total = 0.0;
    for (final item in runnable) {
      if (item.status == TranscodeItemStatus.success ||
          item.status == TranscodeItemStatus.error) {
        total += 1.0;
        continue;
      }
      if (item.status == TranscodeItemStatus.running) {
        total += item.progress ?? 0.0;
      }
    }
    return total / runnable.length;
  }
}
