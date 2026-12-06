import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/services/lyrics/lyric_formatter.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';
import 'package:bragimint/services/lyrics/lyrics_repository.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';

/// 批量获取歌词的执行结果统计。
@immutable
class LyricBatchSummary {
  const LyricBatchSummary({
    required this.saved,
    required this.skipped,
    required this.notFound,
    required this.failed,
  });

  final int saved;
  final int skipped;
  final int notFound;
  final int failed;
}

/// 歌词工作台状态与业务逻辑 Provider。
class LyricsProvider with ChangeNotifier {
  LyricsProvider({LyricsRepository? repository, LyricsIoService? ioService})
    : _repository = repository ?? LyricsRepository(),
      _ownsRepository = repository == null,
      _ioService = ioService ?? const LyricsIoService();

  final LyricsRepository _repository;
  final bool _ownsRepository;
  final LyricsIoService _ioService;

  // ── 持久化设置 ────────────────────────────────────────────────────────
  LyricSaveTarget _saveTarget = AppConstants.defaultLyricSaveTarget;
  LyricOutputFormat _outputFormat = AppConstants.defaultLyricOutputFormat;
  LyricTranslationLayout _translationLayout =
      AppConstants.defaultLyricTranslationLayout;
  List<LyricTrackType> _trackOrder = List<LyricTrackType>.from(
    AppConstants.defaultLyricTrackOrder,
  );
  LyricConflictPolicy _conflictPolicy = AppConstants.defaultLyricConflictPolicy;
  bool _includeMetadataHeaders =
      AppConstants.defaultLyricIncludeMetadataHeaders;
  List<LyricSourceId> _enabledSources = List<LyricSourceId>.from(
    AppConstants.defaultLyricSourceOrder,
  );
  LyricItemFilter _filter = AppConstants.defaultLyricItemFilter;
  String _sortCriteria = AppConstants.defaultLyricSortCriteria;
  bool _sortAscending = AppConstants.defaultSortAscending;

  // ── 运行时状态（不持久化） ────────────────────────────────────────────
  final List<LyricTaskItem> _items = [];
  bool _isBusy = false;
  double _progress = 0.0;

  LyricSaveTarget get saveTarget => _saveTarget;
  LyricOutputFormat get outputFormat => _outputFormat;
  LyricTranslationLayout get translationLayout => _translationLayout;
  List<LyricTrackType> get trackOrder =>
      List<LyricTrackType>.unmodifiable(_trackOrder);
  LyricConflictPolicy get conflictPolicy => _conflictPolicy;
  bool get includeMetadataHeaders => _includeMetadataHeaders;
  List<LyricSourceId> get enabledSources =>
      List<LyricSourceId>.unmodifiable(_enabledSources);
  LyricItemFilter get filter => _filter;
  String get sortCriteria => _sortCriteria;
  bool get sortAscending => _sortAscending;

