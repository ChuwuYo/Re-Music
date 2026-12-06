import 'dart:io';

import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_task_item.dart';
import 'package:bragimint/services/artist_name_service.dart';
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
  });

  final LyricSyncType syncType;
  final bool hasEmbeddedLyric;
  final String? sidecarPath;
  final String? rawText;
}

/// 歌词本地 I/O 服务：读取内嵌/外挂歌词状态、加载曲目信息、写入内嵌标签或外挂文件。
class LyricsIoService {
  const LyricsIoService();

  /// 探测音频文件的本地内嵌歌词和同目录同名 `.lrc`/`.ttml` 外挂歌词。
  Future<LocalLyricInspection> inspectLocalLyrics(String audioFilePath) async {
    String? embeddedText;
    try {
      final tag = await at.AudioTags.read(audioFilePath);
      final raw = tag?.lyrics;
      if (raw != null && raw.trim().isNotEmpty) {
        embeddedText = raw;
      }
    } catch (error) {
      debugPrint('Failed to read embedded lyrics for $audioFilePath: $error');
    }

    String? sidecarPath;
    String? sidecarText;
    final stem = p.withoutExtension(audioFilePath);
    for (final ext in AppConstants.supportedSidecarLyricExtensions) {
      final candidate = File('$stem.$ext');
      if (await candidate.exists()) {
        try {
          final content = await candidate.readAsString();
          if (content.trim().isNotEmpty) {
            sidecarPath = candidate.path;
            sidecarText = content;
            break;
          }
        } catch (error) {
          debugPrint('Failed to read sidecar lyric ${candidate.path}: $error');
        }
      }
    }

    final embeddedSync = LyricParser.classifySyncType(embeddedText);
    final sidecarSync = LyricParser.classifySyncType(sidecarText);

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
    );
  }

  /// 读取单首音频的元数据与本地歌词状态，构建 [LyricTaskItem]。
  Future<LyricTaskItem> loadTrackItem(
    String audioFilePath, {
    List<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
  }) async {
    final fileName = p.basename(audioFilePath);
    final metadata = await MetadataService.getMetadata(audioFilePath);
    final details = await MetadataService.getTagDetails(audioFilePath);
    final inspection = await inspectLocalLyrics(audioFilePath);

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
      status: LyricItemStatus.idle,
    );
  }

  /// 计算同目录外挂歌词文件路径。
  String resolveSidecarPath(
    String audioFilePath,
    LyricOutputFormat outputFormat,
  ) {
    final ext = outputFormat == LyricOutputFormat.ttml ? 'ttml' : 'lrc';
    return '${p.withoutExtension(audioFilePath)}.$ext';
  }

  /// 按保存载体策略将格式化后的歌词写入音频内嵌标签和/或同目录外挂文件。
  Future<String?> writeLyrics({
    required String audioFilePath,
    required String formattedText,
    required LyricSaveTarget saveTarget,
    required LyricOutputFormat outputFormat,
  }) async {
    if (saveTarget == LyricSaveTarget.embedded ||
        saveTarget == LyricSaveTarget.both) {
      final existing = await at.AudioTags.read(audioFilePath);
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

    String? writtenSidecarPath;
    if (saveTarget == LyricSaveTarget.sidecar ||
        saveTarget == LyricSaveTarget.both) {
      writtenSidecarPath = resolveSidecarPath(audioFilePath, outputFormat);
      await File(writtenSidecarPath).writeAsString(formattedText);
    }
    return writtenSidecarPath;
  }
}
