import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../constants.dart';
import '../models/lyric_document.dart';
import '../models/lyric_task_item.dart';
import '../services/artist_name_service.dart';
import '../services/file_service.dart';
import '../services/file_task_coordinator.dart';
import '../services/lyrics/lyric_formatter.dart';
import '../services/lyrics/lyric_parser.dart';
import '../services/lyrics/lyrics_io_service.dart';
import '../services/lyrics/lyrics_repository.dart';
import '../services/lyrics/lyrics_source.dart';

part 'lyrics_provider_batch.dart';

/// 歌词工作台状态与业务逻辑 Provider。
class LyricsProvider with ChangeNotifier {
  LyricsProvider({
    FileTaskCoordinator? coordinator,
    LyricsRepository? repository,
    LyricsIoService? ioService,
    @visibleForTesting
    Future<List<String>> Function({List<String>? allowedExtensions})? pickFiles,
    @visibleForTesting Future<String?> Function()? pickDirectory,
    @visibleForTesting
    Future<List<String>> Function(
      String path, {
      List<String>? allowedExtensions,
    })?
    scanDirectory,
    @visibleForTesting
    Future<String?> Function({
      required String fileName,
      required String content,
      String? dialogTitle,
      String? initialDirectory,
      List<String>? allowedExtensions,
    })?
    saveTextFile,
  }) : _coordinator = coordinator ?? FileTaskCoordinator(),
       _repository = repository ?? LyricsRepository(),
       _ownsRepository = repository == null,
       _ioService = ioService ?? const LyricsIoService(),
       _pickFiles = pickFiles ?? FileService.pickFiles,
       _pickDirectory = pickDirectory ?? FileService.pickDirectory,
       _scanDirectory = scanDirectory ?? FileService.scanDirectory,
       _saveTextFile = saveTextFile ?? FileService.saveTextFile {
    _coordinatorListener = FileTaskListener(
      onFileRenamed: _handleCoordinatorPathMoved,
      onFileReplaced: _handleCoordinatorPathMoved,
      onMetadataChanged: _handleCoordinatorMetadataChanged,
      onArtistSplitDelimitersChanged:
          _handleCoordinatorArtistSplitDelimitersChanged,
    );
    _coordinator.addListener(_coordinatorListener);
  }

  final FileTaskCoordinator _coordinator;
  late final FileTaskListener _coordinatorListener;
  final LyricsRepository _repository;
  final bool _ownsRepository;
  final LyricsIoService _ioService;
  final Future<List<String>> Function({List<String>? allowedExtensions})
  _pickFiles;
  final Future<String?> Function() _pickDirectory;
  final Future<List<String>> Function(
    String path, {
    List<String>? allowedExtensions,
  })
  _scanDirectory;
  final Future<String?> Function({
    required String fileName,
    required String content,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
  })
  _saveTextFile;

  LyricSaveTarget _saveTarget = AppConstants.defaultLyricSaveTarget;
  String? _sidecarDirectory;
  LyricOutputFormat _outputFormat = AppConstants.defaultLyricOutputFormat;
  LyricTranslationLayout _translationLayout =
      AppConstants.defaultLyricTranslationLayout;
  List<LyricTrackType> _trackOrder = List<LyricTrackType>.from(
    AppConstants.defaultLyricTrackOrder,
  );
  LyricConflictPolicy _conflictPolicy = AppConstants.defaultLyricConflictPolicy;
  bool _includeMetadataHeaders =
      AppConstants.defaultLyricIncludeMetadataHeaders;
  bool _skipInstrumental = AppConstants.defaultLyricSkipInstrumental;
  List<LyricSourceId> _enabledSources = List<LyricSourceId>.from(
    AppConstants.defaultLyricSourceOrder,
  );
  LyricItemFilter _filter = AppConstants.defaultLyricItemFilter;
  String _sortCriteria = AppConstants.defaultLyricSortCriteria;
  bool _sortAscending = AppConstants.defaultSortAscending;

