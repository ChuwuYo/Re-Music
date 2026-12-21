import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;
import '../constants.dart';
import '../services/artist_name_service.dart';

class AudioFile {
  final String path;
  final String extension;
  final int size;
  final DateTime modified;
  AudioMetadata? metadata;
  String? tagTrackArtist;
  String? tagAlbumArtist;
  List<String>? rawTagTrackArtists;
  List<String>? rawTagAlbumArtists;
  List<String> artistSplitDelimiters;
  String? comment;
  int? discNumber;
  int? discTotal;
  double? bpm;
  String? lyrics;
  String? composer;
  String? lyricist;
  String? publisher;
  Map<String, String> customTags;
  String? newFileName;
  ProcessingStatus status;
  String? errorMessage;

  AudioFile({
    required this.path,
    required this.extension,
    required this.size,
    required this.modified,
    this.metadata,
    this.tagTrackArtist,
    this.tagAlbumArtist,
    List<String>? rawTagTrackArtists,
    List<String>? rawTagAlbumArtists,
    List<String>? artistSplitDelimiters,
    this.comment,
    this.discNumber,
    this.discTotal,
    this.bpm,
    this.lyrics,
    this.composer,
    this.lyricist,
    this.publisher,
    Map<String, String>? customTags,
    this.newFileName,
    this.status = ProcessingStatus.pending,
    this.errorMessage,
  }) : rawTagTrackArtists = rawTagTrackArtists != null
           ? List<String>.from(rawTagTrackArtists)
           : null,
       rawTagAlbumArtists = rawTagAlbumArtists != null
           ? List<String>.from(rawTagAlbumArtists)
           : null,
       artistSplitDelimiters = artistSplitDelimiters != null
           ? List<String>.from(artistSplitDelimiters)
           : List<String>.from(AppConstants.defaultArtistSplitDelimiters),
       customTags = customTags != null
           ? Map<String, String>.from(customTags)
           : {};

  String get originalFileName => p.basename(path);

  List<String> get _explicitTrackArtistParts {
    if (rawTagTrackArtists != null) {
      return ArtistNameService.splitArtistValues(
        rawTagTrackArtists!,
        delimiters: artistSplitDelimiters,
      );
    }
    return ArtistNameService.splitArtists(
      tagTrackArtist,
      delimiters: artistSplitDelimiters,
    );
  }

  List<String> get _explicitAlbumArtistParts {
    if (rawTagAlbumArtists != null) {
      return ArtistNameService.splitArtistValues(
        rawTagAlbumArtists!,
        delimiters: artistSplitDelimiters,
      );
    }
    return ArtistNameService.splitArtists(
      tagAlbumArtist,
      delimiters: artistSplitDelimiters,
    );
  }

  List<String> get trackArtistParts {
    final explicitTrack = _explicitTrackArtistParts;
    if (explicitTrack.isNotEmpty) return explicitTrack;

    final parsedParts = ArtistNameService.splitArtists(
      metadata?.artist,
      delimiters: artistSplitDelimiters,
    );
    final explicitAlbum = _explicitAlbumArtistParts;
    if (explicitAlbum.isNotEmpty &&
        ArtistNameService.joinArtists(parsedParts) ==
            ArtistNameService.joinArtists(explicitAlbum)) {
      return const [];
    }
    return parsedParts;
  }

  List<String> get albumArtistParts {
    final explicitAlbum = _explicitAlbumArtistParts;
    if (explicitAlbum.isNotEmpty) return explicitAlbum;

    final parsedParts = ArtistNameService.splitArtists(
      metadata?.artist,
      delimiters: artistSplitDelimiters,
    );
    final explicitTrack = _explicitTrackArtistParts;
    if (explicitTrack.isNotEmpty &&
        parsedParts.isNotEmpty &&
        ArtistNameService.joinArtists(parsedParts) !=
            ArtistNameService.joinArtists(explicitTrack)) {
      return parsedParts;
    }
    return const [];
  }

  List<String> get performerParts {
    final list = metadata?.performers ?? const <String>[];
    return ArtistNameService.splitArtistValues(
      list,
      delimiters: artistSplitDelimiters,
    );
  }

  List<String> get namingArtistParts {
    final primary = trackArtistParts;
    if (primary.isNotEmpty) return primary;

    final guest = performerParts;
    if (guest.isNotEmpty) return guest;

    return albumArtistParts;
  }

  String get trackArtist => ArtistNameService.joinArtists(trackArtistParts);

  String get albumArtist => ArtistNameService.joinArtists(albumArtistParts);

  String get performers => ArtistNameService.joinArtists(performerParts);

  /// Backward compatibility for existing UI/sort logic.
  String get artist => trackArtist;

  /// Artist source for renaming: track artist > performers > album artist.
  String get namingArtist => ArtistNameService.joinArtists(namingArtistParts);

  String get title => (metadata?.title ?? '').trim();

  String get album => (metadata?.album ?? '').trim();

  String get track => (metadata?.trackNumber?.toString() ?? '').trim();
}
