part of 'audio_provider.dart';

extension AudioProviderFileOps on AudioProvider {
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
    return _runProcessing(() async {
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
    });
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

  Future<void> addFiles(List<String> paths) async {
    if (isBusy || paths.isEmpty) return;
    await _runProcessing(() => _ingestPaths(paths));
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
      _safeNotifyListeners();
    }
  }

  Future<void> clearFiles() async {
    if (isBusy) return;
    _files = [];
    _safeNotifyListeners();
  }

  Future<({int renamed, int failed})> renameAll() async {
    if (isBusy) return (renamed: 0, failed: 0);
    return _runProcessing(() async {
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
        if (_disposed) {
          return (
            renamed: successCount,
            failed: filesToRename.length - successCount,
          );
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
    });
  }

  void _sortFiles(String criteria) {
    _files.sort((a, b) {
      final cmp = switch (criteria) {
        'artist' => a.trackArtist.compareTo(b.trackArtist),
        'title' => a.title.compareTo(b.title),
        'size' => a.size.compareTo(b.size),
        'modified' => a.modified.compareTo(b.modified),
        _ => a.originalFileName.compareTo(b.originalFileName),
      };
      return _sortAscending ? cmp : -cmp;
    });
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
}
