import 'dart:convert';
import 'dart:io';

import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter/foundation.dart'
    show debugPrint, immutable, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/services/artist_name_service.dart';
import 'package:bragimint/services/file_service.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';
import 'package:bragimint/services/metadata_service.dart';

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

typedef EmbeddedLyricWriter =
    Future<void> Function(String audioFilePath, String formattedText);

/// 歌词本地 I/O 服务：读取内嵌/外挂歌词状态、加载曲目信息、写入内嵌标签或外挂文件。
class LyricsIoService {
  const LyricsIoService({
    @visibleForTesting EmbeddedLyricWriter? embeddedWriter,
  }) : _embeddedWriter = embeddedWriter;

  final EmbeddedLyricWriter? _embeddedWriter;

  static int _tempWriteCounter = 0;

  /// 探测音频文件的本地内嵌歌词和外挂 `.lrc`/`.ttml` 歌词。
  /// 当指定 [sidecarDirectory] 时优先检索该目录，并回退检查音频同目录。
  Future<LocalLyricInspection> inspectLocalLyrics(
    String audioFilePath, {
    bool hasPreloadedEmbeddedLyrics = false,
    String? preloadedEmbeddedLyrics,
    String? sidecarDirectory,
  }) async {
    String? embeddedText;
    if (hasPreloadedEmbeddedLyrics) {
      final raw = preloadedEmbeddedLyrics;
      if (raw != null && raw.trim().isNotEmpty) {
        embeddedText = raw;
      }
    } else {
      try {
        final tag = await at.AudioTags.read(audioFilePath);
        final raw = tag?.lyrics;
        if (raw != null && raw.trim().isNotEmpty) {
          embeddedText = raw;
        }
      } catch (error) {
        debugPrint('Failed to read embedded lyrics for $audioFilePath: $error');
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
    final bytes = await file.readAsBytes();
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
    var text = utf8.decode(bytes, allowMalformed: true);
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

    return LyricTaskItem(
      filePath: audioFilePath,
      fileName: fileName,
      title: title,
      artists: List<String>.unmodifiable(artists),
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
    final same = Platform.isWindows
        ? normalizedCustom.toLowerCase() == normalizedAudio.toLowerCase()
        : normalizedCustom == normalizedAudio;
    return same ? [normalizedCustom] : [normalizedCustom, normalizedAudio];
  }

  /// 按保存载体策略将格式化后的歌词写入音频内嵌标签和/或外挂文件。
  /// 当选择双写（`both`）时先写入音频内嵌标签，成功后再原子写入外挂文件，
  /// 避免音频标签写入失败时外挂文件已被静默覆盖。
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
    String? sidecarDirectory,
  }) async {
    if (saveTarget == LyricSaveTarget.embedded ||
        saveTarget == LyricSaveTarget.both) {
      final writer = _embeddedWriter;
      if (writer != null) {
        await writer(audioFilePath, formattedText);
      } else {
        final existing = await MetadataService.readTagForWrite(audioFilePath);
        final updatedTag = at.Tag(
          title: existing?.title,
          trackArtist: existing?.trackArtist,
          album: existing?.album,
          albumArtist: existing?.albumArtist,
          trackNumber: existing?.trackNumber,
          trackTotal: existing?.trackTotal,
          discNumber: existing?.discNumber,
          discTotal: existing?.discTotal,
          bpm: existing?.bpm,
          lyrics: formattedText,
          year: existing?.year,
          genre: existing?.genre,
          pictures: existing?.pictures ?? const [],
        );
        await MetadataService.writeTag(audioFilePath, updatedTag);
      }
    }

    String? writtenSidecarPath;
    if (saveTarget == LyricSaveTarget.sidecar ||
        saveTarget == LyricSaveTarget.both) {
      writtenSidecarPath = resolveSidecarPath(
        audioFilePath,
        outputFormat,
        sidecarDirectory: sidecarDirectory,
      );
      await _writeTextAtomically(writtenSidecarPath, formattedText);
    }
    return writtenSidecarPath;
  }

  static Future<void> _writeTextAtomically(
    String targetPath,
    String content,
  ) async {
    final parent = File(targetPath).parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final seq = ++_tempWriteCounter;
    final tempPath = '$targetPath.bmlrc.$seq.tmp';
    final tempFile = File(tempPath);
    try {
      await tempFile.writeAsString(content, flush: true);
      await FileService.replaceFileAtomically(tempPath, targetPath);
    } catch (_) {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }
}
