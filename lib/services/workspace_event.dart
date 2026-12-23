import 'track_id.dart';

/// Strongly-typed events published across workbenches by [FileTaskCoordinator].
sealed class WorkspaceEvent {
  const WorkspaceEvent();
}

final class FileRenamedEvent extends WorkspaceEvent {
  const FileRenamedEvent({
    required this.oldPath,
    required this.newPath,
    this.trackId,
  });

  final String oldPath;
  final String newPath;
  final TrackId? trackId;
}

final class FileReplacedEvent extends WorkspaceEvent {
  const FileReplacedEvent({
    required this.oldPath,
    required this.newPath,
    this.trackId,
  });

  final String oldPath;
  final String newPath;
  final TrackId? trackId;
}

final class MetadataChangedEvent extends WorkspaceEvent {
  const MetadataChangedEvent({
    required this.filePath,
    required this.title,
    required this.artists,
    this.rawArtists,
    required this.album,
    this.embeddedLyrics,
    this.trackId,
  });

  final String filePath;
  final String title;
  final List<String> artists;
  final List<String>? rawArtists;
  final String album;
  final String? embeddedLyrics;
  final TrackId? trackId;
}

final class LyricsChangedEvent extends WorkspaceEvent {
  const LyricsChangedEvent({
    required this.filePath,
    this.embeddedLyrics,
    this.trackId,
  });

  final String filePath;
  final String? embeddedLyrics;
  final TrackId? trackId;
}

final class ArtistSplitDelimitersChangedEvent extends WorkspaceEvent {
  const ArtistSplitDelimitersChangedEvent({required this.delimiters});

  final List<String> delimiters;
}
