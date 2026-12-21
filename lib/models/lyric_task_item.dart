import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';

/// 歌词工作台中的单首音频任务项。
@immutable
class LyricTaskItem {
  const LyricTaskItem({
    required this.filePath,
    required this.fileName,
    required this.title,
    this.artists = const [],
    this.rawArtists,
    this.album = '',
    this.durationMs,
    this.localSyncType = LyricSyncType.none,
    this.hasEmbeddedLyric = false,
    this.sidecarPath,
    this.existingLyricsText,
    this.hasDecodingWarning = false,
    this.status = LyricItemStatus.idle,
    this.matchedSource,
    this.matchedScore,
    this.fetchedDocument,
    this.errorMessage,
  });

  final String filePath;
  final String fileName;
  final String title;
  final List<String> artists;
  final List<String>? rawArtists;
  final String album;
  final int? durationMs;

  final LyricSyncType localSyncType;
  final bool hasEmbeddedLyric;
  final String? sidecarPath;
  final String? existingLyricsText;
  final bool hasDecodingWarning;

  final LyricItemStatus status;
  final LyricSourceId? matchedSource;
  final double? matchedScore;
  final LyricDocument? fetchedDocument;
  final String? errorMessage;

  String get displayTitle => title.trim().isNotEmpty
      ? title.trim()
      : p.basenameWithoutExtension(fileName);

  String get displayArtist => artists
      .where((a) => a.trim().isNotEmpty)
      .join(AppConstants.internalArtistDisplaySeparator);

  LyricSyncType get effectiveSyncType => localSyncType;

  LyricTaskItem copyWith({
    String? filePath,
    String? fileName,
    String? title,
    List<String>? artists,
    List<String>? rawArtists,
    bool clearRawArtists = false,
    String? album,
    int? durationMs,
    LyricSyncType? localSyncType,
    bool? hasEmbeddedLyric,
    String? sidecarPath,
    bool clearSidecarPath = false,
    String? existingLyricsText,
    bool clearExistingLyricsText = false,
    bool? hasDecodingWarning,
    LyricItemStatus? status,
    LyricSourceId? matchedSource,
    bool clearMatchedSource = false,
    double? matchedScore,
    bool clearMatchedScore = false,
    LyricDocument? fetchedDocument,
    bool clearFetchedDocument = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return LyricTaskItem(
      filePath: filePath ?? this.filePath,
      fileName: fileName ?? this.fileName,
      title: title ?? this.title,
      artists: artists ?? this.artists,
      rawArtists: clearRawArtists ? null : (rawArtists ?? this.rawArtists),
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      localSyncType: localSyncType ?? this.localSyncType,
      hasEmbeddedLyric: hasEmbeddedLyric ?? this.hasEmbeddedLyric,
      sidecarPath: clearSidecarPath ? null : (sidecarPath ?? this.sidecarPath),
      existingLyricsText: clearExistingLyricsText
          ? null
          : (existingLyricsText ?? this.existingLyricsText),
      hasDecodingWarning: hasDecodingWarning ?? this.hasDecodingWarning,
      status: status ?? this.status,
      matchedSource: clearMatchedSource
          ? null
          : (matchedSource ?? this.matchedSource),
      matchedScore: clearMatchedScore
          ? null
          : (matchedScore ?? this.matchedScore),
      fetchedDocument: clearFetchedDocument
          ? null
          : (fetchedDocument ?? this.fetchedDocument),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricTaskItem &&
            other.filePath == filePath &&
            other.fileName == fileName &&
            other.title == title &&
            listEquals(other.artists, artists) &&
            listEquals(other.rawArtists, rawArtists) &&
            other.album == album &&
            other.durationMs == durationMs &&
            other.localSyncType == localSyncType &&
            other.hasEmbeddedLyric == hasEmbeddedLyric &&
            other.sidecarPath == sidecarPath &&
            other.existingLyricsText == existingLyricsText &&
            other.hasDecodingWarning == hasDecodingWarning &&
            other.status == status &&
            other.matchedSource == matchedSource &&
            other.matchedScore == matchedScore &&
            other.fetchedDocument == fetchedDocument &&
            other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    filePath,
    fileName,
    title,
    Object.hashAll(artists),
    rawArtists == null ? null : Object.hashAll(rawArtists!),
    album,
    durationMs,
    localSyncType,
    hasEmbeddedLyric,
    sidecarPath,
    existingLyricsText,
    hasDecodingWarning,
    status,
    matchedSource,
    matchedScore,
    fetchedDocument,
    errorMessage,
  );
}
