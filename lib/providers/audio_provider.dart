import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:audiotags/audiotags.dart' as at;
import '../models/audio_file.dart';
import '../services/artist_name_service.dart';
import '../services/cover_image_service.dart';
import '../services/file_service.dart';
import '../services/file_task_coordinator.dart';
import '../services/metadata/metadata_repository.dart';
import '../services/metadata/metadata_source.dart';
import '../services/metadata_service.dart';
import 'package:path/path.dart' as p;
import '../constants.dart';

class AudioProvider extends ChangeNotifier {
  AudioProvider({
    FileTaskCoordinator? coordinator,
    MetadataRepository? metadataRepository,
    Future<at.Tag?> Function(String path)? readExistingTag,
    String? Function()? customFfmpegPathResolver,
    @visibleForTesting Future<List<String>> Function()? pickFiles,
    @visibleForTesting Future<String?> Function()? pickDirectory,
    @visibleForTesting
    Future<List<String>> Function(String path)? scanDirectory,
  }) : _coordinator = coordinator ?? FileTaskCoordinator(),
       _metadataRepository = metadataRepository,
       _ownsMetadataRepository = metadataRepository == null,
       _readExistingTag = readExistingTag ?? MetadataService.readTagForWrite,
       _customFfmpegPathResolver = customFfmpegPathResolver,
       _pickFiles = pickFiles ?? FileService.pickFiles,
       _pickDirectory = pickDirectory ?? FileService.pickDirectory,
       _scanDirectory = scanDirectory ?? FileService.scanDirectory {
    _coordinatorListener = FileTaskListener(
      onLyricsChanged: _handleCoordinatorLyricsChanged,
      onFileReplaced: _handleCoordinatorFileReplaced,
      onArtistSplitDelimitersChanged:
          _handleCoordinatorArtistSplitDelimitersChanged,
    );
    _coordinator.addListener(_coordinatorListener);
  }

  static final Object _reentrantLockZoneKey = Object();

  final FileTaskCoordinator _coordinator;
  late final FileTaskListener _coordinatorListener;
  final Future<List<String>> Function() _pickFiles;
  final Future<String?> Function() _pickDirectory;
  final Future<List<String>> Function(String path) _scanDirectory;
  final List<(String oldPath, String newPath)> _pendingReplacedFiles = [];
  bool _disposed = false;
  bool _isApplyingOnlineMetadata = false;
  bool _isMutatingMetadata = false;
  ({String path, at.Tag? tag})? _preloadedExistingTag;
  MetadataRepository? _metadataRepository;
  final bool _ownsMetadataRepository;
  final Future<at.Tag?> Function(String path) _readExistingTag;
  final String? Function()? _customFfmpegPathResolver;

  MetadataRepository get _onlineMetadataRepository =>
      _metadataRepository ??= MetadataRepository();

  List<AudioFile> _files = [];
  FileFilter _filter = AppConstants.defaultFileFilter;
  String _sortCriteria = AppConstants.defaultSortCriteria;
  bool _sortAscending = AppConstants.defaultSortAscending;

  int get totalFilesCount => _files.length;
  ListState get listState =>
      AppConstants.resolveListState(totalFilesCount, files.length);
  bool get hasRenameCandidates => _files.any(_isRenameCandidate);

  /// Files that can be renamed: successfully processed ones plus earlier
  /// rename failures, so the user can retry after freeing the target name.
  bool _isRenameCandidate(AudioFile file) {
    if (file.status != ProcessingStatus.success &&
        file.errorMessage != 'renameFailed') {
      return false;
    }
    final newName = file.newFileName;
    return newName != null && file.originalFileName != newName;
  }

  String _pathKey(String path) => FileService.canonicalPathKey(path);

  bool _isReentrantForPath(String path) =>
      Zone.current[_reentrantLockZoneKey] == _pathKey(path);

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _flushPendingCoordinatorEvents() {
    if (_disposed || isBusy || _pendingReplacedFiles.isEmpty) return;
    final pending = List<(String, String)>.of(_pendingReplacedFiles);
    _pendingReplacedFiles.clear();
    for (final (oldPath, newPath) in pending) {
      _applyFileReplaced(oldPath, newPath);
    }
  }

  List<AudioFile> get files {
    if (_filter == FileFilter.all) return _files;

    return _files.where((f) {
      if (f.status == ProcessingStatus.error) {
        return _filter == FileFilter.invalid;
      }
      if (f.status != ProcessingStatus.success || f.newFileName == null) {
        return false;
      }
      final isValid = f.originalFileName == f.newFileName;
      return _filter == FileFilter.valid ? isValid : !isValid;
    }).toList();
  }

  FileFilter get filter => _filter;
  String get sortCriteria => _sortCriteria;
  bool get sortAscending => _sortAscending;

