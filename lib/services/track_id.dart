import 'file_service.dart';

/// Stable in-memory identifier for a track across renames and replacements.
extension type const TrackId(String value) {
  bool get isValid => value.isNotEmpty;
}

/// Allocates and tracks unique in-memory [TrackId] values per canonical path.
class TrackIdRegistry {
  int _nextId = 1;
  final Map<String, TrackId> _idByKey = {};

  /// Returns the existing [TrackId] for [path], or allocates a new one.
  TrackId resolve(String path) {
    final key = FileService.canonicalPathKey(path);
    return _idByKey.putIfAbsent(key, () => TrackId('track_${_nextId++}'));
  }

  /// Looks up the [TrackId] for [path] without allocating a new one.
  TrackId? lookup(String path) =>
      _idByKey[FileService.canonicalPathKey(path)];

  /// Transfers an existing [TrackId] when a file is renamed or replaced.
  TrackId remap(String oldPath, String newPath) {
    final oldKey = FileService.canonicalPathKey(oldPath);
    final newKey = FileService.canonicalPathKey(newPath);
    final existing = _idByKey.remove(oldKey) ?? TrackId('track_${_nextId++}');
    _idByKey[newKey] = existing;
    return existing;
  }

  /// Removes the tracked mapping for [path].
  void remove(String path) {
    _idByKey.remove(FileService.canonicalPathKey(path));
  }

  void clear() {
    _idByKey.clear();
  }
}
