import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/providers/audio_provider.dart';
import 'package:bragimint/services/cover_image_service.dart';

class CapturedMetadataUpdate {
  const CapturedMetadataUpdate({
    required this.file,
    required this.title,
    required this.trackArtist,
    required this.albumArtist,
    required this.album,
    required this.trackNumber,
    required this.trackTotal,
    required this.year,
    required this.genre,
    required this.comment,
    required this.language,
    required this.discNumber,
    required this.discTotal,
    required this.bpm,
    required this.lyrics,
    required this.composer,
    required this.lyricist,
    required this.publisher,
    required this.customTags,
    required this.updateCover,
    required this.cover,
  });

  final AudioFile file;
  final String title;
  final String trackArtist;
  final String albumArtist;
  final String album;
  final String trackNumber;
  final String trackTotal;
  final String year;
  final String genre;
  final String comment;
  final String? language;
  final int? discNumber;
  final int? discTotal;
  final double? bpm;
  final String? lyrics;
  final String? composer;
  final String? lyricist;
  final String? publisher;
  final Map<String, String>? customTags;
  final bool updateCover;
  final CoverImageData? cover;
}

class RecordingAudioProvider extends AudioProvider {
  RecordingAudioProvider({super.readExistingTag});

  CapturedMetadataUpdate? lastUpdate;
  int updateCallCount = 0;

  /// Error thrown by [updateMetadata] after recording the call.
  /// Persists across subsequent calls until cleared.
  Object? updateError;
  Future<void> Function(CapturedMetadataUpdate update)? onUpdateMetadata;

  @override
  Future<void> updateMetadata(
    AudioFile file, {
    required String title,
    required String trackArtist,
    required String albumArtist,
    required String album,
    required String trackNumber,
    required String trackTotal,
    required String year,
    required String genre,
    required String comment,
    String? language,
    int? discNumber,
    int? discTotal,
    double? bpm,
    String? lyrics,
    String? composer,
    String? lyricist,
    String? publisher,
    Map<String, String>? customTags,
    bool updateCover = false,
    CoverImageData? cover,
  }) async {
    final captured = CapturedMetadataUpdate(
      file: file,
      title: title,
      trackArtist: trackArtist,
      albumArtist: albumArtist,
      album: album,
      trackNumber: trackNumber,
      trackTotal: trackTotal,
      year: year,
      genre: genre,
      comment: comment,
      language: language,
      discNumber: discNumber,
      discTotal: discTotal,
      bpm: bpm,
      lyrics: lyrics,
      composer: composer,
      lyricist: lyricist,
      publisher: publisher,
      customTags: customTags,
      updateCover: updateCover,
      cover: cover,
    );
    updateCallCount++;
    lastUpdate = captured;
    if (updateError != null) {
      throw updateError!;
    }
    await onUpdateMetadata?.call(captured);
  }
}