  void setFilter(FileFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  void setSortAscending(bool ascending) {
    if (_sortAscending == ascending) return;
    _sortAscending = ascending;
    _sortFiles(_sortCriteria);
    _updateNewFileNames();
    notifyListeners();
  }

  void setSortCriteria(String criteria) {
    if (_sortCriteria == criteria) return;
    _sortCriteria = criteria;
    _sortFiles(criteria);
    _updateNewFileNames();
    notifyListeners();
  }

  String _pattern = AppConstants.defaultNamingPattern;
  String get pattern => _pattern;

  static const List<Map<String, String>> predefinedPatterns =
      AppConstants.predefinedPatterns;

  String _unknownArtist = AppConstants.defaultUnknownArtist;
  String _unknownTitle = AppConstants.defaultUnknownTitle;
  String _unknownAlbum = AppConstants.defaultUnknownAlbum;
  String _untitledTrack = AppConstants.defaultUntitledTrack;
  List<String> _allowedArtistSeparators = List.from(
    AppConstants.defaultAllowedArtistSeparators,
  );
  List<String> get _artistSplitDelimiters => _coordinator.artistSplitDelimiters;
  int _maxArtistsInFileName = AppConstants.defaultMaxArtistsInFileName;
  String _artistOverflowSuffix = AppConstants.defaultArtistOverflowSuffix;
  int _coverCompressionQuality = AppConstants.defaultCoverCompressionQuality;
  int _coverCompressionMaxDimension =
      AppConstants.defaultCoverCompressionMaxDimension;
  CoverSidecarNaming _coverSidecarNaming =
      AppConstants.defaultCoverSidecarNaming;
  CoverSaveTarget _coverSaveTarget = AppConstants.defaultCoverSaveTarget;
  List<MetadataSourceId> _metadataEnabledSources = List<MetadataSourceId>.from(
    AppConstants.defaultMetadataEnabledSources,
  );

  void setNamingPlaceholders({
    required String unknownArtist,
    required String unknownTitle,
    required String unknownAlbum,
    required String untitledTrack,
  }) {
    if (_unknownArtist == unknownArtist &&
        _unknownTitle == unknownTitle &&
        _unknownAlbum == unknownAlbum &&
        _untitledTrack == untitledTrack) {
      return;
    }

    _unknownArtist = unknownArtist;
    _unknownTitle = unknownTitle;
    _unknownAlbum = unknownAlbum;
    _untitledTrack = untitledTrack;
    _updateNewFileNames();
    notifyListeners();
  }

  List<String> get allowedArtistSeparators => _allowedArtistSeparators;

  String get artistSeparator => _allowedArtistSeparators.first;

  List<String> get artistSplitDelimiters =>
      List.unmodifiable(_artistSplitDelimiters);

  bool get isDefaultArtistSplitDelimiters => listEquals(
    _artistSplitDelimiters,
    AppConstants.defaultArtistSplitDelimiters,
  );

  int get maxArtistsInFileName => _maxArtistsInFileName;

  String get artistOverflowSuffix => _artistOverflowSuffix;

  int get coverCompressionQuality => _coverCompressionQuality;

  int get coverCompressionMaxDimension => _coverCompressionMaxDimension;

  CoverSidecarNaming get coverSidecarNaming => _coverSidecarNaming;

  CoverSaveTarget get coverSaveTarget => _coverSaveTarget;

  List<MetadataSourceId> get metadataEnabledSources =>
      List<MetadataSourceId>.unmodifiable(_metadataEnabledSources);

  FileAddMode get singleFileAddMode => _coordinator.singleFileAddMode;
  FileAddMode get directoryAddMode => _coordinator.directoryAddMode;

  void _applyArtistSplitDelimitersLocally(List<String> delimiters) {
    for (final file in _files) {
      file.artistSplitDelimiters = List<String>.from(delimiters);
    }
    if (_sortCriteria == 'artist') {
      _sortFiles(_sortCriteria);
    }
    _updateNewFileNames();
    _safeNotifyListeners();
  }

  void setArtistSplitDelimiters(Iterable<String> delimiters) {
    final sanitized = AppConstants.sanitizeArtistSplitDelimiters(delimiters);
    if (listEquals(_artistSplitDelimiters, sanitized)) return;
    _coordinator.updateArtistSplitDelimiters(sanitized);
  }

  bool addArtistSplitDelimiter(String delimiter) {
    if (!AppConstants.isValidArtistSplitDelimiter(delimiter)) return false;
    if (_artistSplitDelimiters.contains(delimiter)) return false;
    setArtistSplitDelimiters([..._artistSplitDelimiters, delimiter]);
    return true;
  }

  void removeArtistSplitDelimiter(String delimiter) {
    if (!_artistSplitDelimiters.contains(delimiter)) return;
    final next = List<String>.from(_artistSplitDelimiters)..remove(delimiter);
    setArtistSplitDelimiters(next);
  }

  void resetArtistSplitDelimiters() {
    setArtistSplitDelimiters(AppConstants.defaultArtistSplitDelimiters);
  }

  void setMaxArtistsInFileName(int value) {
    if (!AppConstants.isValidMaxArtistsInFileName(value)) return;
    if (_maxArtistsInFileName == value) return;
    _maxArtistsInFileName = value;
    _updateNewFileNames();
    notifyListeners();
  }

  void setArtistOverflowSuffix(String suffix) {
    if (!AppConstants.isValidArtistOverflowSuffix(suffix)) return;
    if (_artistOverflowSuffix == suffix) return;
    _artistOverflowSuffix = suffix;
    _updateNewFileNames();
    notifyListeners();
  }

  void setCoverCompressionQuality(int quality) {
    if (!AppConstants.isValidCoverCompressionQuality(quality)) return;
    if (_coverCompressionQuality == quality) return;
    _coverCompressionQuality = quality;
    notifyListeners();
  }

  void setCoverCompressionMaxDimension(int maxDimension) {
    if (!AppConstants.isValidCoverCompressionMaxDimension(maxDimension)) return;
    if (_coverCompressionMaxDimension == maxDimension) return;
    _coverCompressionMaxDimension = maxDimension;
    notifyListeners();
  }

  void setCoverSidecarNaming(CoverSidecarNaming naming) {
    if (_coverSidecarNaming == naming) return;
    _coverSidecarNaming = naming;
    notifyListeners();
  }

  void setCoverSaveTarget(CoverSaveTarget target) {
    if (_coverSaveTarget == target) return;
    _coverSaveTarget = target;
    notifyListeners();
  }

  void setMetadataEnabledSources(Iterable<MetadataSourceId> sources) {
    final sanitized = AppConstants.sanitizeMetadataEnabledSources(sources);
    if (listEquals(_metadataEnabledSources, sanitized)) return;
    _metadataEnabledSources = sanitized;
    notifyListeners();
  }

  Future<CoverImageData?> loadEmbeddedCover(AudioFile file) {
    return CoverImageService.readEmbeddedCover(
      file.path,
      customFfmpegPath: _customFfmpegPathResolver?.call(),
    );
  }

  Future<SidecarCoverInfo?> loadSidecarCover(AudioFile file) {
    return CoverImageService.detectSidecarCover(
      file.path,
      customFfmpegPath: _customFfmpegPathResolver?.call(),
    );
  }

  ({String fileName, SidecarCoverScope scope}) previewSidecarCoverTarget(
    AudioFile file, {
    CoverImageData? cover,
    String? existingSidecarPath,
  }) {
    final resolved = CoverImageService.resolveSidecarCoverTarget(
      file.path,
      naming: _coverSidecarNaming,
      extension: cover?.fileExtension ?? AppConstants.defaultCoverFileExtension,
      existingSidecarPath: existingSidecarPath,
    );
    return (fileName: p.basename(resolved.path), scope: resolved.scope);
  }

  Future<SidecarCoverInfo> saveSidecarCover(
    AudioFile file,
    CoverImageData cover, {
    String? existingSidecarPath,
  }) async {
    Future<SidecarCoverInfo> runWrite() => CoverImageService.writeSidecarCover(
      file.path,
      cover,
      naming: _coverSidecarNaming,
      existingSidecarPath: existingSidecarPath,
    );
    if (_isReentrantForPath(file.path)) {
      return runWrite();
    }
    if (_disposed || isBusy) {
      throw StateError('AudioProvider is busy');
    }
    final resolvedTarget = CoverImageService.resolveSidecarCoverTarget(
      file.path,
      naming: _coverSidecarNaming,
      extension: cover.fileExtension,
      existingSidecarPath: existingSidecarPath,
    );
    _isMutatingMetadata = true;
    try {
      return await _coordinator.withFileLocks([
        file.path,
        resolvedTarget.path,
      ], runWrite);
    } finally {
      _isMutatingMetadata = false;
      _flushPendingCoordinatorEvents();
    }
  }

  Future<void> removeSidecarCover(AudioFile file, String sidecarPath) async {
    Future<void> runDelete() => CoverImageService.deleteSidecarCover(
      sidecarPath,
      audioFilePath: file.path,
    );
    if (_isReentrantForPath(file.path)) {
      return runDelete();
    }
    if (_disposed || isBusy) {
      throw StateError('AudioProvider is busy');
    }
    _isMutatingMetadata = true;
    try {
      await _coordinator.withFileLocks([file.path, sidecarPath], runDelete);
    } finally {
      _isMutatingMetadata = false;
      _flushPendingCoordinatorEvents();
    }
  }

  Future<CoverImageData?> pickReplacementCover({String? dialogTitle}) async {
    final path = await FileService.pickImageFile(dialogTitle: dialogTitle);
    if (path == null) return null;
    return CoverImageService.loadCoverFromFile(
      path,
      customFfmpegPath: _customFfmpegPathResolver?.call(),
    );
  }

  Future<CoverCompressionResult> compressCover(
    CoverImageData cover, {
    int? quality,
    int? maxDimension,
  }) {
    return CoverImageService.compressToJpeg(
      cover.bytes,
      quality: quality ?? _coverCompressionQuality,
      maxDimension: maxDimension ?? _coverCompressionMaxDimension,
      customFfmpegPath: _customFfmpegPathResolver?.call(),
    );
  }

  Future<String?> exportCover(
    AudioFile file,
    CoverImageData cover, {
    String? dialogTitle,
  }) {
    return FileService.saveBinaryFile(
      fileName: CoverImageService.buildExportFileName(file.path, cover),
      bytes: cover.bytes,
      mimeType: cover.mimeString,
      dialogTitle: dialogTitle,
      initialDirectory: p.dirname(file.path),
      allowedExtensions: [cover.fileExtension],
    );
  }

  @visibleForTesting
  static List<at.Picture> resolvePicturesForWrite(
    List<at.Picture> existing, {
    required bool updateCover,
    CoverImageData? cover,
  }) {
    if (!updateCover) {
      return existing;
    }
    if (cover == null) {
      return const <at.Picture>[];
    }
    final replacement = at.Picture(
      pictureType: at.PictureType.coverFront,
      mimeType: cover.mimeType,
      bytes: cover.bytes,
    );
    final hasFront = existing.any(
      (pic) => pic.pictureType == at.PictureType.coverFront,
    );
    if (hasFront) {
      return [
        replacement,
        for (final pic in existing)
          if (pic.pictureType != at.PictureType.coverFront) pic,
      ];
    }
    final firstNonEmptyIndex = existing.indexWhere(
      (pic) => pic.bytes.isNotEmpty,
    );
    if (firstNonEmptyIndex >= 0) {
      return [
        replacement,
        for (var i = 0; i < existing.length; i++)
          if (i != firstNonEmptyIndex) existing[i],
      ];
    }
    return [replacement];
  }

  void setAllowedArtistSeparators(Iterable<String> separators) {
    final sanitized = AppConstants.sanitizeAllowedArtistSeparators(separators);
    if (listEquals(_allowedArtistSeparators, sanitized)) return;
    _allowedArtistSeparators = sanitized;
    _updateNewFileNames();
    notifyListeners();
  }

  void toggleArtistSeparator(String separator) {
    if (!AppConstants.isValidArtistSeparator(separator)) return;
    final current = List<String>.from(_allowedArtistSeparators);
    final index = current.indexOf(separator);
    if (index == 0) {
      // 点当前分隔符：至少一个时取消，把下一个提升为当前。
      if (current.length <= 1) return;
      current.removeAt(0);
    } else if (index > 0) {
      // 点已选中但非当前：提升为当前。
      current.removeAt(index);
      current.insert(0, separator);
    } else {
      // 点未选中：加入并设为当前。
      current.insert(0, separator);
    }
    setAllowedArtistSeparators(current);
  }

  void setSingleFileAddMode(FileAddMode mode) {
    if (_coordinator.singleFileAddMode == mode) return;
    _coordinator.singleFileAddMode = mode;
    _safeNotifyListeners();
  }

  void setDirectoryAddMode(FileAddMode mode) {
    if (_coordinator.directoryAddMode == mode) return;
    _coordinator.directoryAddMode = mode;
    _safeNotifyListeners();
  }

  static int compareOnlineMatchResults(
    MetadataMatchResult a,
    MetadataMatchResult b,
  ) => MetadataRepository.compareMatchResults(a, b);

  String formatArtistFileNamePreview(List<String> sampleArtists) {
    return ArtistNameService.formatArtistsForFileName(
      sampleArtists,
      separator: artistSeparator,
      maxArtists: _maxArtistsInFileName,
      overflowSuffix: _artistOverflowSuffix,
    );
  }

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;
  bool get isMutatingMetadata =>
      _isMutatingMetadata || _isApplyingOnlineMetadata;
  bool get isBusy => _isProcessing || isMutatingMetadata;

  double _progress = 0;
  double get progress => _progress;

  void setPattern(String newPattern) {
    if (_pattern == newPattern) return;
    _pattern = newPattern;
    _updateNewFileNames();
    notifyListeners();
  }

  Future<void> addFilesWithMode(List<String> paths, FileAddMode mode) async {
    if (isBusy || paths.isEmpty) return;
    if (mode == FileAddMode.replace) {
      await clearFiles();
    }
    await addFiles(paths);
  }

  Future<void> addSingleFiles(List<String> paths) async {
    await addFilesWithMode(paths, singleFileAddMode);
  }

  Future<void> addDirectoryFiles(List<String> paths) async {
    await addFilesWithMode(paths, directoryAddMode);
  }

  Future<void> pickAndAddFiles() async {
    if (isBusy || _disposed) return;
    final paths = await _pickFiles();
    if (_disposed || isBusy || paths.isEmpty) return;
    await addSingleFiles(paths);
  }

  Future<({bool cancelled, int foundCount})> pickAndScanDirectory() async {
    if (isBusy || _disposed) return (cancelled: true, foundCount: 0);
    final dirPath = await _pickDirectory();
    if (dirPath == null || _disposed || isBusy) {
      return (cancelled: true, foundCount: 0);
    }
    _isProcessing = true;
    _progress = 0;
    notifyListeners();
    try {
      final files = await _scanDirectory(dirPath);
      if (_disposed) return (cancelled: true, foundCount: 0);
      if (files.isEmpty) {
        return (cancelled: false, foundCount: 0);
      }
      if (directoryAddMode == FileAddMode.replace) {
        _files = [];
      }
      await _ingestPaths(files);
      return (cancelled: false, foundCount: files.length);
    } finally {
      _isProcessing = false;
      _progress = 0;
      _flushPendingCoordinatorEvents();
      _safeNotifyListeners();
    }
  }

  void _updateNewFileNames() {
    for (int i = 0; i < _files.length; i++) {
      final file = _files[i];
      if ((file.status == ProcessingStatus.success ||
              file.errorMessage == 'renameFailed') &&
          file.metadata != null) {
        file.newFileName = MetadataService.formatNewFileName(
          artist: file.namingArtist,
          artistPartsOverride: file.namingArtistParts,
          albumArtist: file.albumArtist,
          albumArtistPartsOverride: file.albumArtistParts,
          title: file.title,
          album: file.album,
          track: file.track,
          extension: file.extension,
          pattern: _pattern,
          unknownArtist: _unknownArtist,
          unknownTitle: _unknownTitle,
          unknownAlbum: _unknownAlbum,
          untitledTrack: _untitledTrack,
          artistSeparator: artistSeparator,
          allowedArtistSeparators: _allowedArtistSeparators,
          artistSplitDelimiters: _artistSplitDelimiters,
          maxArtistsInFileName: _maxArtistsInFileName,
          artistOverflowSuffix: _artistOverflowSuffix,
          currentFileName: file.originalFileName,
          index: i + 1,
        );
      }
    }
  }

  /// 更新音频文件元数据。
  ///
  /// 【持久化边界说明】：
  /// 1. 物理文件写入（On-disk persistence）：
  ///    受底层 [audiotags] 库能力的约束，当前真正写入物理音频文件二进制头的字段包括：
  ///    [title], [trackArtist], [albumArtist], [album], [trackNumber], [trackTotal],
  ///    [discNumber], [discTotal], [bpm], [lyrics], [year], [genre]，以及保留的现有封面 [pictures]。
  /// 2. 内存状态保留（In-memory persistence）：
  ///    字段 [comment], [composer], [lyricist], [publisher] 和任意键值对 [customTags]
  ///    因 [audiotags.Tag] 结构未开放自定义/扩展帧写入接口，目前保存在当前会话的 [AudioFile] 内存对象中，
  ///    用于应用内的文件重命名规则替换、界面展示与列表交互。如需未来物理持久化，需引入底层专用写入器。
  Future<void> updateMetadata(
    AudioFile file, {
    required String title,
    required String trackArtist,
    required String albumArtist,
    required String album,
    required String trackNumber,
    required String trackTotal,
    required String year,
    required String genre,
    required String comment,
    String? language,
    int? discNumber,
    int? discTotal,
    double? bpm,
    String? lyrics,
    String? composer,
    String? lyricist,
    String? publisher,
    Map<String, String>? customTags,
    bool updateCover = false,
    CoverImageData? cover,
  }) async {
    final reentrantFromApply = _isReentrantForPath(file.path);
    if (_disposed ||
        _isProcessing ||
        (_isMutatingMetadata && !reentrantFromApply) ||
        (_isApplyingOnlineMetadata && !reentrantFromApply)) {
      throw StateError('AudioProvider is busy');
    }
    _isMutatingMetadata = true;
    Future<void> runWrite() async {
      try {
        final normalizedTrackArtist = _normalizeText(trackArtist);
        final normalizedAlbumArtist = _normalizeText(albumArtist);

        at.Tag? existingTags;
        final preloaded = _preloadedExistingTag;
        if (preloaded != null && preloaded.path == file.path) {
          existingTags = preloaded.tag;
          _preloadedExistingTag = null;
        } else {
          try {
            existingTags = await _readExistingTag(file.path);
          } catch (_) {
            if (await File(file.path).exists()) {
              rethrow;
            }
          }
        }

        final tags = at.Tag(
          title: _normalizeText(title),
          trackArtist: normalizedTrackArtist,
          album: _normalizeText(album),
          albumArtist: normalizedAlbumArtist,
          trackNumber: _parseInt(trackNumber),
          trackTotal: _parseInt(trackTotal),
          discNumber: discNumber,
          discTotal: discTotal,
          bpm: bpm,
          lyrics: lyrics != null
              ? _normalizeNullableText(lyrics)
              : existingTags?.lyrics,
          year: _parseInt(year),
          genre: _normalizeText(genre),
          pictures: resolvePicturesForWrite(
            existingTags?.pictures ?? const [],
            updateCover: updateCover,
            cover: cover,
          ),
        );

        await MetadataService.writeTag(file.path, tags);

        // Re-read metadata to ensure consistency
        final metadata = await MetadataService.getMetadata(file.path);
        final tagDetails = await MetadataService.getTagDetails(file.path);
        if (metadata != null) {
          file.metadata = metadata;
        } else {
          final currentMetadata =
              file.metadata ?? AudioMetadata(file: File(file.path));
          currentMetadata.title = _normalizeText(title);
          currentMetadata.artist =
              normalizedTrackArtist ?? normalizedAlbumArtist;
          currentMetadata.album = _normalizeText(album);
          currentMetadata.trackNumber = _parseInt(trackNumber);
          currentMetadata.trackTotal = _parseInt(trackTotal);
          currentMetadata.year = _parseYear(year);
          if (language != null) {
            currentMetadata.language = _normalizeText(language);
          }
          currentMetadata.genres = _parseGenres(genre);
          file.metadata = currentMetadata;
        }
        _applyTagArtists(
          file,
          tagDetails?.artists,
          fallbackTrackArtist: normalizedTrackArtist,
          fallbackAlbumArtist: normalizedAlbumArtist,
        );
        _applyExtendedDetails(file, tagDetails);

        file.comment = _normalizeText(comment);
        file.discNumber = discNumber;
        file.discTotal = discTotal;
        file.bpm = bpm;
        if (lyrics != null) {
          file.lyrics = _normalizeNullableText(lyrics);
        }
        if (composer != null) {
          file.composer = _normalizeNullableText(composer);
        }
        if (lyricist != null) {
          file.lyricist = _normalizeNullableText(lyricist);
        }
        if (publisher != null) {
          file.publisher = _normalizeNullableText(publisher);
        }
        if (customTags != null) {
          file.customTags = Map<String, String>.from(customTags);
        }

        if (file.status != ProcessingStatus.success) {
          file.status = ProcessingStatus.success;
          file.errorMessage = null;
        }
        _sortFiles(_sortCriteria);
        _updateNewFileNames();
        _coordinator.notifyMetadataChanged(
          filePath: file.path,
          title: file.title,
          artists: file.trackArtistParts,
          rawArtists: file.rawTagTrackArtists,
          album: file.album,
          embeddedLyrics: file.lyrics,
        );
        if (!_disposed) notifyListeners();
      } catch (e) {
        debugPrint('Error writing metadata: $e');
        file.status = ProcessingStatus.error;
        file.errorMessage = 'metadataWriteFailed:$e';
        if (!_disposed) notifyListeners();
        rethrow;
      }
    }

    try {
      if (reentrantFromApply) {
        await runWrite();
      } else {
        await _coordinator.withFileLock(file.path, runWrite);
      }
    } finally {
      _isMutatingMetadata = false;
      _flushPendingCoordinatorEvents();
    }
  }

  /// Formats candidate artists using a delimiter that round-trips cleanly with
  /// [artistSplitDelimiters] instead of the filename-only [artistSeparator].
  String formatCandidateTrackArtist(Iterable<String> artists) {
    final unique = <String>[];
    for (final raw in artists) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && !unique.contains(trimmed)) {
        unique.add(trimmed);
      }
    }
    if (unique.isEmpty) return '';
    if (unique.length == 1) return unique.first;

