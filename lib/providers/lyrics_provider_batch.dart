part of 'lyrics_provider.dart';

/// 批量获取歌词的执行结果统计。
@immutable
class LyricBatchSummary {
  const LyricBatchSummary({
    required this.saved,
    required this.skipped,
    required this.notFound,
    required this.failed,
    this.cancelled = false,
  });

  final int saved;
  final int skipped;
  final int notFound;
  final int failed;
  final bool cancelled;
}

/// 批量内嵌 ↔ 外挂歌词互转统计。
@immutable
class LyricTransferSummary {
  const LyricTransferSummary({
    required this.transferred,
    required this.skipped,
    required this.failed,
    this.cancelled = false,
  });

  final int transferred;
  final int skipped;
  final int failed;
  final bool cancelled;
}

/// 批量获取、载体互转与单曲歌词落盘编排。
extension LyricsProviderBatchOps on LyricsProvider {
  static final RegExp _instrumentalTitlePattern = RegExp(
    r'(?:[\(\[（【]\s*(?:instrumental|off[\s-]?vocal|inst\.?|karaoke|伴奏|纯音乐|无人声)\s*[\)\]）】]'
    r'|(?:\s+-\s+|\s+)(?:instrumental|off[\s-]?vocal|inst\.?|伴奏|纯音乐)$)',
    caseSensitive: false,
  );

  _LyricOperationConfig get _snapshotConfig => _LyricOperationConfig(
    saveTarget: _saveTarget,
    sidecarDirectory: _sidecarDirectory,
    outputFormat: _outputFormat,
    formatOptions: formatOptions,
    conflictPolicy: _conflictPolicy,
    skipInstrumental: _skipInstrumental,
    enabledSources: List<LyricSourceId>.unmodifiable(_enabledSources),
  );

  Future<bool> _runBatchTask({
    required List<String> targetPaths,
    required int concurrency,
    required Future<LyricItemStatus> Function(String filePath) processItem,
    required void Function(LyricItemStatus outcome) onOutcome,
  }) async {
    assert(concurrency >= 1);
    _rescanGeneration++;
    _isBusy = true;
    _isCancellableTask = true;
    _cancelRequested = false;
    _progress = 0.0;
    _trackingBatchPaths = true;
    _activeBatchPathRemap.clear();
    _safeNotifyListeners();

    var completed = 0;
    var wasCancelled = false;
    final total = targetPaths.length;

    Future<void> runOne(String filePath) async {
      final outcome = await processItem(filePath);
      if (_disposed) return;
      onOutcome(outcome);
      if (outcome != LyricItemStatus.idle) {
        completed++;
        _progress = completed / total;
      }
      _safeNotifyListeners();
    }

    try {
      for (var offset = 0; offset < total; offset += concurrency) {
        if (_disposed || _cancelRequested) {
          wasCancelled = _cancelRequested;
          break;
        }
        if (concurrency == 1) {
          await runOne(targetPaths[offset]);
        } else {
          final end = (offset + concurrency).clamp(0, total);
          await Future.wait(targetPaths.sublist(offset, end).map(runOne));
        }
        if (_cancelRequested) {
          wasCancelled = true;
          break;
        }
      }
    } finally {
      _trackingBatchPaths = false;
      _activeBatchPathRemap.clear();
      _isCancellableTask = false;
      _cancelRequested = false;
      _progress = 0.0;
      _finishBusy();
      _safeNotifyListeners();
    }
    return wasCancelled;
  }

  LyricItemStatus _markSkipped(int index, LyricTaskItem item) {
    _items[index] = item.copyWith(
      status: LyricItemStatus.skipped,
      clearErrorMessage: true,
    );
    return LyricItemStatus.skipped;
  }

  LyricItemStatus _recordItemError(
    String filePath,
    Object error,
    String action,
  ) {
    debugPrint('Error $action lyrics for $filePath: $error');
    if (!_disposed) {
      final currentIndex = _indexOfPath(_resolveTrackedPath(filePath));
      if (currentIndex >= 0) {
        _items[currentIndex] = _items[currentIndex].copyWith(
          status: LyricItemStatus.error,
          errorMessage: '$error',
        );
      }
    }
    return LyricItemStatus.error;
  }

  static LyricOutputFormat _outputFormatFor(LyricFormat format) =>
      format == LyricFormat.ttml
      ? LyricOutputFormat.ttml
      : LyricOutputFormat.verbatimLrc;

