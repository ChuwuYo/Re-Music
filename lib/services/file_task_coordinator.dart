import 'dart:async';

import 'package:flutter/foundation.dart';

import '../constants.dart';
import 'file_service.dart';

/// Listener interface for cross-workbench file and metadata mutations.
class FileTaskListener {
  const FileTaskListener({
    this.onFileRenamed,
    this.onFileReplaced,
    this.onMetadataChanged,
    this.onLyricsChanged,
    this.onArtistSplitDelimitersChanged,
  });

  final void Function(String oldPath, String newPath)? onFileRenamed;
  final void Function(String oldPath, String newPath)? onFileReplaced;
  final void Function({
    required String filePath,
    required String title,
    required List<String> artists,
    List<String>? rawArtists,
    required String album,
    String? embeddedLyrics,
  })?
  onMetadataChanged;
  final void Function({required String filePath, String? embeddedLyrics})?
  onLyricsChanged;
  final void Function(List<String> delimiters)? onArtistSplitDelimitersChanged;
}

/// Coordinates per-file write serialization and cross-provider state sync
/// across [AudioProvider], [LyricsProvider], and [TranscodeProvider].
class FileTaskCoordinator {
  final Map<String, Future<void>> _tailByKey = {};
  final Map<String, int> _activeCountByKey = {};
  final List<FileTaskListener> _listeners = [];

  FileAddMode singleFileAddMode = AppConstants.defaultSingleFileAddMode;
  FileAddMode directoryAddMode = AppConstants.defaultDirectoryAddMode;
  List<String> _artistSplitDelimiters = List<String>.from(
    AppConstants.defaultArtistSplitDelimiters,
  );

  List<String> get artistSplitDelimiters =>
      List<String>.unmodifiable(_artistSplitDelimiters);

  bool isFileLocked(String path) =>
      (_activeCountByKey[FileService.canonicalPathKey(path)] ?? 0) > 0;

  void addListener(FileTaskListener listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  void removeListener(FileTaskListener listener) {
    _listeners.remove(listener);
  }

  Future<T> withFileLock<T>(String path, Future<T> Function() action) {
    return withFileLocks([path], action);
  }

  /// Acquires per-file async locks in sorted canonical-key order to prevent
  /// deadlocks when an operation touches two paths (e.g. rename or replace).
  Future<T> withFileLocks<T>(
    Iterable<String> paths,
    Future<T> Function() action,
  ) {
    final keys =
        paths
            .where((path) => path.trim().isNotEmpty)
            .map(FileService.canonicalPathKey)
            .toSet()
            .toList()
          ..sort();
    if (keys.isEmpty) {
      return action();
    }
    return _acquireKeys(keys, 0, action);
  }

  Future<T> _acquireKeys<T>(
    List<String> keys,
    int index,
    Future<T> Function() action,
  ) async {
    if (index >= keys.length) {
      return await action();
    }
    final key = keys[index];
    final previous = _tailByKey[key];
    final gate = Completer<void>();
    _tailByKey[key] = gate.future;
    _activeCountByKey[key] = (_activeCountByKey[key] ?? 0) + 1;

    try {
      if (previous != null) {
        await previous;
      }
      return await _acquireKeys(keys, index + 1, action);
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
      final nextCount = (_activeCountByKey[key] ?? 1) - 1;
      if (nextCount <= 0) {
        _activeCountByKey.remove(key);
        if (identical(_tailByKey[key], gate.future)) {
          _tailByKey.remove(key);
        }
      } else {
        _activeCountByKey[key] = nextCount;
      }
    }
  }

  void updateArtistSplitDelimiters(Iterable<String> delimiters) {
    final sanitized = AppConstants.sanitizeArtistSplitDelimiters(delimiters);
    if (listEquals(_artistSplitDelimiters, sanitized)) return;
    _artistSplitDelimiters = sanitized;
    final snapshot = List<String>.unmodifiable(_artistSplitDelimiters);
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onArtistSplitDelimitersChanged?.call(snapshot);
    }
  }

  void notifyFileRenamed(String oldPath, String newPath) {
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onFileRenamed?.call(oldPath, newPath);
    }
  }

  void notifyFileReplaced(String oldPath, String newPath) {
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onFileReplaced?.call(oldPath, newPath);
    }
  }

  void notifyMetadataChanged({
    required String filePath,
    required String title,
    required List<String> artists,
    List<String>? rawArtists,
    required String album,
    String? embeddedLyrics,
  }) {
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onMetadataChanged?.call(
        filePath: filePath,
        title: title,
        artists: artists,
        rawArtists: rawArtists,
        album: album,
        embeddedLyrics: embeddedLyrics,
      );
    }
  }

  void notifyLyricsChanged({required String filePath, String? embeddedLyrics}) {
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onLyricsChanged?.call(
        filePath: filePath,
        embeddedLyrics: embeddedLyrics,
      );
    }
  }
}
