import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../constants.dart';

class FileService {
  static const supportedExtensions = AppConstants.supportedAudioExtensions;

  static String canonicalPathKey(String path) {
    if (path.trim().isEmpty) return '';
    final normalized = p.normalize(p.absolute(path));
    return (Platform.isWindows || Platform.isMacOS)
        ? normalized.toLowerCase()
        : normalized;
  }

  static Future<List<String>> pickFiles({
    List<String>? allowedExtensions,
  }) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions ?? supportedExtensions,
    );
    return files.map((f) => f.path).whereType<String>().toList();
  }

  static Future<String?> pickDirectory() async {
    final uri = await FilePicker.pickDirectory();
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.path;
  }

  /// Opens a native file picker for selecting an executable binary.
  static Future<String?> pickExecutableFile({
    String? dialogTitle,
    String? initialDirectory,
  }) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      initialDirectory: initialDirectory,
      type: Platform.isWindows ? FileType.custom : FileType.any,
      allowedExtensions: Platform.isWindows ? const ['exe'] : null,
    );
    final path = file?.path;
    return (path != null && path.isNotEmpty) ? path : null;
  }

  /// Opens a native file picker for selecting a single cover image.
  static Future<String?> pickImageFile({
    String? dialogTitle,
    String? initialDirectory,
  }) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      initialDirectory: initialDirectory,
      type: FileType.custom,
      allowedExtensions: AppConstants.supportedCoverImageExtensions,
    );
    final path = file?.path;
    return (path != null && path.isNotEmpty) ? path : null;
  }

  /// Opens a native Save As dialog and writes raw [bytes] to the chosen
  /// file path. Returns the saved file path, or `null` when canceled.
  static Future<String?> saveBinaryFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
  }) async {
    String? validInitialDir;
    if (initialDirectory != null && initialDirectory.trim().isNotEmpty) {
      final trimmed = initialDirectory.trim();
      if (await Directory(trimmed).exists()) {
        validInitialDir = trimmed;
      }
    }
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: dialogTitle,
      initialDirectory: validInitialDir,
      windowsOptions: allowedExtensions != null && allowedExtensions.isNotEmpty
          ? WindowsOptions(saveExtensions: allowedExtensions)
          : const WindowsOptions(),
    );
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.path;
  }

  /// Opens a native Save As dialog and writes UTF-8 [content] to the chosen
  /// file path. Returns the saved file path, or `null` when canceled.
  static Future<String?> saveTextFile({
    required String fileName,
    required String content,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
  }) {
    return saveBinaryFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'text/plain; charset=utf-8',
      dialogTitle: dialogTitle,
      initialDirectory: initialDirectory,
      allowedExtensions: allowedExtensions,
    );
  }

  static Future<bool> isDirectory(String path) async {
    return FileSystemEntity.isDirectory(path);
  }

  static Future<List<String>> scanDirectory(
    String dirPath, {
    List<String>? allowedExtensions,
  }) async {
    final dir = Directory(dirPath);
    final files = <String>[];
    final whitelist = (allowedExtensions ?? supportedExtensions)
        .map((extension) => extension.toLowerCase())
        .toSet();

    try {
      if (!await dir.exists()) return files;
    } on FileSystemException catch (e) {
      debugPrint('Unable to check directory ${dir.path}: $e');
      return files;
    }

    final queue = ListQueue<Directory>.of([dir]);
    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      try {
        await for (final entity
            in current.list(recursive: false, followLinks: false).handleError((
              Object error,
              StackTrace stackTrace,
            ) {
              debugPrint(
                'Skipping inaccessible entry in ${current.path}: $error',
              );
            })) {
          if (entity is Directory) {
            queue.add(entity);
          } else if (entity is File) {
            final ext = p
                .extension(entity.path)
                .toLowerCase()
                .replaceAll('.', '');
            if (whitelist.contains(ext)) {
              files.add(entity.path);
            }
          }
        }
      } on FileSystemException catch (e) {
        debugPrint('Skipping inaccessible directory ${current.path}: $e');
      }
    }
    return files;
  }

  static Future<bool> renameFile(String oldPath, String newName) async {
    try {
      final file = File(oldPath);
      final dir = p.dirname(oldPath);
      final safeName = p.basename(newName.trim());
      if (safeName.isEmpty || safeName == '.' || safeName == '..') return false;

      final newPath = p.join(dir, safeName);
      if (oldPath == newPath) return true;

      final targetType = await FileSystemEntity.type(newPath);
      if (targetType != FileSystemEntityType.notFound) {
        final sameFile = await FileSystemEntity.identical(oldPath, newPath);
        if (!sameFile) return false;
        // Handle case-only renames: move aside first so the target name frees up.
        final tempPath = p.join(
          dir,
          '.$safeName.${DateTime.now().microsecondsSinceEpoch}.tmp',
        );
        await file.rename(tempPath);
        try {
          await File(tempPath).rename(newPath);
        } catch (_) {
          await File(tempPath).rename(oldPath);
          rethrow;
        }
        return true;
      }

      await file.rename(newPath);
      return true;
    } catch (e) {
      debugPrint('Error renaming file $oldPath: $e');
      return false;
    }
  }

  static Future<void> replaceFileAtomically(
    String tempPath,
    String targetPath,
  ) async {
    final tempFile = File(tempPath);
    final targetFile = File(targetPath);
    File? backupFile;

    if (!await tempFile.exists()) {
      throw FileSystemException('Temporary file not found', tempPath);
    }

    if (await targetFile.exists()) {
      final backupPath = await _nextAvailableBackupPath(targetPath);
      backupFile = File(backupPath);
      await targetFile.rename(backupPath);
    }

    try {
      await tempFile.rename(targetPath);
    } catch (error) {
      if (backupFile != null && await backupFile.exists()) {
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await backupFile.rename(targetPath);
      }
      rethrow;
    }

    // Target replacement has already committed; never roll back on backup cleanup.
    if (backupFile != null && await backupFile.exists()) {
      try {
        await backupFile.delete();
      } catch (e) {
        debugPrint('Failed to clean up backup file ${backupFile.path}: $e');
      }
    }
  }

  static Future<String> _nextAvailableBackupPath(String targetPath) async {
    final base = '$targetPath.bak';
    var candidate = base;
    var index = 2;
    while (await File(candidate).exists()) {
      candidate = '$base.$index';
      index++;
    }
    return candidate;
  }
}
