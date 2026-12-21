import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:audiotags/audiotags.dart' as at;
import '../constants.dart';
import 'artist_name_service.dart';
import 'file_service.dart';
import 'mp3_artist_tag_parser.dart';
import 'vorbis_artist_tag_parser.dart';

class TagArtists {
  final String? trackArtist;
  final String? albumArtist;
  final List<String> rawTrackArtists;
  final List<String> rawAlbumArtists;

  const TagArtists({
    this.trackArtist,
    this.albumArtist,
    this.rawTrackArtists = const [],
    this.rawAlbumArtists = const [],
  });
}

class ExtendedTagDetails {
  final TagArtists? artists;
  final int? discNumber;
  final int? discTotal;
  final double? bpm;
  final String? lyrics;
  final String? composer;
  final String? lyricist;
  final String? publisher;
  final String? comment;
  final Map<String, String> customTags;

  const ExtendedTagDetails({
    this.artists,
    this.discNumber,
    this.discTotal,
    this.bpm,
    this.lyrics,
    this.composer,
    this.lyricist,
    this.publisher,
    this.comment,
    this.customTags = const {},
  });
}

class MetadataService {
  static const int _flacRepairChunkBytes = 65536;
  static const int _flacMaxMetadataBlocks = 256;
  static int _flacRepairTempCounter = 0;

  static Future<bool> _tryRepairFlacForRetry(
    String filePath, {
    Future<bool> Function(String path)? repairer,
  }) async {
    try {
      return await (repairer ?? repairFlacLastMetadataBlockFlag)(filePath);
    } catch (error) {
      debugPrint('FLAC header repair retry skipped for $filePath: $error');
      return false;
    }
  }

  /// Reads existing tags as the read-modify-write step before a tag write.
  /// If reading fails on a FLAC file with a corrupted `last_metadata_block`
  /// flag, repairs the flag once and retries. Also preserves multi-value
  /// artists from Vorbis/ID3 headers so `audiotags`' single-value getters
  /// never truncate secondary artists on write-back.
  /// Pure read-only paths should call `AudioTags.read` directly to avoid
  /// mutating files on disk.
  static Future<at.Tag?> readTagForWrite(
    String filePath, {
    @visibleForTesting Future<at.Tag?> Function(String path)? reader,
    @visibleForTesting Future<bool> Function(String path)? repairer,
  }) async {
    final readFn = reader ?? at.AudioTags.read;
    at.Tag? tag;
    try {
      tag = await readFn(filePath);
    } catch (_) {
      if (await _tryRepairFlacForRetry(filePath, repairer: repairer)) {
        tag = await readFn(filePath);
      } else {
        rethrow;
      }
    }
    return _enrichTagArtistsFromDisk(filePath, tag);
  }

  static Map<String, List<String>> _readDirectStructuredArtistsIsolate(
    String filePath,
  ) {
    try {
      final vorbis = VorbisArtistTagParser.readArtists(filePath);
      final vorbisTrack =
          vorbis[AppConstants.tagArtistTrackKey] ?? const <String>[];
      final vorbisAlbum =
          vorbis[AppConstants.tagArtistAlbumKey] ?? const <String>[];
      if (vorbisTrack.isNotEmpty || vorbisAlbum.isNotEmpty) {
        return vorbis;
      }
      return Mp3ArtistTagParser.readArtists(filePath);
    } catch (_) {
      return const {
        AppConstants.tagArtistTrackKey: <String>[],
        AppConstants.tagArtistAlbumKey: <String>[],
      };
    }
  }