  bool get isBusy => _isBusy;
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
    final filtered = _items.where(_matchesFilter).toList();
    filtered.sort(_compareItems);
    return filtered;
  }

  ListState get listState =>
      AppConstants.resolveListState(_items.length, displayItems.length);

  // ── 设置修改器 ────────────────────────────────────────────────────────
  void setSaveTarget(LyricSaveTarget target) {
    if (_saveTarget == target) return;
    _saveTarget = target;
    notifyListeners();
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

  void setEnabledSources(Iterable<LyricSourceId> sources) {
    final sanitized = AppConstants.sanitizeLyricSourceOrder(sources);
    if (listEquals(_enabledSources, sanitized)) return;
    _enabledSources = sanitized;
    notifyListeners();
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

  // ── 列表管理 ──────────────────────────────────────────────────────────
  Future<void> addFiles(
    List<String> paths, {
    bool replace = false,
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
  }) async {
    if (_isBusy) return;
    final existingPaths = replace
        ? <String>{}
        : _items.map((item) => item.filePath).toSet();
    final uniqueNewPaths = <String>[];
    for (final path in paths) {
      if (existingPaths.add(path)) {
        uniqueNewPaths.add(path);
      }
    }
    if (replace) {
      _items.clear();
    }
    if (uniqueNewPaths.isEmpty) {
      notifyListeners();
      return;
    }

    _isBusy = true;
    _progress = 0.0;
    final startIndex = _items.length;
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
    notifyListeners();

    var completed = 0;
    const concurrency = AppConstants.metadataConcurrency;
    for (
      var offset = 0;
      offset < uniqueNewPaths.length;
      offset += concurrency
    ) {
      final end = (offset + concurrency).clamp(0, uniqueNewPaths.length);
      final slice = uniqueNewPaths.sublist(offset, end);
      final loaded = await Future.wait(
        slice.map((path) async {
          try {
            return await _ioService.loadTrackItem(
              path,
              artistSplitDelimiters: artistSplitDelimiters,
            );
          } catch (error) {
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
      for (var i = 0; i < loaded.length; i++) {
        _items[startIndex + offset + i] = loaded[i];
      }
      completed += loaded.length;
      _progress = completed / uniqueNewPaths.length;
      notifyListeners();
    }

    _isBusy = false;
    _progress = 0.0;
    notifyListeners();
  }

  void removeItem(String filePath) {
    if (_isBusy) return;
    final before = _items.length;
    _items.removeWhere((item) => item.filePath == filePath);
    if (_items.length != before) {
      notifyListeners();
    }
  }

  void clearItems() {
    if (_isBusy || _items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }

  // ── 批量匹配与保存 ────────────────────────────────────────────────────
  Future<LyricBatchSummary> startBatchFetch() async {
    if (!canStart) {
      return const LyricBatchSummary(
        saved: 0,
        skipped: 0,
        notFound: 0,
        failed: 0,
      );
    }

    _isBusy = true;
    _progress = 0.0;
    notifyListeners();

    var saved = 0;
    var skipped = 0;
    var notFound = 0;
    var failed = 0;
    var completed = 0;
    final total = _items.length;

    const concurrency = AppConstants.lyricBatchConcurrency;
    for (var offset = 0; offset < total; offset += concurrency) {
      final end = (offset + concurrency).clamp(0, total);
      final indices = [for (var i = offset; i < end; i++) i];
      await Future.wait(
        indices.map((index) async {
          final outcome = await _processSingleItem(index);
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
          completed++;
          _progress = completed / total;
          notifyListeners();
        }),
      );
    }

    _isBusy = false;
    _progress = 0.0;
    notifyListeners();

    return LyricBatchSummary(
      saved: saved,
      skipped: skipped,
      notFound: notFound,
      failed: failed,
    );
  }

  Future<LyricItemStatus> _processSingleItem(int index) async {
    final item = _items[index];
    if (_shouldSkip(item)) {
      _items[index] = item.copyWith(
        status: LyricItemStatus.skipped,
        clearErrorMessage: true,
      );
      return LyricItemStatus.skipped;
    }

    _items[index] = item.copyWith(
      status: LyricItemStatus.searching,
      clearErrorMessage: true,
    );
    notifyListeners();

    try {
      final query = LyricSearchQuery(
        title: item.displayTitle,
        artists: item.artists,
        album: item.album,
        durationMs: item.durationMs,
      );
      final match = await _repository.fetchBestMatch(
        query,
        enabledSources: _enabledSources,
        preferVerbatim: _outputFormat != LyricOutputFormat.lineLrc,
      );
      if (match == null || match.document == null || match.document!.isEmpty) {
        _items[index] = _items[index].copyWith(
          status: LyricItemStatus.notFound,
          clearMatchedSource: true,
          clearMatchedScore: true,
          clearFetchedDocument: true,
        );
        return LyricItemStatus.notFound;
      }

      await _writeAndRecord(
        index,
        match.document!,
        sourceId: match.candidate.sourceId,
        score: match.score,
      );
      return LyricItemStatus.saved;
    } catch (error) {
      _items[index] = _items[index].copyWith(
        status: LyricItemStatus.error,
        errorMessage: '$error',
      );
      return LyricItemStatus.error;
    }
  }

  bool _shouldSkip(LyricTaskItem item) {
    return switch (_conflictPolicy) {
      LyricConflictPolicy.skipVerbatim =>
        item.localSyncType == LyricSyncType.verbatim,
      LyricConflictPolicy.skipExisting =>
        item.localSyncType != LyricSyncType.none,
      LyricConflictPolicy.overwrite => false,
    };
  }

  // ── 单曲手动搜词、预览与应用 ──────────────────────────────────────────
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

  Future<void> applyDocumentToItem(
    String filePath,
    LyricDocument document, {
    LyricSourceId? sourceId,
    double? score,
  }) async {
    final index = _items.indexWhere((item) => item.filePath == filePath);
    if (index < 0) return;
    await _writeAndRecord(index, document, sourceId: sourceId, score: score);
    notifyListeners();
  }

  Future<void> _writeAndRecord(
    int index,
    LyricDocument document, {
    LyricSourceId? sourceId,
    double? score,
  }) async {
    final item = _items[index];
    final enriched = _enrichDocumentMetadata(
      document,
      item: item,
      sourceId: sourceId,
    );
    final formatted = LyricFormatter.format(enriched, options: formatOptions);
    final writtenSidecar = await _ioService.writeLyrics(
      audioFilePath: item.filePath,
      formattedText: formatted,
      saveTarget: _saveTarget,
      outputFormat: _outputFormat,
    );
    final writesEmbedded =
        _saveTarget == LyricSaveTarget.embedded ||
        _saveTarget == LyricSaveTarget.both;

    _items[index] = item.copyWith(
      localSyncType: document.syncType,
      hasEmbeddedLyric: item.hasEmbeddedLyric || writesEmbedded,
      sidecarPath: writtenSidecar ?? item.sidecarPath,
      existingLyricsText: formatted,
      status: LyricItemStatus.saved,
      matchedSource: sourceId,
      matchedScore: score,
      fetchedDocument: document,
      clearErrorMessage: true,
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

  @override
  void dispose() {
    if (_ownsRepository) _repository.close();
    super.dispose();
  }
}
