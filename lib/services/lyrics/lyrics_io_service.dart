import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show debugPrint, immutable, visibleForTesting;
import 'package:path/path.dart' as p;

import '../../constants.dart';
import '../../models/lyric_task_item.dart';
import '../artist_name_service.dart';
import '../file_service.dart';
import '../metadata_service.dart';
import 'kuwo_lrcx_decryptor.dart';
import 'lyric_parser.dart';

/// 本地音频内嵌与同目录外挂歌词探测结果。
@immutable
class LocalLyricInspection {
  const LocalLyricInspection({
    required this.syncType,
    required this.hasEmbeddedLyric,
    this.sidecarPath,
    this.rawText,
    this.embeddedText,
    this.sidecarText,
    this.hasDecodingWarning = false,
  });

  final LyricSyncType syncType;
  final bool hasEmbeddedLyric;
  final String? sidecarPath;
  final String? rawText;
  final String? embeddedText;
  final String? sidecarText;
  final bool hasDecodingWarning;
}

typedef EmbeddedLyricReader = Future<String?> Function(String audioFilePath);

typedef EmbeddedLyricWriter =
    Future<void> Function(String audioFilePath, String? formattedText);

typedef AtomicFileReplacer =
    Future<void> Function(String sourcePath, String targetPath);

/// 歌词本地 I/O 服务：读取内嵌/外挂歌词状态、加载曲目信息、写入内嵌标签或外挂文件。
class LyricsIoService {
  const LyricsIoService({
    @visibleForTesting EmbeddedLyricReader? embeddedReader,
    @visibleForTesting EmbeddedLyricWriter? embeddedWriter,
    @visibleForTesting AtomicFileReplacer? fileReplacer,
  }) : _embeddedReader = embeddedReader,
       _embeddedWriter = embeddedWriter,
       _fileReplacer = fileReplacer;

  final EmbeddedLyricReader? _embeddedReader;
  final EmbeddedLyricWriter? _embeddedWriter;
  final AtomicFileReplacer? _fileReplacer;

  static int _tempWriteCounter = 0;