  static Future<at.Tag?> _enrichTagArtistsFromDisk(
    String filePath,
    at.Tag? tag,
  ) async {
    if (tag == null) return null;
    if (!await File(filePath).exists()) return tag;
    final parsed = await compute(_readDirectStructuredArtistsIsolate, filePath);
    final rawTrack = parsed[AppConstants.tagArtistTrackKey] ?? const <String>[];
    final rawAlbum = parsed[AppConstants.tagArtistAlbumKey] ?? const <String>[];
    final splitTrack = ArtistNameService.splitArtistValues(
      rawTrack,
      delimiters: const [],
    );
    final splitAlbum = ArtistNameService.splitArtistValues(
      rawAlbum,
      delimiters: const [],
    );
    final joinedTrack = splitTrack.length > 1
        ? ArtistNameService.joinArtists(splitTrack)
        : null;
    final joinedAlbum = splitAlbum.length > 1
        ? ArtistNameService.joinArtists(splitAlbum)
        : null;
    if ((joinedTrack == null || joinedTrack.isEmpty) &&
        (joinedAlbum == null || joinedAlbum.isEmpty)) {
      return tag;
    }
    return at.Tag(
      title: tag.title,
      trackArtist: (joinedTrack != null && joinedTrack.isNotEmpty)
          ? joinedTrack
          : tag.trackArtist,
      album: tag.album,
      albumArtist: (joinedAlbum != null && joinedAlbum.isNotEmpty)
          ? joinedAlbum
          : tag.albumArtist,
      trackNumber: tag.trackNumber,
      trackTotal: tag.trackTotal,
      discNumber: tag.discNumber,
      discTotal: tag.discTotal,
      year: tag.year,
      genre: tag.genre,
      lyrics: tag.lyrics,
      duration: tag.duration,
      pictures: tag.pictures,
      bpm: tag.bpm,
    );
  }

  /// Pure read-only helper for fetching embedded lyrics from [filePath].
  static Future<String?> readEmbeddedLyrics(
    String filePath, {
    @visibleForTesting Future<at.Tag?> Function(String path)? reader,
  }) async {
    final tag = await (reader ?? at.AudioTags.read)(filePath);
    final raw = tag?.lyrics;
    return (raw != null && raw.trim().isNotEmpty) ? raw : null;
  }