  final List<LyricTaskItem> _items = [];
  List<LyricTaskItem>? _cachedDisplayItems;
  bool _isBusy = false;
  bool _pendingLocalRescan = false;
  bool _isCheckingSources = false;
  bool _isCancellableTask = false;
  bool _cancelRequested = false;
  double _progress = 0.0;
  bool _disposed = false;
  int _rescanGeneration = 0;

  @override
  void notifyListeners() {
    _cachedDisplayItems = null;
    super.notifyListeners();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  String _pathKey(String path) => FileService.canonicalPathKey(path);

  int _indexOfPath(String filePath) {
    final key = _pathKey(filePath);
    return _items.indexWhere((item) => _pathKey(item.filePath) == key);
  }

  LyricSaveTarget get saveTarget => _saveTarget;
  String? get sidecarDirectory => _sidecarDirectory;
  LyricOutputFormat get outputFormat => _outputFormat;
  LyricTranslationLayout get translationLayout => _translationLayout;
  List<LyricTrackType> get trackOrder =>
      List<LyricTrackType>.unmodifiable(_trackOrder);
  LyricConflictPolicy get conflictPolicy => _conflictPolicy;
  bool get includeMetadataHeaders => _includeMetadataHeaders;
  bool get skipInstrumental => _skipInstrumental;
  List<LyricSourceId> get enabledSources =>
      List<LyricSourceId>.unmodifiable(_enabledSources);
  LyricItemFilter get filter => _filter;
  String get sortCriteria => _sortCriteria;
  bool get sortAscending => _sortAscending;

  bool get isBusy => _isBusy;
  bool get isCheckingSources => _isCheckingSources;
  Map<LyricSourceId, LyricSourceDiagnostic> get sourceDiagnostics =>
      _repository.lastDiagnostics;
  bool get canCancel => _isBusy && _isCancellableTask && !_cancelRequested;
  bool get isCancelling => _cancelRequested;
  double get progress => _progress;
  int get totalFilesCount => _items.length;
  List<LyricTaskItem> get items => List<LyricTaskItem>.unmodifiable(_items);

  LyricFormatOptions get formatOptions => LyricFormatOptions(
    outputFormat: _outputFormat,
    translationLayout: _translationLayout,
    trackOrder: _trackOrder,
    includeMetadataHeaders: _includeMetadataHeaders,
  );

  bool get canStart => !_isBusy && _items.isNotEmpty;

  List<LyricTaskItem> get displayItems {
    final cached = _cachedDisplayItems;
    if (cached != null) return cached;
    final filtered = _items.where(_matchesFilter).toList();
    filtered.sort(_compareItems);
    return _cachedDisplayItems = List<LyricTaskItem>.unmodifiable(filtered);
  }

  ListState get listState =>
      AppConstants.resolveListState(_items.length, displayItems.length);

  void setSaveTarget(LyricSaveTarget target) {
    if (_saveTarget == target) return;
    _saveTarget = target;
    notifyListeners();
  }

  void setSidecarDirectory(String? directory) {
    final trimmed = directory?.trim();
    final normalized = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    if (_sidecarDirectory == normalized) return;
    _sidecarDirectory = normalized;
    _rescanGeneration++;
    notifyListeners();
    if (_items.isNotEmpty) {
      if (_isBusy) {
        _pendingLocalRescan = true;
      } else {
        unawaited(refreshLocalLyricsStatus());
      }
    }
  }

  void _finishBusy() {
    _isBusy = false;
    final shouldRescan = _pendingLocalRescan;
    _pendingLocalRescan = false;
    if (shouldRescan && !_disposed && _items.isNotEmpty) {
      unawaited(refreshLocalLyricsStatus());
    }
  }

  /// Re-inspects local lyric carriers after the sidecar directory changes.
  Future<void> refreshLocalLyricsStatus() async {
    if (_disposed || _items.isEmpty || _isBusy) return;
    _pendingLocalRescan = false;
    final generation = ++_rescanGeneration;
    final sidecarDir = _sidecarDirectory;
    final paths = _items.map((item) => item.filePath).toList();
    for (final path in paths) {
      if (_disposed || generation != _rescanGeneration || _isBusy) return;
      final LocalLyricInspection inspection;
      try {
        inspection = await _ioService.inspectLocalLyrics(
          path,
          sidecarDirectory: sidecarDir,
        );
      } catch (_) {
        continue;
      }
      if (_disposed || generation != _rescanGeneration || _isBusy) return;
      final index = _indexOfPath(path);
      if (index < 0) continue;
      final current = _items[index];
      _items[index] = current.copyWith(
        localSyncType: inspection.syncType,
        hasEmbeddedLyric: inspection.hasEmbeddedLyric,
        sidecarPath: inspection.sidecarPath,
        clearSidecarPath: inspection.sidecarPath == null,
        existingLyricsText: inspection.rawText,
        clearExistingLyricsText: inspection.rawText == null,
        hasDecodingWarning: inspection.hasDecodingWarning,
      );
      _safeNotifyListeners();
    }
  }

  void setOutputFormat(LyricOutputFormat format) {
    if (_outputFormat == format) return;
    _outputFormat = format;
    notifyListeners();
  }

  void setTranslationLayout(LyricTranslationLayout layout) {
    if (_translationLayout == layout) return;
    _translationLayout = layout;
    notifyListeners();
  }

  void setTrackOrder(Iterable<LyricTrackType> tracks) {
    final sanitized = AppConstants.sanitizeLyricTrackOrder(tracks);
    if (listEquals(_trackOrder, sanitized)) return;
    _trackOrder = sanitized;
    notifyListeners();
  }

  void toggleTrack(LyricTrackType track) {
    if (track == LyricTrackType.original) return;
    final next = List<LyricTrackType>.from(_trackOrder);
    if (next.contains(track)) {
      next.remove(track);
    } else {
      next.add(track);
    }
    setTrackOrder(next);
  }

  void setConflictPolicy(LyricConflictPolicy policy) {
    if (_conflictPolicy == policy) return;
    _conflictPolicy = policy;
    notifyListeners();
  }

  void setIncludeMetadataHeaders(bool value) {
    if (_includeMetadataHeaders == value) return;
    _includeMetadataHeaders = value;
    notifyListeners();
  }

  void setSkipInstrumental(bool value) {
    if (_skipInstrumental == value) return;
    _skipInstrumental = value;
    notifyListeners();
  }

  /// 请求取消当前进行中的批量匹配或互转任务。
  void cancelBatch() {
    if (!canCancel || _disposed) return;
    _cancelRequested = true;
    _safeNotifyListeners();
  }

  void setEnabledSources(Iterable<LyricSourceId> sources) {
    final sanitized = AppConstants.sanitizeLyricSourceOrder(sources);
    if (listEquals(_enabledSources, sanitized)) return;
    _enabledSources = sanitized;
    notifyListeners();
  }

  /// Probes all registered online sources without persisting runtime state.
  Future<Map<LyricSourceId, LyricSourceDiagnostic>> checkSourcesHealth() async {
    if (_isCheckingSources || _disposed) return sourceDiagnostics;
    _isCheckingSources = true;
    _safeNotifyListeners();
    try {
      return await _repository.checkSourcesHealth();
    } finally {
      _isCheckingSources = false;
      _safeNotifyListeners();
    }
  }

  void toggleSource(LyricSourceId source) {
    final next = List<LyricSourceId>.from(_enabledSources);
    if (next.contains(source)) {
      if (next.length <= 1) return;
      next.remove(source);
    } else {
      next.add(source);
    }
    setEnabledSources(next);
  }

  void moveSource(LyricSourceId source, int delta) {
    final index = _enabledSources.indexOf(source);
    if (index < 0) return;
    final target = index + delta;
    if (target < 0 || target >= _enabledSources.length) return;
    final next = List<LyricSourceId>.from(_enabledSources);
    final item = next.removeAt(index);
    next.insert(target, item);
    setEnabledSources(next);
  }

  void setFilter(LyricItemFilter next) {
    if (_filter == next) return;
    _filter = next;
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

  Future<void> addFiles(
    List<String> paths, {
    bool replace = false,
    List<String>? artistSplitDelimiters,
  }) async {
    if (_isBusy || _disposed || paths.isEmpty) return;
    _rescanGeneration++;
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();
    try {
      await _ingestPaths(
        paths,
        replace: replace,
        artistSplitDelimiters:
            artistSplitDelimiters ?? _coordinator.artistSplitDelimiters,
      );
    } finally {
      _finishBusy();
      _progress = 0.0;
      _safeNotifyListeners();
    }
  }

  Future<void> _ingestPaths(
    List<String> paths, {
    required bool replace,
    required List<String> artistSplitDelimiters,
  }) async {
    final existingKeys = replace
        ? <String>{}
        : _items.map((item) => _pathKey(item.filePath)).toSet();
    final uniqueNewPaths = <String>[];
    for (final path in paths) {
      if (existingKeys.add(_pathKey(path))) {
        uniqueNewPaths.add(path);
      }
    }
    if (replace) {
      _items.clear();
    }
    if (uniqueNewPaths.isEmpty) {
      _safeNotifyListeners();
      return;
    }

    for (final path in uniqueNewPaths) {
      _items.add(
        LyricTaskItem(
          filePath: path,
          fileName: p.basename(path),
          title: p.basenameWithoutExtension(path),
          status: LyricItemStatus.scanning,
        ),
      );
    }
    _safeNotifyListeners();

    final sidecarDir = _sidecarDirectory;
    var completed = 0;
    const concurrency = AppConstants.metadataConcurrency;
    for (
      var offset = 0;
      offset < uniqueNewPaths.length;
      offset += concurrency
    ) {
      if (_disposed) break;
      final end = (offset + concurrency).clamp(0, uniqueNewPaths.length);
      final slice = uniqueNewPaths.sublist(offset, end);
      final loaded = await Future.wait(
        slice.map((path) async {
          try {
            return await _ioService.loadTrackItem(
              path,
              artistSplitDelimiters: artistSplitDelimiters,
              sidecarDirectory: sidecarDir,
            );
          } catch (error) {
            debugPrint('Error loading lyric item $path: $error');
            return LyricTaskItem(
              filePath: path,
              fileName: p.basename(path),
              title: p.basenameWithoutExtension(path),
              status: LyricItemStatus.error,
              errorMessage: '$error',
            );
          }
        }),
      );
      if (_disposed) break;
      for (final loadedItem in loaded) {
        final targetIndex = _indexOfPath(loadedItem.filePath);
        if (targetIndex >= 0) {
          _items[targetIndex] = loadedItem;
        }
      }
      completed += loaded.length;
      _progress = completed / uniqueNewPaths.length;
      _safeNotifyListeners();
    }
  }

  Future<void> pickAndAddFiles() async {
    if (_isBusy || _disposed) return;
    final paths = await _pickFiles();
    if (_disposed || _isBusy || paths.isEmpty) return;
    await addFiles(
      paths,
      replace: _coordinator.singleFileAddMode == FileAddMode.replace,
      artistSplitDelimiters: _coordinator.artistSplitDelimiters,
    );
  }

  Future<({bool cancelled, int foundCount})> pickAndScanDirectory() async {
    if (_isBusy || _disposed) return (cancelled: true, foundCount: 0);
    final dirPath = await _pickDirectory();
    if (dirPath == null || _disposed || _isBusy) {
      return (cancelled: true, foundCount: 0);
    }
    _rescanGeneration++;
    _isBusy = true;
    _progress = 0.0;
    _safeNotifyListeners();
    try {
      final files = await _scanDirectory(dirPath);
      if (_disposed) return (cancelled: true, foundCount: 0);
      if (files.isEmpty) {
        return (cancelled: false, foundCount: 0);
      }
      await _ingestPaths(
        files,
        replace: _coordinator.directoryAddMode == FileAddMode.replace,
        artistSplitDelimiters: _coordinator.artistSplitDelimiters,
      );
      return (cancelled: false, foundCount: files.length);
    } finally {
      _finishBusy();
      _progress = 0.0;
      _safeNotifyListeners();
    }
  }

  Future<void> pickSidecarDirectory() async {
    if (_disposed) return;
    final picked = await _pickDirectory();
    if (_disposed || picked == null || picked.trim().isEmpty) return;
    setSidecarDirectory(picked);
  }

  Future<({String text, bool hasDecodingWarning})?>
  pickAndReadExternalLyricFile() async {
    final paths = await _pickFiles(
      allowedExtensions: AppConstants.supportedSidecarLyricExtensions,
    );
    if (_disposed || paths.isEmpty) return null;
    return readExternalLyricFile(paths.first);
  }

  Future<String?> exportPreviewLyrics(
    LyricDocument document, {
    required LyricTaskItem item,
    required LyricSourceId sourceId,
    String? dialogTitle,
    Future<String?> Function({
      required String fileName,
      required String content,
      String? dialogTitle,
      String? initialDirectory,
      List<String>? allowedExtensions,
    })?
    saveTextFile,
  }) {
    final formatted = formatPreview(document, item: item, sourceId: sourceId);
    final saver = saveTextFile ?? _saveTextFile;
    return saver(
      dialogTitle: dialogTitle,
      fileName: suggestedDownloadFileName(item),
      content: formatted,
      initialDirectory: suggestedDownloadDirectory(item),
      allowedExtensions: [downloadExtension],
    );
  }

  void removeItem(String filePath) {
    if (_isBusy || _disposed) return;
    final targetKey = _pathKey(filePath);
    final before = _items.length;
    _items.removeWhere((item) => _pathKey(item.filePath) == targetKey);
    if (_items.length != before) {
      _rescanGeneration++;
      _safeNotifyListeners();
    }
  }

  void clearItems() {
    if (_isBusy || _disposed || _items.isEmpty) return;
    _rescanGeneration++;
    _items.clear();
    _safeNotifyListeners();
  }

  Future<List<LyricMatchResult>> searchCandidatesForItem(
    LyricTaskItem item, {
    String? customKeyword,
  }) {
    final trimmed = customKeyword?.trim();
    final query = (trimmed != null && trimmed.isNotEmpty)
        ? LyricSearchQuery(title: trimmed, durationMs: item.durationMs)
        : LyricSearchQuery(
            title: item.displayTitle,
            artists: item.artists,
            album: item.album,
            durationMs: item.durationMs,
          );
    return _repository.searchAll(
      query,
      enabledSources: _enabledSources,
      preferVerbatim: _outputFormat != LyricOutputFormat.lineLrc,
    );
  }

  Future<LyricDocument?> fetchCandidateDocument(LyricCandidate candidate) {
    return _repository.fetchLyrics(candidate);
  }

  String formatPreview(
    LyricDocument document, {
    LyricTaskItem? item,
    LyricSourceId? sourceId,
  }) {
    final enriched = _enrichDocumentMetadata(
      document,
      item: item,
      sourceId: sourceId,
    );
    return LyricFormatter.format(enriched, options: formatOptions);
  }

  LyricDocument _enrichDocumentMetadata(
    LyricDocument document, {
    LyricTaskItem? item,
    LyricSourceId? sourceId,
  }) {
    final meta = document.metadata;
    final resolvedTitle = (meta.title?.trim().isNotEmpty ?? false)
        ? meta.title!.trim()
        : item?.displayTitle;
    final resolvedArtist = (meta.artist?.trim().isNotEmpty ?? false)
        ? meta.artist!.trim()
        : (item != null && item.artists.isNotEmpty
              ? item.artists.join(' / ')
              : null);
    final resolvedAlbum = (meta.album?.trim().isNotEmpty ?? false)
        ? meta.album!.trim()
        : (item != null && item.album.trim().isNotEmpty
              ? item.album.trim()
              : null);
    final resolvedSource = sourceId?.name ?? meta.source;
    return document.copyWith(
      metadata: meta.copyWith(
        title: resolvedTitle,
        artist: resolvedArtist,
        album: resolvedAlbum,
        source: resolvedSource,
      ),
    );
  }

  String get downloadExtension =>
      _outputFormat == LyricOutputFormat.ttml ? 'ttml' : 'lrc';

  /// 为单曲下载生成安全且符合当前导出格式的默认文件名。
  String suggestedDownloadFileName(LyricTaskItem item) {
    final rawStem = p.basenameWithoutExtension(item.fileName).trim();
    final fallbackStem = item.displayTitle.trim();
    final base = rawStem.isNotEmpty ? rawStem : fallbackStem;
    final sanitized = base
        .replaceAll(AppConstants.invalidFilenameChars, '_')
        .trim();
    final stem = (sanitized.isEmpty || sanitized == '.' || sanitized == '..')
        ? 'lyrics'
        : sanitized;
    return '$stem.$downloadExtension';
  }

  /// 默认下载目录：优先使用用户配置的外挂歌词目录，否则回退至音频所在目录。
  String suggestedDownloadDirectory(LyricTaskItem item) {
    return _sidecarDirectory ?? p.dirname(item.filePath);
  }

  Future<LocalLyricInspection> inspectItemLyrics(String filePath) {
    return _ioService.inspectLocalLyrics(
      filePath,
      sidecarDirectory: _sidecarDirectory,
      throwOnReadError: true,
    );
  }

  Future<({String text, bool hasDecodingWarning})> readExternalLyricFile(
    String filePath,
  ) {
    return _ioService.readLyricFile(filePath);
  }

  LyricSyncType classifyLyricsText(String rawText) {
    return LyricParser.classifySyncType(rawText);
  }

  /// 探测文本最匹配的输出格式（TTML 保持 TTML，其余沿用当前设置或方括号逐字 LRC）。
  LyricOutputFormat detectPreferredOutputFormat(String rawText) {
    if (LyricParser.detectFormat(rawText) == LyricFormat.ttml) {
      return LyricOutputFormat.ttml;
    }
    return _outputFormat == LyricOutputFormat.ttml
        ? LyricOutputFormat.verbatimLrc
        : _outputFormat;
  }

  /// 对本地原始歌词文本应用整体时间轴偏移（毫秒），返回重排后的字符串。
  /// 纯文本或无法解析的空文本保持原样返回。
  String shiftRawLyricsText(
    String rawText,
    int deltaMs, {
    LyricTaskItem? item,
    LyricOutputFormat? outputFormat,
  }) {
    if (deltaMs == 0 || rawText.trim().isEmpty) return rawText;
    final parsed = LyricParser.parse(rawText);
    if (parsed.isEmpty ||
        parsed.syncType == LyricSyncType.none ||
        parsed.syncType == LyricSyncType.plain) {
      return rawText;
    }
    final shifted = parsed.shiftTimestamps(deltaMs);
    final resolvedFormat =
        outputFormat ??
        (parsed.metadata.rawFormat == LyricFormat.ttml
            ? LyricOutputFormat.ttml
            : (_outputFormat == LyricOutputFormat.ttml
                  ? LyricOutputFormat.verbatimLrc
                  : _outputFormat));
    final enriched = _enrichDocumentMetadata(shifted, item: item);
    return LyricFormatter.format(
      enriched,
      options: formatOptions.copyWith(outputFormat: resolvedFormat),
    );
  }

  /// 将本地原始歌词文本按目标导出格式与当前排版设置重新格式化。
  String formatRawLyricsText(
    String rawText, {
    LyricTaskItem? item,
    LyricOutputFormat? outputFormat,
  }) {
    if (rawText.trim().isEmpty) return rawText;
    final parsed = LyricParser.parse(rawText);
    if (parsed.isEmpty) return rawText;
    final enriched = _enrichDocumentMetadata(parsed, item: item);
    return LyricFormatter.format(
      enriched,
      options: formatOptions.copyWith(
        outputFormat: outputFormat ?? _outputFormat,
      ),
    );
  }

  bool _matchesFilter(LyricTaskItem item) {
    return switch (_filter) {
      LyricItemFilter.all => true,
      LyricItemFilter.missing => item.effectiveSyncType == LyricSyncType.none,
      LyricItemFilter.lineOnly =>
        item.effectiveSyncType == LyricSyncType.line ||
            item.effectiveSyncType == LyricSyncType.plain,
      LyricItemFilter.verbatim =>
        item.effectiveSyncType == LyricSyncType.verbatim,
      LyricItemFilter.saved => item.status == LyricItemStatus.saved,
      LyricItemFilter.error =>
        item.status == LyricItemStatus.error ||
            item.status == LyricItemStatus.notFound,
    };
  }

  int _compareItems(LyricTaskItem a, LyricTaskItem b) {
    final cmp = switch (_sortCriteria) {
      'title' => a.displayTitle.toLowerCase().compareTo(
        b.displayTitle.toLowerCase(),
      ),
      'artist' => a.displayArtist.toLowerCase().compareTo(
        b.displayArtist.toLowerCase(),
      ),
      'status' => a.effectiveSyncType.index.compareTo(
        b.effectiveSyncType.index,
      ),
      _ => a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase()),
    };
    return _sortAscending ? cmp : -cmp;
  }

  final Map<String, String> _activeBatchPathRemap = {};
  bool _trackingBatchPaths = false;

  String _resolveTrackedPath(String path) =>
      _activeBatchPathRemap[_pathKey(path)] ?? path;

  LocalLyricInspection buildInspectionAfterSave({
    required LocalLyricInspection currentInspection,
    required String filePath,
    required String content,
    required LyricSaveTarget effectiveTarget,
    required LyricOutputFormat outputFormat,
    required LyricSyncType syncType,
    required bool savedSidecarTab,
    required bool hasDecodingWarning,
  }) {
    final writesEmbedded =
        effectiveTarget == LyricSaveTarget.embedded ||
        effectiveTarget == LyricSaveTarget.both;
    final writesSidecar =
        effectiveTarget == LyricSaveTarget.sidecar ||
        effectiveTarget == LyricSaveTarget.both;
    final resolvedSidecarPath = writesSidecar
        ? (currentInspection.sidecarPath ??
              _ioService.resolveSidecarPath(
                filePath,
                outputFormat,
                sidecarDirectory: _sidecarDirectory,
              ))
        : currentInspection.sidecarPath;
    return LocalLyricInspection(
      syncType: syncType,
      hasEmbeddedLyric: currentInspection.hasEmbeddedLyric || writesEmbedded,
      sidecarPath: resolvedSidecarPath,
      rawText: content,
      embeddedText: writesEmbedded ? content : currentInspection.embeddedText,
      sidecarText: writesSidecar ? content : currentInspection.sidecarText,
      hasDecodingWarning: savedSidecarTab
          ? hasDecodingWarning
          : currentInspection.hasDecodingWarning,
    );
  }

  void _handleCoordinatorPathMoved(String oldPath, String newPath) {
    if (_disposed) return;
    final oldKey = _pathKey(oldPath);
    if (_trackingBatchPaths) {
      for (final entry in _activeBatchPathRemap.entries.toList()) {
        if (_pathKey(entry.value) == oldKey) {
          _activeBatchPathRemap[entry.key] = newPath;
        }
      }
      _activeBatchPathRemap[oldKey] = newPath;
    }
    final index = _indexOfPath(oldPath);
    if (index < 0) return;
    final newKey = _pathKey(newPath);
    if (oldKey != newKey && _indexOfPath(newPath) >= 0) {
      _items.removeAt(index);
      _rescanGeneration++;
      _safeNotifyListeners();
      return;
    }
    _items[index] = _items[index].copyWith(
      filePath: newPath,
      fileName: p.basename(newPath),
    );
    _rescanGeneration++;
    _safeNotifyListeners();
    if (_isBusy) {
      _pendingLocalRescan = true;
    } else {
      unawaited(refreshLocalLyricsStatus());
    }
  }

  void _handleCoordinatorMetadataChanged({
    required String filePath,
    required String title,
    required List<String> artists,
    List<String>? rawArtists,
    required String album,
    String? embeddedLyrics,
  }) {
    if (_disposed) return;
    final index = _indexOfPath(filePath);
    if (index < 0) return;
    final current = _items[index];
    final nextRaw = rawArtists ?? artists;
    final nextArtists = List<String>.unmodifiable(
      ArtistNameService.mergeArtistSources(
        rawValues: nextRaw,
        delimiters: _coordinator.artistSplitDelimiters,
      ),
    );
    final trimmedLyrics = embeddedLyrics?.trim();
    final hasUpdatedEmbeddedLyrics = embeddedLyrics != null;
    final nextHasEmbedded = hasUpdatedEmbeddedLyrics
        ? trimmedLyrics!.isNotEmpty
        : current.hasEmbeddedLyric;
    final nextSyncType = hasUpdatedEmbeddedLyrics
        ? (trimmedLyrics!.isNotEmpty
              ? LyricParser.classifySyncType(embeddedLyrics)
              : (current.sidecarPath == null
                    ? LyricSyncType.none
                    : current.localSyncType))
        : current.localSyncType;
    _items[index] = current.copyWith(
      title: title.trim().isNotEmpty
          ? title.trim()
          : p.basenameWithoutExtension(current.fileName),
      artists: nextArtists,
      rawArtists: nextRaw.isEmpty ? null : List<String>.unmodifiable(nextRaw),
      clearRawArtists: nextRaw.isEmpty,
      album: album,
      hasEmbeddedLyric: nextHasEmbedded,
      localSyncType: nextSyncType,
      existingLyricsText: hasUpdatedEmbeddedLyrics && trimmedLyrics!.isNotEmpty
          ? embeddedLyrics
          : current.existingLyricsText,
      clearExistingLyricsText:
          hasUpdatedEmbeddedLyrics &&
          trimmedLyrics!.isEmpty &&
          current.sidecarPath == null,
    );
    _safeNotifyListeners();
    if (hasUpdatedEmbeddedLyrics &&
        trimmedLyrics!.isEmpty &&
        current.sidecarPath != null) {
      if (_isBusy) {
        _pendingLocalRescan = true;
      } else {
        unawaited(refreshLocalLyricsStatus());
      }
    }
  }

  void _handleCoordinatorArtistSplitDelimitersChanged(List<String> delimiters) {
    if (_disposed || _items.isEmpty) return;
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      final item = _items[i];
      final sourceArtists = item.rawArtists ?? item.artists;
      if (sourceArtists.isEmpty) continue;
      final nextArtists = List<String>.unmodifiable(
        ArtistNameService.mergeArtistSources(
          rawValues: sourceArtists,
          delimiters: delimiters,
        ),
      );
      if (!listEquals(nextArtists, item.artists)) {
        _items[i] = item.copyWith(artists: nextArtists);
        changed = true;
      }
    }
    if (changed) {
      _safeNotifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pendingLocalRescan = false;
    _coordinator.removeListener(_coordinatorListener);
    if (_ownsRepository) _repository.close();
    super.dispose();
  }
}
