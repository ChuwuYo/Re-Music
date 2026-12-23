import 'dart:async';

import '../constants.dart';
import 'file_lock_manager.dart';
import 'shared_workspace_preferences.dart';
import 'track_id.dart';
import 'workspace_event.dart';

export 'file_lock_manager.dart';
export 'shared_workspace_preferences.dart';
export 'track_id.dart';
export 'workspace_event.dart';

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

/// Coordinates per-file write serialization, stable [TrackId] tracking, shared
/// workspace preferences, and cross-provider state sync across workbenches.
class FileTaskCoordinator {
  FileTaskCoordinator({
    FileLockManager? lockManager,
    SharedWorkspacePreferences? preferences,
    TrackIdRegistry? trackIds,
  }) : lockManager = lockManager ?? FileLockManager(),
       preferences = preferences ?? SharedWorkspacePreferences(),
       trackIds = trackIds ?? TrackIdRegistry();

  final FileLockManager lockManager;
  final SharedWorkspacePreferences preferences;
  final TrackIdRegistry trackIds;

  final List<FileTaskListener> _listeners = [];
  final StreamController<WorkspaceEvent> _eventController =
      StreamController<WorkspaceEvent>.broadcast();

  /// Broadcast stream of strongly-typed [WorkspaceEvent] mutations.
  Stream<WorkspaceEvent> get events => _eventController.stream;

  FileAddMode get singleFileAddMode => preferences.singleFileAddMode;
  set singleFileAddMode(FileAddMode value) =>
      preferences.singleFileAddMode = value;

  FileAddMode get directoryAddMode => preferences.directoryAddMode;
  set directoryAddMode(FileAddMode value) =>
      preferences.directoryAddMode = value;

  List<String> get artistSplitDelimiters => preferences.artistSplitDelimiters;

  TrackId resolveTrackId(String path) => trackIds.resolve(path);

  bool isFileLocked(String path) => lockManager.isFileLocked(path);

  void addListener(FileTaskListener listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  void removeListener(FileTaskListener listener) {
    _listeners.remove(listener);
  }

  Future<T> withFileLock<T>(String path, Future<T> Function() action) {
    return lockManager.withFileLock(path, action);
  }

  /// Acquires per-file async locks in sorted canonical-key order to prevent
  /// deadlocks when an operation touches two paths (e.g. rename or replace).
  Future<T> withFileLocks<T>(
    Iterable<String> paths,
    Future<T> Function() action,
  ) {
    return lockManager.withFileLocks(paths, action);
  }

  void updateArtistSplitDelimiters(Iterable<String> delimiters) {
    final snapshot = preferences.updateArtistSplitDelimiters(delimiters);
    if (snapshot == null) return;
    _emit(ArtistSplitDelimitersChangedEvent(delimiters: snapshot));
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onArtistSplitDelimitersChanged?.call(snapshot);
    }
  }

  void notifyFileRenamed(String oldPath, String newPath) {
    final trackId = trackIds.remap(oldPath, newPath);
    _emit(
      FileRenamedEvent(oldPath: oldPath, newPath: newPath, trackId: trackId),
    );
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onFileRenamed?.call(oldPath, newPath);
    }
  }

  void notifyFileReplaced(String oldPath, String newPath) {
    final trackId = trackIds.remap(oldPath, newPath);
    _emit(
      FileReplacedEvent(oldPath: oldPath, newPath: newPath, trackId: trackId),
    );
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
    final trackId = trackIds.resolve(filePath);
    final artistsSnapshot = List<String>.unmodifiable(artists);
    final rawArtistsSnapshot = rawArtists == null
        ? null
        : List<String>.unmodifiable(rawArtists);
    _emit(
      MetadataChangedEvent(
        filePath: filePath,
        title: title,
        artists: artistsSnapshot,
        rawArtists: rawArtistsSnapshot,
        album: album,
        embeddedLyrics: embeddedLyrics,
        trackId: trackId,
      ),
    );
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onMetadataChanged?.call(
        filePath: filePath,
        title: title,
        artists: artistsSnapshot,
        rawArtists: rawArtistsSnapshot,
        album: album,
        embeddedLyrics: embeddedLyrics,
      );
    }
  }

  void notifyLyricsChanged({required String filePath, String? embeddedLyrics}) {
    final trackId = trackIds.resolve(filePath);
    _emit(
      LyricsChangedEvent(
        filePath: filePath,
        embeddedLyrics: embeddedLyrics,
        trackId: trackId,
      ),
    );
    for (final listener in List<FileTaskListener>.of(_listeners)) {
      listener.onLyricsChanged?.call(
        filePath: filePath,
        embeddedLyrics: embeddedLyrics,
      );
    }
  }

  void _emit(WorkspaceEvent event) {
    if (!_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  Future<void> dispose() {
    _listeners.clear();
    return _eventController.close();
  }
}