  /// Updates only the embedded [lyrics] field on [filePath] while preserving
  /// all other audiotags-supported fields (including multi-value artists and
  /// embedded pictures).
  static Future<void> writeEmbeddedLyrics(
    String filePath,
    String lyrics, {
    @visibleForTesting Future<at.Tag?> Function(String path)? reader,
    @visibleForTesting Future<void> Function(String path, at.Tag tag)? writer,
    @visibleForTesting Future<bool> Function(String path)? repairer,
  }) async {
    final existing = await readTagForWrite(
      filePath,
      reader: reader,
      repairer: repairer,
    );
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
      lyrics: lyrics,
      year: existing?.year,
      genre: existing?.genre,
      pictures: existing?.pictures ?? const [],
    );
    await writeTag(filePath, updatedTag, writer: writer, repairer: repairer);
  }

  /// Writes audio tags via `audiotags`, repairing a corrupted FLAC
  /// `last_metadata_block` header flag before retrying if the initial write
  /// fails, and again afterward to guard against `lofty 0.18.2` clearing it
  /// during in-place padding rewrites.
  static Future<void> writeTag(
    String filePath,
    at.Tag tag, {
    @visibleForTesting Future<void> Function(String path, at.Tag tag)? writer,
    @visibleForTesting Future<bool> Function(String path)? repairer,
  }) async {
    final writeFn = writer ?? at.AudioTags.write;
    try {
      await writeFn(filePath, tag);
    } catch (_) {
      if (await _tryRepairFlacForRetry(filePath, repairer: repairer)) {
        await writeFn(filePath, tag);
      } else {
        rethrow;
      }
    }
    await (repairer ?? repairFlacLastMetadataBlockFlag)(filePath);
  }

  /// Ensures a FLAC metadata block chain ending at a valid audio frame sync
  /// (`0xFF 0xF8`/`0xFF 0xF9`) marks only the final metadata block with `isLast`.
  /// Returns `true` if a corrupted flag was repaired, `false` if untouched.
  static Future<bool> repairFlacLastMetadataBlockFlag(String filePath) async {
    if (p.extension(filePath).toLowerCase() != '.flac') return false;
    final file = File(filePath);
    if (!await file.exists()) return false;

    final patches = await _detectFlacLastBlockFlagPatches(file);
    if (patches.isEmpty) return false;

    final seq = ++_flacRepairTempCounter;
    final tempPath = '$filePath.bmfix.$seq.tmp';
    final tempFile = File(tempPath);
    try {
      await _copyWithBytePatches(file, tempFile, patches);
      await FileService.replaceFileAtomically(tempPath, filePath);
      return true;
    } catch (_) {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static bool _isFlacFrameSync(int b0, int b1) {
    return b0 == 0xFF && (b1 & 0xFE) == 0xF8;
  }

  static Future<Map<int, int>> _detectFlacLastBlockFlagPatches(
    File file,
  ) async {
    final raf = await file.open(mode: FileMode.read);
    try {
      final fileLength = await raf.length();
      if (fileLength < 42) return const {};

      var flacOffset = 0;
      final head = await raf.read(10);
      if (head.length < 4) return const {};
      if (head.length == 10 &&
          head[0] == 0x49 &&
          head[1] == 0x44 &&
          head[2] == 0x33) {
        final id3Size =
            ((head[6] & 0x7F) << 21) |
            ((head[7] & 0x7F) << 14) |
            ((head[8] & 0x7F) << 7) |
            (head[9] & 0x7F);
        final hasFooter = (head[5] & 0x10) != 0;
        flacOffset = 10 + id3Size + (hasFooter ? 10 : 0);
        if (flacOffset + 42 > fileLength) return const {};
      }

      await raf.setPosition(flacOffset);
      final magic = await raf.read(4);
      if (magic.length != 4 ||
          magic[0] != 0x66 ||
          magic[1] != 0x4C ||
          magic[2] != 0x61 ||
          magic[3] != 0x43) {
        return const {};
      }

      final blocks = <({int offset, int headerByte})>[];
      var offset = flacOffset + 4;
      var reachedAudioBoundary = false;

      while (offset + 4 <= fileLength &&
          blocks.length < _flacMaxMetadataBlocks) {
        await raf.setPosition(offset);
        final header = await raf.read(4);
        if (header.length != 4) return const {};
        final b0 = header[0];
        final b1 = header[1];
        if (blocks.isNotEmpty && _isFlacFrameSync(b0, b1)) {
          reachedAudioBoundary = true;
          break;
        }
        final type = b0 & 0x7F;
        final length = (b1 << 16) | (header[2] << 8) | header[3];
        if (blocks.isEmpty && (type != 0 || length != 34)) return const {};
        if (blocks.isNotEmpty && (type < 1 || type > 6)) return const {};

        final nextOffset = offset + 4 + length;
        if (nextOffset > fileLength) return const {};
        blocks.add((offset: offset, headerByte: b0));
        offset = nextOffset;

        if ((b0 & 0x80) != 0) {
          if (offset == fileLength) {
            reachedAudioBoundary = true;
            break;
          }
          if (offset + 2 <= fileLength) {
            await raf.setPosition(offset);
            final peek = await raf.read(2);
            if (peek.length == 2 && _isFlacFrameSync(peek[0], peek[1])) {
              reachedAudioBoundary = true;
              break;
            }
          }
        }
      }

      if (!reachedAudioBoundary || blocks.isEmpty) return const {};

      final patches = <int, int>{};
      for (var i = 0; i < blocks.length; i++) {
        final block = blocks[i];
        final expected = i == blocks.length - 1
            ? (block.headerByte | 0x80)
            : (block.headerByte & 0x7F);
        if (expected != block.headerByte) {
          patches[block.offset] = expected;
        }
      }
      return patches;
    } finally {
      await raf.close();
    }
  }

  static Future<void> _copyWithBytePatches(
    File source,
    File target,
    Map<int, int> patches,
  ) async {
    RandomAccessFile? reader;
    RandomAccessFile? writer;
    try {
      reader = await source.open(mode: FileMode.read);
      writer = await target.open(mode: FileMode.write);
      final buffer = Uint8List(_flacRepairChunkBytes);
      var position = 0;
      while (true) {
        final bytesRead = await reader.readInto(buffer);
        if (bytesRead == 0) break;
        final chunkEnd = position + bytesRead;
        for (final entry in patches.entries) {
          if (entry.key >= position && entry.key < chunkEnd) {
            buffer[entry.key - position] = entry.value;
          }
        }
        await writer.writeFrom(buffer, 0, bytesRead);
        position = chunkEnd;
      }
      await writer.flush();
    } finally {
      try {
        await reader?.close();
      } finally {
        await writer?.close();
      }
    }
  }

  static Future<AudioMetadata?> getMetadata(String filePath) async {
    try {
      return await compute(_readMetadataIsolate, filePath);
    } catch (e) {
      debugPrint('Error reading metadata for $filePath: $e');
      return null;
    }
  }

  static AudioMetadata? _readMetadataIsolate(String filePath) {
    final metadata = readMetadata(File(filePath), getImage: false);
    // Fix third-party bug in audio_metadata_reader 1.4.2 where FlacParser & OggParser
    // copy artist.firstOrNull into language.
    final ext = p.extension(filePath).toLowerCase();
    final isVorbisContainer =
        ext == '.flac' || ext == '.ogg' || ext == '.oga' || ext == '.opus';
    if (isVorbisContainer &&
        metadata.language != null &&
        metadata.language == metadata.artist) {
      metadata.language = null;
    }
    return metadata;
  }

  static Future<ExtendedTagDetails?> getTagDetails(String filePath) async {
    try {
      final parsed = await compute(_readStructuredMetadataIsolate, filePath);
      at.Tag? tags;
      try {
        tags = await at.AudioTags.read(filePath);
      } catch (e) {
        debugPrint(
          'AudioTags.read fallback in getTagDetails for $filePath: $e',
        );
      }

      final structuredArtists =
          (parsed['artists'] as Map<dynamic, dynamic>?)
              ?.cast<String, List<String>>() ??
          {};
      final structuredTrackArtists =
          structuredArtists[AppConstants.tagArtistTrackKey] ?? const <String>[];
      final structuredAlbumArtists =
          structuredArtists[AppConstants.tagArtistAlbumKey] ?? const <String>[];
      final rawTrackArtists = structuredTrackArtists.isNotEmpty
          ? structuredTrackArtists
          : ArtistNameService.mergeArtistSources(
              rawValues: [tags?.trackArtist],
              delimiters: const [],
            );
      final rawAlbumArtists = structuredAlbumArtists.isNotEmpty
          ? structuredAlbumArtists
          : ArtistNameService.mergeArtistSources(
              rawValues: [tags?.albumArtist],
              delimiters: const [],
            );

      TagArtists? artists;
      if (rawTrackArtists.isNotEmpty || rawAlbumArtists.isNotEmpty) {
        artists = TagArtists(
          trackArtist: ArtistNameService.joinArtists(
            ArtistNameService.splitArtistValues(rawTrackArtists),
          ),
          albumArtist: ArtistNameService.joinArtists(
            ArtistNameService.splitArtistValues(rawAlbumArtists),
          ),
          rawTrackArtists: rawTrackArtists,
          rawAlbumArtists: rawAlbumArtists,
        );
      }

      return ExtendedTagDetails(
        artists: artists,
        discNumber: tags?.discNumber ?? parsed['discNumber'] as int?,
        discTotal: tags?.discTotal ?? parsed['discTotal'] as int?,
        bpm: tags?.bpm,
        lyrics: tags?.lyrics ?? parsed['lyrics'] as String?,
        composer: parsed['composer'] as String?,
        lyricist: parsed['lyricist'] as String?,
        publisher: parsed['publisher'] as String?,
        comment: parsed['comment'] as String?,
        customTags:
            (parsed['customTags'] as Map<dynamic, dynamic>?)
                ?.cast<String, String>() ??
            const {},
      );
    } catch (e) {
      debugPrint('Error reading tag details for $filePath: $e');
      return null;
    }
  }

  static Map<String, dynamic> _readStructuredMetadataIsolate(String filePath) {
    try {
      final parserTag = readAllMetadata(File(filePath), getImage: false);
      String? composer;
      String? lyricist;
      String? publisher;
      String? comment;
      int? discNumber;
      int? discTotal;
      String? lyrics;
      Map<String, String> customTags = {};
      Map<String, List<String>> structuredArtists = {};

      switch (parserTag) {
        case Mp3Metadata metadata:
          structuredArtists = Mp3ArtistTagParser.readStructuredArtists(
            filePath,
            leadPerformer: metadata.leadPerformer,
            bandOrOrchestra: metadata.bandOrOrchestra,
            customMetadata: metadata.customMetadata,
          );
          composer = metadata.composer;
          lyricist = metadata.textWriter;
          publisher = metadata.publisher;
          comment = metadata.comments.isNotEmpty
              ? metadata.comments.first.text
              : null;
          lyrics = metadata.lyric;
          customTags = Map<String, String>.from(metadata.customMetadata);
          break;
        case VorbisMetadata metadata:
          structuredArtists = VorbisArtistTagParser.readStructuredArtists(
            filePath,
          );
          composer = metadata.composer.isNotEmpty
              ? metadata.composer.join(', ')
              : null;
          lyricist =
              metadata.unknowns['LYRICIST'] ?? metadata.unknowns['TEXTWRITER'];
          publisher = metadata.organization.isNotEmpty
              ? metadata.organization.join(', ')
              : null;
          comment = metadata.comment.isNotEmpty
              ? metadata.comment.join('\n')
              : null;
          discNumber = metadata.discNumber;
          discTotal = metadata.discTotal;
          lyrics = metadata.lyric;
          customTags = Map<String, String>.from(metadata.unknowns);
          break;
        case Mp4Metadata metadata:
          structuredArtists = _buildStructuredArtists(
            trackArtists: ArtistNameService.splitArtists(
              metadata.artist,
              delimiters: const [],
            ),
          );
          discNumber = metadata.discNumber;
          discTotal = metadata.totalDiscs;
          lyrics = metadata.lyrics;
          break;
        case RiffMetadata metadata:
          structuredArtists = _buildStructuredArtists(
            trackArtists: ArtistNameService.splitArtists(
              metadata.artist,
              delimiters: const [],
            ),
          );
          break;
        case ApeMetadata metadata:
          structuredArtists = _buildStructuredArtists(
            trackArtists: ArtistNameService.splitArtists(
              metadata.artist,
              delimiters: const [],
            ),
          );
          break;
      }

      return {
        'artists': structuredArtists,
        'composer': composer,
        'lyricist': lyricist,
        'publisher': publisher,
        'comment': comment,
        'discNumber': discNumber,
        'discTotal': discTotal,
        'lyrics': lyrics,
        'customTags': customTags,
      };
    } catch (e) {
      debugPrint('Error reading structured metadata for $filePath: $e');
      return {
        'artists': _buildStructuredArtists(),
        'customTags': <String, String>{},
      };
    }
  }

  static Map<String, List<String>> _buildStructuredArtists({
    Iterable<String> trackArtists = const [],
    Iterable<String> albumArtists = const [],
  }) {
    return {
      AppConstants.tagArtistTrackKey: ArtistNameService.mergeArtistSources(
        collections: [trackArtists],
        delimiters: const [],
      ),
      AppConstants.tagArtistAlbumKey: ArtistNameService.mergeArtistSources(
        collections: [albumArtists],
        delimiters: const [],
      ),
    };
  }

  @visibleForTesting
  static Map<String, List<String>> parseVorbisCommentBlockForTest(
    Uint8List bytes, {
    int headerOffset = 0,
  }) {
    return VorbisArtistTagParser.parseCommentBlockForTest(
      bytes,
      headerOffset: headerOffset,
    );
  }

  @visibleForTesting
  static List<String> decodeId3TextFrameValuesForTest(
    List<int> frameData, {
    required int majorVersion,
    int formatFlags = 0,
    bool tagUnsynchronization = false,
  }) {
    return Mp3ArtistTagParser.decodeId3TextFrameValuesForTest(
      frameData,
      majorVersion: majorVersion,
      formatFlags: formatFlags,
      tagUnsynchronization: tagUnsynchronization,
    );
  }

  static String formatNewFileName({
    required String artist,
    Iterable<String>? artistPartsOverride,
    String? albumArtist,
    Iterable<String>? albumArtistPartsOverride,
    required String title,
    String? album,
    String? track,
    required String extension,
    required String pattern,
    required String unknownArtist,
    required String unknownTitle,
    required String unknownAlbum,
    required String untitledTrack,
    String artistSeparator = AppConstants.defaultArtistSeparator,
    Iterable<String>? allowedArtistSeparators,
    Iterable<String> artistSplitDelimiters =
        AppConstants.defaultArtistSplitDelimiters,
    int maxArtistsInFileName = AppConstants.defaultMaxArtistsInFileName,
    String artistOverflowSuffix = AppConstants.defaultArtistOverflowSuffix,
    String? currentFileName,
    int? index,
  }) {
    final indexStr = index != null
        ? index.toString().padLeft(AppConstants.numberPaddingLength, '0')
        : '';
    String cleanValue(String value) {
      return value
          .replaceAll(
            AppConstants.invalidFilenameChars,
            AppConstants.invalidFilenameReplacement,
          )
          .trim();
    }

    final cleanArtist = cleanValue(artist);
    final cleanAlbumArtist = cleanValue(albumArtist ?? '');
    final cleanTitle = cleanValue(title);
    final cleanAlbum = cleanValue(album ?? '');
    final cleanTrack = cleanValue(track ?? '');
    final titleValue = cleanTitle.isEmpty ? unknownTitle : cleanTitle;
    final albumValue = cleanAlbum.isEmpty ? unknownAlbum : cleanAlbum;
    final trackValue = cleanTrack.isEmpty ? indexStr : cleanTrack;
    final ext = extension.startsWith('.') ? extension : '.$extension';

    final artistParts =
        (artistPartsOverride ??
                ArtistNameService.splitArtists(
                  artist,
                  delimiters: artistSplitDelimiters,
                ))
            .map(cleanValue)
            .toList();
    final albumArtistParts =
        (albumArtistPartsOverride ??
                ArtistNameService.splitArtists(
                  albumArtist,
                  delimiters: artistSplitDelimiters,
                ))
            .map(cleanValue)
            .toList();

    String buildWithSeparator(String sep) {
      final safeArtistSeparator = AppConstants.isValidArtistSeparator(sep)
          ? sep
          : AppConstants.defaultArtistSeparator;

      final artistValue = ArtistNameService.formatArtistsForFileName(
        artistParts,
        separator: safeArtistSeparator,
        fallback: unknownArtist,
        maxArtists: maxArtistsInFileName,
        overflowSuffix: artistOverflowSuffix,
      );
      final albumArtistValue = ArtistNameService.formatArtistsForFileName(
        albumArtistParts,
        separator: safeArtistSeparator,
        fallback: unknownArtist,
        maxArtists: maxArtistsInFileName,
        overflowSuffix: artistOverflowSuffix,
      );

      String baseName;
      if (pattern.contains('{')) {
        baseName = pattern
            .replaceAll('{artist}', artistValue)
            .replaceAll('{albumArtist}', albumArtistValue)
            .replaceAll('{title}', titleValue)
            .replaceAll('{album}', albumValue)
            .replaceAll('{track}', trackValue)
            .replaceAll('{index}', indexStr);
      } else {
        switch (pattern) {
          case 'title-artist':
            baseName = '$titleValue - $artistValue';
            break;
          case 'indexed-artist-title':
            baseName = '$indexStr. $artistValue - $titleValue';
            break;
          case 'indexed-title-artist':
            baseName = '$indexStr. $titleValue - $artistValue';
            break;
          case 'artist-title':
          default:
            baseName = '$artistValue - $titleValue';
            break;
        }
      }

      final windowsReserved = RegExp(
        r'^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
        caseSensitive: false,
      );
      bool isSafeStem(String s) =>
          s.isNotEmpty && s != '.' && s != '..' && !windowsReserved.hasMatch(s);
      baseName = cleanValue(baseName);
      if (!isSafeStem(baseName)) {
        baseName = isSafeStem(cleanTitle)
            ? cleanTitle
            : (isSafeStem(cleanArtist)
                  ? cleanArtist
                  : (isSafeStem(cleanAlbumArtist)
                        ? cleanAlbumArtist
                        : untitledTrack));
      }

      return '$baseName$ext';
    }

    final candidateSeparators =
        allowedArtistSeparators != null && allowedArtistSeparators.isNotEmpty
        ? AppConstants.sanitizeAllowedArtistSeparators(allowedArtistSeparators)
        : [
            AppConstants.isValidArtistSeparator(artistSeparator)
                ? artistSeparator
                : AppConstants.defaultArtistSeparator,
          ];

    final primaryName = buildWithSeparator(candidateSeparators.first);
    if (currentFileName != null) {
      if (currentFileName == primaryName) {
        return primaryName;
      }
      for (final sep in candidateSeparators.skip(1)) {
        final candidate = buildWithSeparator(sep);
        if (currentFileName == candidate) {
          return candidate;
        }
      }
    }

    return primaryName;
  }
}