  /// 探测音频文件的本地内嵌歌词和外挂 `.lrc`/`.ttml` 歌词。
  /// 当指定 [sidecarDirectory] 时优先检索该目录，并回退检查音频同目录。
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
    bool throwOnReadError = false,
  }) async {
    String? embeddedText;
    if (hasPreloadedEmbeddedLyrics) {
      final raw = preloadedEmbeddedLyrics;
      if (raw != null && raw.trim().isNotEmpty) {
        embeddedText = raw;
      }
    } else {
      try {
        embeddedText = await _readEmbedded(audioFilePath);
      } catch (error) {
        debugPrint('Failed to read embedded lyrics for $audioFilePath: $error');
        if (throwOnReadError) rethrow;
      }
    }

    String? sidecarPath;
    String? sidecarText;
    var sidecarSync = LyricSyncType.none;
    var sidecarDecodingWarning = false;
    final baseName = p.basenameWithoutExtension(audioFilePath);
    final searchDirs = _candidateSidecarDirectories(
      audioFilePath,
      sidecarDirectory: sidecarDirectory,
    );
    for (final dir in searchDirs) {
      for (final ext in AppConstants.supportedSidecarLyricExtensions) {
        final candidate = File(p.join(dir, '$baseName.$ext'));
        if (!await candidate.exists()) continue;
        try {
          final decoded = await _readSidecarText(candidate);
          final content = decoded.text;
          if (content.trim().isEmpty) continue;
          final classified = LyricParser.classifySyncType(content);
          final effective = classified == LyricSyncType.none
              ? LyricSyncType.plain
              : classified;
          if (sidecarPath == null || effective.index > sidecarSync.index) {
            sidecarPath = candidate.path;
            sidecarText = content;
            sidecarSync = effective;
            sidecarDecodingWarning = decoded.hasDecodingWarning;
          }
        } catch (error) {
          debugPrint('Failed to read sidecar lyric ${candidate.path}: $error');
          if (throwOnReadError) rethrow;
        }
      }
      // Configured sidecarDirectory takes precedence over audioDir fallback
      // once any valid sidecar lyric is found in the higher-priority directory.
      if (sidecarPath != null) break;
    }

    var embeddedSync = LyricParser.classifySyncType(embeddedText);
    if (embeddedText != null && embeddedSync == LyricSyncType.none) {
      embeddedSync = LyricSyncType.plain;
    }

    final effectiveSync = embeddedSync.index >= sidecarSync.index
        ? embeddedSync
        : sidecarSync;
    final effectiveRaw = embeddedSync.index >= sidecarSync.index
        ? (embeddedText ?? sidecarText)
        : (sidecarText ?? embeddedText);

    return LocalLyricInspection(
      syncType: effectiveSync,
      hasEmbeddedLyric: embeddedText != null,
      sidecarPath: sidecarPath,
      rawText: effectiveRaw,
      embeddedText: embeddedText,
      sidecarText: sidecarText,
      hasDecodingWarning: sidecarDecodingWarning,
    );
  }

  /// 读取任意外部歌词文件（支持 UTF-8 / UTF-8 BOM / UTF-16 LE & BE BOM），
  /// 并在存在解码替换字符（`\uFFFD`）时标记 [hasDecodingWarning]。
  Future<({String text, bool hasDecodingWarning})> readLyricFile(
    String filePath,
  ) {
    return _readSidecarText(File(filePath));
  }

  static Future<({String text, bool hasDecodingWarning})> _readSidecarText(
    File file,
  ) async {
    final length = await file.length();
    if (length > AppConstants.lyricTextMaxBytes) {
      throw FormatException(
        'Lyric file exceeds maximum size of ${AppConstants.lyricTextMaxBytes} bytes',
      );
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > AppConstants.lyricTextMaxBytes) {
      throw FormatException(
        'Lyric file exceeds maximum size of ${AppConstants.lyricTextMaxBytes} bytes',
      );
    }
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        final hasOddTrailingByte = (bytes.length - 2).isOdd;
        final units = <int>[];
        for (var i = 2; i + 1 < bytes.length; i += 2) {
          units.add(bytes[i] | (bytes[i + 1] << 8));
        }
        final text = String.fromCharCodes(units);
        return (
          text: text,
          hasDecodingWarning: hasOddTrailingByte || text.contains('\uFFFD'),
        );
      }
      if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        final hasOddTrailingByte = (bytes.length - 2).isOdd;
        final units = <int>[];
        for (var i = 2; i + 1 < bytes.length; i += 2) {
          units.add((bytes[i] << 8) | bytes[i + 1]);
        }
        final text = String.fromCharCodes(units);
        return (
          text: text,
          hasDecodingWarning: hasOddTrailingByte || text.contains('\uFFFD'),
        );
      }
    }
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      final gbDecoded = Platform.isWindows
          ? KuwoLrcxDecryptor.decodeWindowsGb18030(bytes, allowMalformed: false)
          : null;
      text = gbDecoded ?? utf8.decode(bytes, allowMalformed: true);
    }
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    return (text: text, hasDecodingWarning: text.contains('\uFFFD'));
  }

  /// 读取单首音频的元数据与本地歌词状态，构建 [LyricTaskItem]。
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    String? sidecarDirectory,
  }) async {
    final fileName = p.basename(audioFilePath);
    final metadata = await MetadataService.getMetadata(audioFilePath);
    final details = await MetadataService.getTagDetails(audioFilePath);
    final inspection = await inspectLocalLyrics(
      audioFilePath,
      hasPreloadedEmbeddedLyrics: details != null,
      preloadedEmbeddedLyrics: details?.lyrics,
      sidecarDirectory: sidecarDirectory,
    );

    final title = (metadata?.title ?? '').trim().isNotEmpty
        ? metadata!.title!.trim()
        : p.basenameWithoutExtension(fileName);
    final album = (metadata?.album ?? '').trim();
    final durationMs = metadata?.duration?.inMilliseconds;

    final rawArtistSources = <String?>[
      ...?details?.artists?.rawTrackArtists,
      details?.artists?.trackArtist,
      metadata?.artist,
    ];
    final artists = ArtistNameService.mergeArtistSources(
      rawValues: rawArtistSources,
      delimiters: artistSplitDelimiters,
    );

    final rawArtistValues = rawArtistSources
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();

    return LyricTaskItem(
      filePath: audioFilePath,
      fileName: fileName,
      title: title,
      artists: List<String>.unmodifiable(artists),
      rawArtists: rawArtistValues.isEmpty
          ? null
          : List<String>.unmodifiable(rawArtistValues),
      album: album,
      durationMs: durationMs != null && durationMs > 0 ? durationMs : null,
      localSyncType: inspection.syncType,
      hasEmbeddedLyric: inspection.hasEmbeddedLyric,
      sidecarPath: inspection.sidecarPath,
      existingLyricsText: inspection.rawText,
      hasDecodingWarning: inspection.hasDecodingWarning,
      status: LyricItemStatus.idle,
    );
  }

  /// 计算外挂歌词文件路径（[sidecarDirectory] 为空时默认保存在音频同目录）。
  String resolveSidecarPath(
    String audioFilePath,
    LyricOutputFormat outputFormat, {
    String? sidecarDirectory,
  }) {
    final ext = outputFormat == LyricOutputFormat.ttml ? 'ttml' : 'lrc';
    final customDir = sidecarDirectory?.trim();
    if (customDir != null && customDir.isNotEmpty) {
      return p.join(
        customDir,
        '${p.basenameWithoutExtension(audioFilePath)}.$ext',
      );
    }
    return '${p.withoutExtension(audioFilePath)}.$ext';
  }

  static List<String> _candidateSidecarDirectories(
    String audioFilePath, {
    String? sidecarDirectory,
  }) {
    final audioDir = p.dirname(audioFilePath);
    final customDir = sidecarDirectory?.trim();
    if (customDir == null || customDir.isEmpty) {
      return [audioDir];
    }
    final normalizedCustom = p.normalize(customDir);
    final normalizedAudio = p.normalize(audioDir);
    final same =
        FileService.canonicalPathKey(normalizedCustom) ==
        FileService.canonicalPathKey(normalizedAudio);
    return same ? [normalizedCustom] : [normalizedCustom, normalizedAudio];
  }

  /// 按保存载体策略将格式化后的歌词写入音频内嵌标签和/或外挂文件。
  /// 当选择双写（`both`）时先预写入外挂临时文件，再写入音频内嵌标签，最后原子提交外挂文件，
  /// 避免外挂目录不可写时污染音频标签，也避免内嵌失败时覆盖既有外挂文件。
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  }) async {
    if (saveTarget == LyricSaveTarget.both) {
      final writtenSidecarPath = resolveSidecarPath(
        audioFilePath,
        outputFormat,
        sidecarDirectory: sidecarDirectory,
      );
      final stagedTemp = await _stageTempTextFile(
        writtenSidecarPath,
        formattedText,
      );
      var canRollbackEmbedded = false;
      String? previousEmbedded;
      try {
        previousEmbedded = await _readEmbedded(audioFilePath);
        canRollbackEmbedded = true;
      } catch (error) {
        debugPrint(
          'Failed to snapshot embedded lyrics before both-mode write for $audioFilePath: $error',
        );
      }
      try {
        await _writeEmbedded(audioFilePath, formattedText);
      } catch (_) {
        await _bestEffortDelete(stagedTemp);
        rethrow;
      }
      try {
        await _replaceFileAtomically(stagedTemp.path, writtenSidecarPath);
      } catch (error) {
        await _bestEffortDelete(stagedTemp);
        if (canRollbackEmbedded) {
          var rolledBack = false;
          try {
            await _writeEmbedded(audioFilePath, previousEmbedded);
            rolledBack = true;
          } catch (rollbackError) {
            debugPrint(
              'Failed to roll back embedded lyrics for $audioFilePath: $rollbackError',
            );
            String? verifiedEmbedded;
            var verified = false;
            try {
              verifiedEmbedded = await _readEmbedded(audioFilePath);
              verified = true;
            } catch (verifyError) {
              debugPrint(
                'Failed to verify embedded lyrics after rollback failure for $audioFilePath: $verifyError',
              );
            }
            if (!verified) {
              throw LyricPartialSaveException(error, embeddedSaved: false);
            }
            if (verifiedEmbedded == previousEmbedded) {
              rolledBack = true;
            } else {
              final expectedNew = formattedText.trim().isNotEmpty
                  ? formattedText
                  : null;
              if (verifiedEmbedded != expectedNew) {
                throw LyricPartialSaveException(error, embeddedSaved: false);
              }
            }
          }
          if (rolledBack) {
            rethrow;
          }
        }
        throw LyricPartialSaveException(error, embeddedSaved: true);
      }
      return writtenSidecarPath;
    }

    if (saveTarget == LyricSaveTarget.embedded) {
      await _writeEmbedded(audioFilePath, formattedText);
      return null;
    }

    final writtenSidecarPath = resolveSidecarPath(
      audioFilePath,
      outputFormat,
      sidecarDirectory: sidecarDirectory,
    );
    await _writeTextAtomically(writtenSidecarPath, formattedText);
    return writtenSidecarPath;
  }

  Future<String?> _readEmbedded(String audioFilePath) {
    final reader = _embeddedReader;
    return reader != null
        ? reader(audioFilePath)
        : MetadataService.readEmbeddedLyrics(audioFilePath);
  }

  Future<void> _writeEmbedded(
    String audioFilePath,
    String? formattedText,
  ) async {
    final writer = _embeddedWriter;
    if (writer != null) {
      await writer(audioFilePath, formattedText);
    } else {
      await MetadataService.writeEmbeddedLyrics(audioFilePath, formattedText);
    }
  }

  Future<void> _replaceFileAtomically(String sourcePath, String targetPath) {
    final replacer = _fileReplacer;
    return replacer != null
        ? replacer(sourcePath, targetPath)
        : FileService.replaceFileAtomically(sourcePath, targetPath);
  }

  static Future<File> _stageTempTextFile(
    String targetPath,
    String content,
  ) async {
    final parent = File(targetPath).parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final seq = ++_tempWriteCounter;
    final tempFile = File('$targetPath.bmlrc.$seq.tmp');
    try {
      await tempFile.writeAsString(content, flush: true);
      return tempFile;
    } catch (_) {
      await _bestEffortDelete(tempFile);
      rethrow;
    }
  }

  static Future<void> _bestEffortDelete(File file) async {
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _writeTextAtomically(String targetPath, String content) async {
    final tempFile = await _stageTempTextFile(targetPath, content);
    try {
      await _replaceFileAtomically(tempFile.path, targetPath);
    } catch (_) {
      await _bestEffortDelete(tempFile);
      rethrow;
    }
  }
}

class LyricPartialSaveException implements Exception {
  const LyricPartialSaveException(this.cause, {this.embeddedSaved = true});

  final Object cause;
  final bool embeddedSaved;

  @override
  String toString() => '$cause';
}
