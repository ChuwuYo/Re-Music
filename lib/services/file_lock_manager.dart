import 'dart:async';

import 'file_service.dart';

/// Deadlock-free per-file async lock manager keyed by canonical file path.
class FileLockManager {
  final Map<String, Future<void>> _tailByKey = {};
  final Map<String, int> _activeCountByKey = {};

  bool isFileLocked(String path) =>
      (_activeCountByKey[FileService.canonicalPathKey(path)] ?? 0) > 0;

  Future<T> withFileLock<T>(String path, Future<T> Function() action) {
    return withFileLocks([path], action);
  }

  /// Acquires per-file async locks in sorted canonical-key order to prevent
  /// deadlocks when an operation touches multiple paths.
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
}
