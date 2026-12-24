part of 'transcode_provider.dart';

extension TranscodeProviderExecution on TranscodeProvider {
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

    _isBusy = true;
    _progress = 0.0;
    _cancelRequested = false;
    _safeNotifyListeners();
    try {
      await refreshBinaryStatus();
      if (_disposed || _binaryPaths == null || _probeService == null) {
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
      final notifiedReplacements = <TranscodeItem>{};
      final requestSnapshot = currentRequest;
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
    _safeNotifyListeners();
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