  void _recordTransferSaved(
    String filePath,
    String lyricsText, {
    String? sidecarPath,
  }) {
    final afterIndex = _indexOfPath(_resolveTrackedPath(filePath));
    if (afterIndex < 0) return;
    final latest = _items[afterIndex];
    final classified = LyricParser.classifySyncType(lyricsText);
    final sync = classified == LyricSyncType.none
        ? LyricSyncType.plain
        : classified;
    _items[afterIndex] = latest.copyWith(
      hasEmbeddedLyric: true,
      localSyncType: sync,
      sidecarPath: sidecarPath ?? latest.sidecarPath,
      existingLyricsText: lyricsText,
      hasDecodingWarning: false,
      status: LyricItemStatus.saved,
      clearErrorMessage: true,
    );
  }

  Future<LyricBatchSummary> startBatchFetch() async {
    if (!canStart || _disposed) {
      return const LyricBatchSummary(
        saved: 0,
        skipped: 0,
        notFound: 0,
        failed: 0,
      );
    }

    // Snapshot user settings at batch start so mid-run settings edits cannot
    // mix search preferences, formatting options, or save targets.
    final batchConfig = _snapshotConfig;
    final targetPaths = [for (final item in _items) item.filePath];

    var saved = 0;
    var skipped = 0;
    var notFound = 0;
    var failed = 0;
    final wasCancelled = await _runBatchTask(
      targetPaths: targetPaths,
      concurrency: AppConstants.lyricBatchConcurrency,
      processItem: (filePath) => _processSingleItem(filePath, batchConfig),
      onOutcome: (outcome) {
        switch (outcome) {
          case LyricItemStatus.saved:
            saved++;
          case LyricItemStatus.skipped:
            skipped++;
          case LyricItemStatus.notFound:
            notFound++;
          case LyricItemStatus.error:
            failed++;
          case LyricItemStatus.idle ||
              LyricItemStatus.scanning ||
              LyricItemStatus.searching:
            break;
        }
      },
    );

    return LyricBatchSummary(
      saved: saved,
      skipped: skipped,
      notFound: notFound,
      failed: failed,
      cancelled: wasCancelled,
    );
  }

  Future<LyricItemStatus> _processSingleItem(
    String filePath,
    _LyricOperationConfig config,
  ) async {
    if (_disposed || _cancelRequested) return LyricItemStatus.idle;
    final resolvedPath = _resolveTrackedPath(filePath);
    final index = _indexOfPath(resolvedPath);
    if (index < 0 || _disposed) return LyricItemStatus.skipped;
    final item = _items[index];
    if (_shouldSkip(item, config.conflictPolicy) ||
        (config.skipInstrumental &&
            _isLikelyInstrumentalTitle(item.displayTitle))) {
      return _markSkipped(index, item);
    }

    _items[index] = item.copyWith(
      status: LyricItemStatus.searching,
      clearErrorMessage: true,
    );
    _safeNotifyListeners();

    try {
      final query = LyricSearchQuery(
        title: item.displayTitle,
        artists: item.artists,
        album: item.album,
        durationMs: item.durationMs,
      );
      final match = await _repository.fetchBestMatch(
        query,
        enabledSources: config.enabledSources,
        preferVerbatim: config.outputFormat != LyricOutputFormat.lineLrc,
      );
      if (_disposed) return LyricItemStatus.idle;
      if (_cancelRequested) {
        final currentIndex = _indexOfPath(_resolveTrackedPath(filePath));
        if (currentIndex >= 0 &&
            _items[currentIndex].status == LyricItemStatus.searching) {
          _items[currentIndex] = _items[currentIndex].copyWith(
            status: LyricItemStatus.idle,
          );
        }
        return LyricItemStatus.idle;
      }
      if (match == null || match.document == null || match.document!.isEmpty) {
        final currentIndex = _indexOfPath(_resolveTrackedPath(filePath));
        if (currentIndex >= 0) {
          _items[currentIndex] = _items[currentIndex].copyWith(
            status: LyricItemStatus.notFound,
            clearMatchedSource: true,
            clearMatchedScore: true,
            clearFetchedDocument: true,
          );
        }
        return LyricItemStatus.notFound;
      }
      if (config.skipInstrumental &&
          match.document!.isInstrumentalPlaceholder) {
        final currentIndex = _indexOfPath(_resolveTrackedPath(filePath));
        if (currentIndex >= 0) {
          _items[currentIndex] = _items[currentIndex].copyWith(
            status: LyricItemStatus.skipped,
            clearMatchedSource: true,
            clearMatchedScore: true,
            clearFetchedDocument: true,
            clearErrorMessage: true,
          );
        }
        return LyricItemStatus.skipped;
      }

      final wrote = await _writeAndRecord(
        _resolveTrackedPath(filePath),
        match.document!,
        config: config,
        sourceId: match.candidate.sourceId,
        score: match.score,
      );
      return wrote ? LyricItemStatus.saved : LyricItemStatus.skipped;
    } catch (error) {
      return _recordItemError(filePath, error, 'fetching');
    }
  }