    String separator = AppConstants.internalArtistDisplaySeparator;
    if (!_artistSplitDelimiters.contains(';') &&
        _artistSplitDelimiters.isNotEmpty) {
      String? chosen;
      for (final preferred in const ['/', '／', '；', '、', ',']) {
        if (_artistSplitDelimiters.contains(preferred)) {
          chosen = preferred;
          break;
        }
      }
      final primary = chosen ?? _artistSplitDelimiters.first;
      if (primary == '/') {
        separator = ' / ';
      } else if (primary == ',') {
        separator = ', ';
      } else if (primary == primary.trim() &&
          RegExp(r'^[A-Za-z0-9]|[A-Za-z0-9]$').hasMatch(primary)) {
        separator = ' $primary ';
      } else {
        separator = primary;
      }
    }
    return unique.join(separator);
  }

  /// Builds the default search keyword for the single-track online match dialog.
  String buildInitialOnlineSearchKeyword(AudioFile file) {
    if (file.title.isNotEmpty) {
      return [
        file.title,
        ...file.trackArtistParts.take(2),
      ].where((part) => part.isNotEmpty).join(' ');
    }
    return p.basenameWithoutExtension(file.path).trim();
  }

  /// Builds a structured query when the file has a title tag and no custom
  /// keyword override, or a keyword query for untagged files / manual searches.
  MetadataSearchQuery buildOnlineSearchQuery(
    AudioFile file, {
    String? customKeyword,
  }) {
    final rawMs = file.metadata?.duration?.inMilliseconds;
    final durationMs = (rawMs != null && rawMs > 0) ? rawMs : null;
    final trimmedCustom = customKeyword?.trim();
    if (trimmedCustom != null && trimmedCustom.isNotEmpty) {
      return MetadataSearchQuery(
        title: '',
        durationMs: durationMs,
        customKeyword: trimmedCustom,
      );
    }
    if (file.title.isNotEmpty) {
      return MetadataSearchQuery(
        title: file.title,
        artists: file.trackArtistParts,
        album: file.album,
        durationMs: durationMs,
      );
    }
    return MetadataSearchQuery(
      title: '',
      durationMs: durationMs,
      customKeyword: p.basenameWithoutExtension(file.path).trim(),
    );
  }

  Future<MetadataSearchOutcome> searchOnlineMetadata(
    AudioFile file, {
    String? customKeyword,
    Set<MetadataSourceId>? enabledSources,
  }) {
    final query = buildOnlineSearchQuery(file, customKeyword: customKeyword);
    return _onlineMetadataRepository.searchAll(
      query,
      enabledSources: enabledSources,
    );
  }

  Future<CoverFetchResult> fetchOnlineCoverResult(MetadataCandidate candidate) {
    return _onlineMetadataRepository.fetchCandidateCoverResult(candidate);
  }

  /// Applies only the selected online fields (title / trackArtist / album and
  /// optional cover) while preserving every untouched on-disk and in-memory tag.
  Future<bool> applyOnlineMetadata(
    AudioFile file, {
    String? title,
    String? trackArtist,
    String? album,
    CoverImageData? cover,
    bool updateCover = false,
    CoverSaveTarget coverSaveTarget = CoverSaveTarget.embedded,
  }) async {
    if (_disposed || isBusy || !_files.contains(file)) {
      return false;
    }
    final effectiveUpdateCover = updateCover && cover != null;
    final writeEmbeddedCover =
        effectiveUpdateCover &&
        (coverSaveTarget == CoverSaveTarget.embedded ||
            coverSaveTarget == CoverSaveTarget.both);
    final writeSidecarCover =
        effectiveUpdateCover &&
        (coverSaveTarget == CoverSaveTarget.sidecar ||
            coverSaveTarget == CoverSaveTarget.both);
    final hasAudioTagWrite =
        title != null ||
        trackArtist != null ||
        album != null ||
        writeEmbeddedCover;
    if (!hasAudioTagWrite && !writeSidecarCover) {
      return false;
    }
    _isApplyingOnlineMetadata = true;
    try {
      final lockPaths = <String>[file.path];
      if (writeSidecarCover) {
        final resolvedSidecar = CoverImageService.resolveSidecarCoverTarget(
          file.path,
          naming: _coverSidecarNaming,
          extension: cover.fileExtension,
        );
        lockPaths.add(resolvedSidecar.path);
      }
      return await _coordinator.withFileLocks(
        lockPaths,
        () => runZoned(() async {
          if (!await File(file.path).exists()) {
            throw PathNotFoundException(
              file.path,
              const OSError('File not found', 2),
            );
          }

          if (hasAudioTagWrite) {
            final existingTags = await _readExistingTag(file.path);

            if (_disposed || _isProcessing || !_files.contains(file)) {
              return false;
            }

            final resolvedTitle = title ?? existingTags?.title ?? file.title;
            // Prefer structured multi-value artists already parsed by MetadataService
            // over audiotags' single-value artist getters so secondary artists are
            // never truncated when untouched.
            final existingTrackArtist = file.trackArtist.isNotEmpty
                ? file.trackArtist
                : (existingTags?.trackArtist ?? '');
            final existingAlbumArtist = file.albumArtist.isNotEmpty
                ? file.albumArtist
                : (existingTags?.albumArtist ?? '');
            final resolvedTrackArtist = trackArtist ?? existingTrackArtist;
            final resolvedAlbumArtist = existingAlbumArtist;
            final resolvedAlbum = album ?? existingTags?.album ?? file.album;
            final resolvedTrackNumber =
                (existingTags?.trackNumber ?? file.metadata?.trackNumber)
                    ?.toString() ??
                '';
            final resolvedTrackTotal =
                (existingTags?.trackTotal ?? file.metadata?.trackTotal)
                    ?.toString() ??
                '';
            final resolvedYear =
                (existingTags?.year ?? file.metadata?.year?.year)?.toString() ??
                '';
            final resolvedGenre =
                existingTags?.genre ??
                (file.metadata?.genres ?? const <String>[]).join(', ');

            _preloadedExistingTag = (path: file.path, tag: existingTags);
            try {
              await updateMetadata(
                file,
                title: resolvedTitle,
                trackArtist: resolvedTrackArtist,
                albumArtist: resolvedAlbumArtist,
                album: resolvedAlbum,
                trackNumber: resolvedTrackNumber,
                trackTotal: resolvedTrackTotal,
                year: resolvedYear,
                genre: resolvedGenre,
                comment: file.comment ?? '',
                discNumber: existingTags?.discNumber ?? file.discNumber,
                discTotal: existingTags?.discTotal ?? file.discTotal,
                bpm: existingTags?.bpm ?? file.bpm,
                lyrics: existingTags?.lyrics ?? file.lyrics,
                composer: file.composer,
                lyricist: file.lyricist,
                publisher: file.publisher,
                customTags: file.customTags,
                updateCover: writeEmbeddedCover,
                cover: writeEmbeddedCover ? cover : null,
              );
            } finally {
              _preloadedExistingTag = null;
            }
          }

          if (writeSidecarCover) {
            if (_disposed || _isProcessing || !_files.contains(file)) {
              return false;
            }
            final existingSidecar = await loadSidecarCover(file);
            await saveSidecarCover(
              file,
              cover,
              existingSidecarPath: existingSidecar?.path,
            );
          }
          return true;
        }, zoneValues: {_reentrantLockZoneKey: _pathKey(file.path)}),
      );
    } finally {
      _isApplyingOnlineMetadata = false;
      _flushPendingCoordinatorEvents();
    }
  }

  Future<void> addFiles(List<String> paths) async {
    if (isBusy || paths.isEmpty) return;
    _isProcessing = true;
    _progress = 0;
    notifyListeners();

    try {
      await _ingestPaths(paths);
    } finally {
      _isProcessing = false;
      _progress = 0;
      _flushPendingCoordinatorEvents();
      _safeNotifyListeners();
    }
  }

  Future<void> _ingestPaths(List<String> paths) async {
    final existingKeys = _files.map((f) => _pathKey(f.path)).toSet();
    final newFiles = <AudioFile>[];
    for (final path in paths) {
      final key = _pathKey(path);
      if (!existingKeys.add(key)) continue;
      final file = File(path);
      if (await file.exists()) {
        final stat = await file.stat();
        newFiles.add(
          AudioFile(
            path: path,
            extension: p.extension(path),
            size: stat.size,
            modified: stat.modified,
            artistSplitDelimiters: _artistSplitDelimiters,
          ),
        );
      }
    }

    if (_disposed || newFiles.isEmpty) return;

    _files.addAll(newFiles);
    _sortFiles(_sortCriteria);
    _safeNotifyListeners();

    await _fetchMetadata(newFiles);
  }

  Future<void> _fetchMetadata(List<AudioFile> filesToProcess) async {
    int completed = 0;
    final total = filesToProcess.length;

    for (int i = 0; i < total; i += AppConstants.metadataConcurrency) {
      final chunk = filesToProcess
          .skip(i)
          .take(AppConstants.metadataConcurrency);
      await Future.wait(
        chunk.map((file) async {
          try {
            final metadata = await MetadataService.getMetadata(file.path);
            if (metadata != null) {
              final tagDetails = await MetadataService.getTagDetails(file.path);
              file.metadata = metadata;
              _applyTagArtists(file, tagDetails?.artists);
              _applyExtendedDetails(file, tagDetails);
              file.status = ProcessingStatus.success;
            } else {
              file.status = ProcessingStatus.error;
              file.errorMessage = 'metadataReadFailed';
            }
          } catch (e) {
            debugPrint('Error reading metadata for ${file.path}: $e');
            file.status = ProcessingStatus.error;
            file.errorMessage = e.toString();
          }
          completed++;
          _progress = completed / total;
        }),
      );
      _safeNotifyListeners();
    }

    _sortFiles(_sortCriteria);
    _updateNewFileNames();
    _safeNotifyListeners();
  }

  void removeFile(AudioFile file) {
    if (isBusy) return;
    final targetKey = _pathKey(file.path);
    final before = _files.length;
    _files.removeWhere(
      (f) => identical(f, file) || _pathKey(f.path) == targetKey,
    );
    if (_files.length != before) {
      _updateNewFileNames();
      notifyListeners();
    }
  }

  Future<void> clearFiles() async {
    if (isBusy) return;
    _files = [];
    notifyListeners();
  }

  Future<({int renamed, int failed})> renameAll() async {
    if (isBusy) return (renamed: 0, failed: 0);
    _isProcessing = true;
    _progress = 0;
    notifyListeners();

    try {
      final filesToRename = _files.where(_isRenameCandidate).toList();

      if (filesToRename.isEmpty) {
        _files.removeWhere((f) => f.status == ProcessingStatus.success);
        return (renamed: 0, failed: 0);
      }

      final renameSet = filesToRename.toSet();
      final occupied = <String>{
        for (final f in _files)
          if (!renameSet.contains(f)) _pathKey(f.path),
      };

      var successCount = 0;
      final renamed = <AudioFile>[];
      final stopwatch = Stopwatch()..start();
      for (var i = 0; i < filesToRename.length; i++) {
        final file = filesToRename[i];
        final newName = p.basename(file.newFileName!);
        final targetPath = p.join(p.dirname(file.path), newName);
        final targetKey = _pathKey(targetPath);

        var success = false;
        if (!occupied.contains(targetKey)) {
          occupied.add(targetKey);
          success = await _coordinator.withFileLocks([
            file.path,
            targetPath,
          ], () => FileService.renameFile(file.path, newName));
          if (!success) occupied.remove(targetKey);
        }
        if (_disposed) {
          return (
            renamed: successCount,
            failed: filesToRename.length - successCount,
          );
        }

        if (success) {
          successCount++;
          renamed.add(file);
          file.status = ProcessingStatus.success;
          file.errorMessage = null;
          _coordinator.notifyFileRenamed(file.path, targetPath);
        } else {
          file.status = ProcessingStatus.error;
          file.errorMessage = 'renameFailed';
        }
        _progress = (i + 1) / filesToRename.length;

        // Throttle UI updates to ~60fps (16ms) or update on the last item
        if (stopwatch.elapsedMilliseconds > 16 ||
            i == filesToRename.length - 1) {
          _safeNotifyListeners();
          stopwatch.reset();
        }
      }

      if (renamed.length == filesToRename.length) {
        _files.removeWhere(
          (f) => renamed.contains(f) || f.status == ProcessingStatus.success,
        );
      } else {
        _files.removeWhere(renamed.contains);
      }
      return (
        renamed: successCount,
        failed: filesToRename.length - successCount,
      );
    } finally {
      _isProcessing = false;
      _progress = 0;
      _flushPendingCoordinatorEvents();
      _safeNotifyListeners();
    }
  }

  void _sortFiles(String criteria) {
    switch (criteria) {
      case 'name':
        _files.sort((a, b) {
          final cmp = a.originalFileName.compareTo(b.originalFileName);
          return _sortAscending ? cmp : -cmp;
        });
        return;
      case 'artist':
        _files.sort((a, b) {
          final cmp = a.trackArtist.compareTo(b.trackArtist);
          return _sortAscending ? cmp : -cmp;
        });
        return;
      case 'title':
        _files.sort((a, b) {
          final cmp = a.title.compareTo(b.title);
          return _sortAscending ? cmp : -cmp;
        });
        return;
      case 'size':
        _files.sort((a, b) {
          final cmp = a.size.compareTo(b.size);
          return _sortAscending ? cmp : -cmp;
        });
        return;
      case 'modified':
        _files.sort((a, b) {
          final cmp = a.modified.compareTo(b.modified);
          return _sortAscending ? cmp : -cmp;
        });
        return;
    }
  }

  String? _normalizeText(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _normalizeNullableText(String? value) {
    if (value == null) return null;
    return _normalizeText(value);
  }

  void _applyTagArtists(
    AudioFile file,
    TagArtists? artists, {
    String? fallbackTrackArtist,
    String? fallbackAlbumArtist,
  }) {
    final rawTrack = artists?.rawTrackArtists ?? const <String>[];
    final rawAlbum = artists?.rawAlbumArtists ?? const <String>[];
    final normalizedFallbackTrack = _normalizeNullableText(fallbackTrackArtist);
    final normalizedFallbackAlbum = _normalizeNullableText(fallbackAlbumArtist);

    file.rawTagTrackArtists = rawTrack.isNotEmpty
        ? List<String>.from(rawTrack)
        : (normalizedFallbackTrack != null ? [normalizedFallbackTrack] : null);
    file.rawTagAlbumArtists = rawAlbum.isNotEmpty
        ? List<String>.from(rawAlbum)
        : (normalizedFallbackAlbum != null ? [normalizedFallbackAlbum] : null);

    file.tagTrackArtist = _normalizeNullableText(
      artists?.trackArtist ?? fallbackTrackArtist,
    );
    file.tagAlbumArtist = _normalizeNullableText(
      artists?.albumArtist ?? fallbackAlbumArtist,
    );
  }

  void _applyExtendedDetails(AudioFile file, ExtendedTagDetails? details) {
    if (details == null) return;
    file.discNumber = details.discNumber;
    file.discTotal = details.discTotal;
    file.bpm = details.bpm;
    file.lyrics = _normalizeNullableText(details.lyrics);
    file.composer = _normalizeNullableText(details.composer);
    file.lyricist = _normalizeNullableText(details.lyricist);
    file.publisher = _normalizeNullableText(details.publisher);
    if (file.comment == null || file.comment!.isEmpty) {
      file.comment = _normalizeNullableText(details.comment);
    }
    if (details.customTags.isNotEmpty) {
      file.customTags = Map<String, String>.from(details.customTags);
    }
  }

  int? _parseInt(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }

  DateTime? _parseYear(String value) {
    final number = _parseInt(value);
    if (number == null) return null;
    return DateTime(number);
  }

  List<String> _parseGenres(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return [];
    return trimmed
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  void _handleCoordinatorArtistSplitDelimitersChanged(List<String> delimiters) {
    if (_disposed) return;
    _applyArtistSplitDelimitersLocally(delimiters);
  }

  void _handleCoordinatorLyricsChanged({
    required String filePath,
    String? embeddedLyrics,
  }) {
    if (_disposed || embeddedLyrics == null) return;
    final key = _pathKey(filePath);
    for (final file in _files) {
      if (_pathKey(file.path) == key) {
        file.lyrics = _normalizeNullableText(embeddedLyrics);
        _safeNotifyListeners();
        return;
      }
    }
  }

  void _handleCoordinatorFileReplaced(String oldPath, String newPath) {
    if (_disposed) return;
    if (isBusy) {
      _pendingReplacedFiles.add((oldPath, newPath));
      return;
    }
    _applyFileReplaced(oldPath, newPath);
  }

  void _applyFileReplaced(String oldPath, String newPath) {
    final oldKey = _pathKey(oldPath);
    final newKey = _pathKey(newPath);
    if (oldKey == newKey) {
      for (final file in _files) {
        if (_pathKey(file.path) == oldKey) {
          unawaited(_refreshReplacedFileInPlace(file));
          return;
        }
      }
      return;
    }
    final before = _files.length;
    _files.removeWhere((file) => _pathKey(file.path) == oldKey);
    if (_files.length != before) {
      _updateNewFileNames();
      _safeNotifyListeners();
    }
  }

  Future<void> _refreshReplacedFileInPlace(AudioFile file) async {
    if (_disposed) return;
    try {
      final stat = await File(file.path).stat();
      if (_disposed || stat.type == FileSystemEntityType.notFound) return;
      final metadata = await MetadataService.getMetadata(file.path);
      final details = await MetadataService.getTagDetails(file.path);
      if (_disposed || !_files.contains(file)) return;
      if (metadata != null) {
        file.metadata = metadata;
      }
      if (details != null) {
        _applyTagArtists(file, details.artists);
        _applyExtendedDetails(file, details);
      }
      _updateNewFileNames();
      _safeNotifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _coordinator.removeListener(_coordinatorListener);
    if (_ownsMetadataRepository) {
      _metadataRepository?.close();
    }
    super.dispose();
  }
}