  static bool _isLikelyInstrumentalTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;
    return _instrumentalTitlePattern.hasMatch(trimmed);
  }

  bool _shouldSkip(LyricTaskItem item, LyricConflictPolicy policy) {
    return switch (policy) {
      LyricConflictPolicy.skipVerbatim =>
        item.localSyncType == LyricSyncType.verbatim,
      LyricConflictPolicy.skipExisting =>
        item.localSyncType != LyricSyncType.none,
      LyricConflictPolicy.overwrite => false,
    };
  }

  Future<bool> applyDocumentToItem(
    String filePath,
    LyricDocument document, {
    LyricSourceId? sourceId,
    double? score,
  }) async {
    if (_isBusy || _disposed) return false;
    if (_indexOfPath(filePath) < 0) return false;

    final config = _snapshotConfig;
    _rescanGeneration++;
    _isBusy = true;
    _safeNotifyListeners();
    try {
      return await _writeAndRecord(
        filePath,
        document,
        config: config,
        sourceId: sourceId,
        score: score,
      );
    } finally {
      _finishBusy();
      _safeNotifyListeners();
    }
  }

  /// 将离线编辑或导入后的歌词文本写回指定载体（不触发联网，保留用户编辑原文）。
  Future<bool> saveRawLyricsToItem(
    String filePath,
    String text, {
    LyricSaveTarget? saveTarget,
    LyricOutputFormat? outputFormat,
  }) async {
    if (_isBusy || _disposed) return false;
    if (text.trim().isEmpty) return false;
    final initialIndex = _indexOfPath(filePath);
    if (initialIndex < 0) return false;
    final resolvedPath = _items[initialIndex].filePath;

    final target = saveTarget ?? _saveTarget;
    final sidecarDir = _sidecarDirectory;
    final isTtmlContent = LyricParser.detectFormat(text) == LyricFormat.ttml;
    final formatForExtension =
        outputFormat ??
        (isTtmlContent
            ? LyricOutputFormat.ttml
            : (_outputFormat == LyricOutputFormat.ttml
                  ? LyricOutputFormat.verbatimLrc
                  : _outputFormat));

    _rescanGeneration++;
    _isBusy = true;
    _safeNotifyListeners();
    try {
      return await _persistAndUpdateItem(
        filePath: resolvedPath,
        formattedText: text,
        saveTarget: target,
        outputFormat: formatForExtension,
        sidecarDirectory: sidecarDir,
        fallbackSyncType: LyricSyncType.plain,
        clearMatchFields: true,
      );
    } finally {
      _finishBusy();
      _safeNotifyListeners();
    }
  }

  /// 批量将已有内嵌歌词提取为同目录外挂文件，或将已有外挂文件写入音频内嵌标签。
  Future<LyricTransferSummary> batchTransferLyrics(
    LyricTransferDirection direction,
  ) async {
    if (!canStart || _disposed) {
      return const LyricTransferSummary(transferred: 0, skipped: 0, failed: 0);
    }

    final policy = _conflictPolicy;
    final sidecarDir = _sidecarDirectory;
    final formatOptions = LyricFormatOptions(
      outputFormat: LyricOutputFormat.verbatimLrc,
      translationLayout: _translationLayout,
      trackOrder: _trackOrder,
      includeMetadataHeaders: _includeMetadataHeaders,
    );
    final targetPaths = [for (final item in _items) item.filePath];

    var transferred = 0;
    var skipped = 0;
    var failed = 0;
    final wasCancelled = await _runBatchTask(
      targetPaths: targetPaths,
      concurrency: 1,
      processItem: (filePath) => _transferSingleItem(
        filePath,
        direction,
        policy,
        sidecarDir,
        formatOptions,
      ),
      onOutcome: (outcome) {
        switch (outcome) {
          case LyricItemStatus.saved:
            transferred++;
          case LyricItemStatus.skipped:
            skipped++;
          case LyricItemStatus.error:
            failed++;
          case LyricItemStatus.idle ||
              LyricItemStatus.scanning ||
              LyricItemStatus.searching ||
              LyricItemStatus.notFound:
            break;
        }
      },
    );

    return LyricTransferSummary(
      transferred: transferred,
      skipped: skipped,
      failed: failed,
      cancelled: wasCancelled,
    );
  }

  Future<LyricItemStatus> _transferSingleItem(
    String filePath,
    LyricTransferDirection direction,
    LyricConflictPolicy policy,
    String? sidecarDirectory,
    LyricFormatOptions sidecarFormatOptions,
  ) async {
    final resolvedPath = _resolveTrackedPath(filePath);
    final index = _indexOfPath(resolvedPath);
    if (index < 0 || _disposed) return LyricItemStatus.skipped;

    try {
      if (_disposed || _cancelRequested) return LyricItemStatus.idle;
      final inspection = await _ioService.inspectLocalLyrics(
        resolvedPath,
        sidecarDirectory: sidecarDirectory,
      );
      if (_disposed || _cancelRequested) return LyricItemStatus.idle;
      final currentPath = _resolveTrackedPath(filePath);
      final currentIndex = _indexOfPath(currentPath);
      if (currentIndex < 0) return LyricItemStatus.skipped;
      final current = _items[currentIndex];

      if (direction == LyricTransferDirection.embeddedToSidecar) {
        final embedded = inspection.embeddedText;
        if (embedded == null || embedded.trim().isEmpty) {
          return _markSkipped(currentIndex, current);
        }
        if (_shouldSkipTargetText(inspection.sidecarText, policy)) {
          return _markSkipped(currentIndex, current);
        }
        final detectedFormat = LyricParser.detectFormat(embedded);
        final sidecarFormat = _outputFormatFor(detectedFormat);
        var sidecarPayload = embedded;
        if (detectedFormat == LyricFormat.yrc ||
            detectedFormat == LyricFormat.qrc ||
            detectedFormat == LyricFormat.krc ||
            detectedFormat == LyricFormat.lrcx) {
          final parsed = LyricParser.parse(
            embedded,
            formatHint: detectedFormat,
          );
          if (parsed.isNotEmpty) {
            sidecarPayload = LyricFormatter.format(
              parsed,
              options: sidecarFormatOptions,
            );
          }
        }
        final writtenSidecar = await _coordinator.withFileLock(
          currentPath,
          () => _ioService.writeLyrics(
            audioFilePath: currentPath,
            formattedText: sidecarPayload,
            saveTarget: LyricSaveTarget.sidecar,
            outputFormat: sidecarFormat,
            sidecarDirectory: sidecarDirectory,
          ),
        );
        if (_disposed) return LyricItemStatus.idle;
        _recordTransferSaved(filePath, embedded, sidecarPath: writtenSidecar);
        return LyricItemStatus.saved;
      } else {
        final sidecar = inspection.sidecarText;
        if (sidecar == null || sidecar.trim().isEmpty) {
          return _markSkipped(currentIndex, current);
        }
        if (inspection.hasDecodingWarning) {
          _items[currentIndex] = current.copyWith(
            hasDecodingWarning: true,
            status: LyricItemStatus.error,
            errorMessage: AppConstants.errorLyricDecodingWarning,
          );
          return LyricItemStatus.error;
        }
        if (_shouldSkipTargetText(inspection.embeddedText, policy)) {
          return _markSkipped(currentIndex, current);
        }
        await _coordinator.withFileLock(
          currentPath,
          () => _ioService.writeLyrics(
            audioFilePath: currentPath,
            formattedText: sidecar,
            saveTarget: LyricSaveTarget.embedded,
            outputFormat: _outputFormatFor(LyricParser.detectFormat(sidecar)),
          ),
        );
        _coordinator.notifyLyricsChanged(
          filePath: currentPath,
          embeddedLyrics: sidecar,
        );
        if (_disposed) return LyricItemStatus.idle;
        _recordTransferSaved(filePath, sidecar);
        return LyricItemStatus.saved;
      }
    } catch (error) {
      return _recordItemError(filePath, error, 'transferring');
    }
  }

  static bool _shouldSkipTargetText(
    String? existingTargetText,
    LyricConflictPolicy policy,
  ) {
    if (existingTargetText == null || existingTargetText.trim().isEmpty) {
      return false;
    }
    return switch (policy) {
      LyricConflictPolicy.overwrite => false,
      LyricConflictPolicy.skipExisting => true,
      LyricConflictPolicy.skipVerbatim =>
        LyricParser.classifySyncType(existingTargetText) ==
            LyricSyncType.verbatim,
    };
  }

  Future<bool> _writeAndRecord(
    String filePath,
    LyricDocument document, {
    required _LyricOperationConfig config,
    LyricSourceId? sourceId,
    double? score,
  }) async {
    final resolvedPath = _resolveTrackedPath(filePath);
    final initialIndex = _indexOfPath(resolvedPath);
    if (initialIndex < 0 || _disposed) return false;
    final item = _items[initialIndex];
    final enriched = _enrichDocumentMetadata(
      document,
      item: item,
      sourceId: sourceId,
    );
    final formatted = LyricFormatter.format(
      enriched,
      options: config.formatOptions,
    );
    return _persistAndUpdateItem(
      filePath: item.filePath,
      formattedText: formatted,
      saveTarget: config.saveTarget,
      outputFormat: config.outputFormat,
      sidecarDirectory: config.sidecarDirectory,
      fallbackSyncType: document.syncType,
      matchedSource: sourceId,
      matchedScore: score,
      fetchedDocument: document,
    );
  }

  Future<bool> _persistAndUpdateItem({
    required String filePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    required String? sidecarDirectory,
    required LyricSyncType fallbackSyncType,
    LyricSourceId? matchedSource,
    double? matchedScore,
    LyricDocument? fetchedDocument,
    bool clearMatchFields = false,
  }) async {
    LyricSyncType resolveSyncType() {
      final classified = LyricParser.classifySyncType(formattedText);
      return classified == LyricSyncType.none ? fallbackSyncType : classified;
    }

    String? writtenSidecar;
    try {
      writtenSidecar = await _coordinator.withFileLock(
        filePath,
        () => _ioService.writeLyrics(
          audioFilePath: filePath,
          formattedText: formattedText,
          saveTarget: saveTarget,
          outputFormat: outputFormat,
          sidecarDirectory: sidecarDirectory,
        ),
      );
    } on LyricPartialSaveException catch (partial) {
      if (partial.embeddedSaved && !_disposed) {
        final idx = _indexOfPath(filePath);
        if (idx >= 0) {
          _coordinator.notifyLyricsChanged(
            filePath: filePath,
            embeddedLyrics: formattedText,
          );
          _items[idx] = _items[idx].copyWith(
            localSyncType: resolveSyncType(),
            hasEmbeddedLyric: true,
            existingLyricsText: formattedText,
            hasDecodingWarning: false,
          );
        }
      }
      rethrow;
    }
    if (_disposed) return false;
    final idx = _indexOfPath(filePath);
    if (idx < 0) return false;
    final current = _items[idx];
    final writesEmbedded =
        saveTarget == LyricSaveTarget.embedded ||
        saveTarget == LyricSaveTarget.both;
    if (writesEmbedded) {
      _coordinator.notifyLyricsChanged(
        filePath: filePath,
        embeddedLyrics: formattedText,
      );
    }
    _items[idx] = current.copyWith(
      localSyncType: resolveSyncType(),
      hasEmbeddedLyric: current.hasEmbeddedLyric || writesEmbedded,
      sidecarPath: writtenSidecar ?? current.sidecarPath,
      existingLyricsText: formattedText,
      hasDecodingWarning: false,
      status: LyricItemStatus.saved,
      matchedSource: matchedSource,
      matchedScore: matchedScore,
      fetchedDocument: fetchedDocument,
      clearMatchedSource: clearMatchFields,
      clearMatchedScore: clearMatchFields,
      clearFetchedDocument: clearMatchFields,
      clearErrorMessage: true,
    );
    return true;
  }
}

@immutable
class _LyricOperationConfig {
  const _LyricOperationConfig({
    required this.saveTarget,
    required this.sidecarDirectory,
    required this.outputFormat,
    required this.formatOptions,
    required this.conflictPolicy,
    required this.skipInstrumental,
    required this.enabledSources,
  });

  final LyricSaveTarget saveTarget;
  final String? sidecarDirectory;
  final LyricOutputFormat outputFormat;
  final LyricFormatOptions formatOptions;
  final LyricConflictPolicy conflictPolicy;
  final bool skipInstrumental;
  final List<LyricSourceId> enabledSources;
}
