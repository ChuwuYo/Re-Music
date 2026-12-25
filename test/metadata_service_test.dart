import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:audiotags/audiotags.dart' as at;
import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/audio_file.dart';
import 'package:bragimint/services/artist_name_service.dart';
import 'package:bragimint/services/metadata_service.dart';
import 'package:bragimint/services/mp3_artist_tag_parser.dart';
import 'package:bragimint/services/vorbis_artist_tag_parser.dart';

void main() {
  group('Artist semantics', () {
    test('namingArtist prefers track artist over album artist', () {
      final metadata = AudioMetadata(
        file: File('demo.mp3'),
        artist: 'Album Artist',
        title: 'Song',
      );
      final file = AudioFile(
        path: 'demo.mp3',
        extension: '.mp3',
        size: 1,
        modified: DateTime(2024, 1, 1),
        metadata: metadata,
        tagTrackArtist: 'Track Artist',
        tagAlbumArtist: 'Album Artist',
      );

      expect(file.trackArtist, 'Track Artist');
      expect(file.albumArtist, 'Album Artist');
      expect(file.namingArtist, 'Track Artist');
    });

    test('formatNewFileName supports Windows multi-value text frames', () {
      final newName = MetadataService.formatNewFileName(
        artist: 'Artist A\u0000Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: ';',
      );

      expect(newName, 'Artist A;Artist B - Song.mp3');
    });
    test(
      'namingArtist falls back to album artist when track artist is missing',
      () {
        final metadata = AudioMetadata(
          file: File('demo.mp3'),
          artist: 'Album Artist',
        );
        final file = AudioFile(
          path: 'demo.mp3',
          extension: '.mp3',
          size: 1,
          modified: DateTime(2024, 1, 1),
          metadata: metadata,
          tagAlbumArtist: 'Album Artist',
        );

        expect(file.trackArtist, '');
        expect(file.namingArtist, 'Album Artist');
      },
    );
  });

  test('formatNewFileName supports {albumArtist}', () {
    final newName = MetadataService.formatNewFileName(
      artist: '',
      albumArtist: 'Album Artist',
      title: 'Song',
      extension: '.mp3',
      pattern: '{albumArtist} - {title}',
      unknownArtist: 'Unknown artist',
      unknownTitle: 'Unknown title',
      unknownAlbum: 'Unknown album',
      untitledTrack: 'Untitled track',
      index: 1,
    );

    expect(newName, 'Album Artist - Song.mp3');
  });

  test(
    'formatNewFileName splits artist by slash before sanitizing separators',
    () {
      final newName = MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: ';',
      );

      expect(newName, 'Artist A;Artist B - Song.mp3');
    },
  );

  test(
    'formatNewFileName trims trailing artist delimiter after normalization',
    () {
      final newName = MetadataService.formatNewFileName(
        artist: 'Artist;',
        title: '',
        extension: '.mp3',
        pattern: '{artist}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
      );

      expect(newName, 'Artist.mp3');
    },
  );

  test('formatNewFileName recognizes default and custom input separators', () {
    for (final rawArtist in [
      'Artist A/Artist B',
      'Artist A／Artist B',
      'Artist A、Artist B',
      'Artist A; Artist B',
      'Artist A；Artist B',
    ]) {
      final newName = MetadataService.formatNewFileName(
        artist: rawArtist,
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: '·',
      );

      expect(newName, 'Artist A·Artist B - Song.mp3');
    }

    // Default delimiters do not falsely split names containing · or _
    expect(
      MetadataService.formatNewFileName(
        artist: '泰勒·斯威夫特',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
      ),
      '泰勒·斯威夫特 - Song.mp3',
    );
    expect(
      MetadataService.formatNewFileName(
        artist: 'AC_DC',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: ';',
      ),
      'AC_DC - Song.mp3',
    );

    // Custom delimiters can opt into ·, _, feat., etc.
    for (final rawArtist in ['Artist A_Artist B', 'Artist A·Artist B']) {
      final newName = MetadataService.formatNewFileName(
        artist: rawArtist,
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: '·',
        artistSplitDelimiters: const ['_', '·'],
      );

      expect(newName, 'Artist A·Artist B - Song.mp3');
    }
  });

  test(
    'formatNewFileName preserves current name when matching any allowed separator',
    () {
      // 1. Matches ';'
      final nameWithSemicolon = MetadataService.formatNewFileName(
        artist: 'Artist A; Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        allowedArtistSeparators: ['_', ';', '、'],
        currentFileName: 'Artist A;Artist B - Song.mp3',
      );
      expect(nameWithSemicolon, 'Artist A;Artist B - Song.mp3');

      // 2. Matches '、'
      final nameWithDunhao = MetadataService.formatNewFileName(
        artist: 'Artist A; Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        allowedArtistSeparators: ['_', ';', '、'],
        currentFileName: 'Artist A、Artist B - Song.mp3',
      );
      expect(nameWithDunhao, 'Artist A、Artist B - Song.mp3');

      // 3. Does not match any allowed separator (e.g. used '/'), falls back to primary allowed separator '_'
      final nameNeedsRename = MetadataService.formatNewFileName(
        artist: 'Artist A; Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        allowedArtistSeparators: ['_', ';', '、'],
        currentFileName: 'Artist A/Artist B - Song.mp3',
      );
      expect(nameNeedsRename, 'Artist A_Artist B - Song.mp3');
    },
  );

  test('AudioFile normalizes supported and custom artist delimiters', () {
    final defaultFile = AudioFile(
      path: 'demo.mp3',
      extension: '.mp3',
      size: 1,
      modified: DateTime(2024, 1, 1),
      tagTrackArtist: 'Artist A/Artist B',
      tagAlbumArtist: 'Album A、Album B',
    );

    expect(defaultFile.trackArtist, 'Artist A; Artist B');
    expect(defaultFile.albumArtist, 'Album A; Album B');

    final customFile = AudioFile(
      path: 'demo.mp3',
      extension: '.mp3',
      size: 1,
      modified: DateTime(2024, 1, 1),
      tagTrackArtist: 'Artist A·Artist B',
      tagAlbumArtist: 'Album A_Album B',
      artistSplitDelimiters: const ['·', '_'],
    );

    expect(customFile.trackArtist, 'Artist A; Artist B');
    expect(customFile.albumArtist, 'Album A; Album B');
  });

  test(
    'AudioFile preserves native multi-value tags when custom delimiters are empty',
    () {
      final file = AudioFile(
        path: 'demo.flac',
        extension: '.flac',
        size: 1,
        modified: DateTime(2024, 1, 1),
        rawTagTrackArtists: const ['Artist A/One', 'Artist B'],
        artistSplitDelimiters: const [],
      );

      expect(file.namingArtistParts, ['Artist A/One', 'Artist B']);
      expect(file.trackArtist, 'Artist A/One; Artist B');
    },
  );

  test('AudioFile namingArtist falls back to normalized performers', () {
    final metadata = AudioMetadata(file: File('demo.mp3'), artist: '')
      ..performers.add('Artist A/Artist B');
    final file = AudioFile(
      path: 'demo.mp3',
      extension: '.mp3',
      size: 1,
      modified: DateTime(2024, 1, 1),
      metadata: metadata,
    );

    expect(file.namingArtist, 'Artist A; Artist B');
  });

  test('ArtistNameService splits Windows and custom multi-artist text', () {
    expect(ArtistNameService.splitArtists('Artist A\u0000Artist B'), [
      'Artist A',
      'Artist B',
    ]);
    // Escapes regex metacharacters like '.' and '+' safely.
    expect(
      ArtistNameService.splitArtists(
        'Artist A feat. Artist B',
        delimiters: const ['feat.'],
      ),
      ['Artist A', 'Artist B'],
    );
    expect(
      ArtistNameService.splitArtists(
        'featuring Artist',
        delimiters: const ['feat.'],
      ),
      ['featuring Artist'],
    );
    expect(
      ArtistNameService.splitArtists(
        'Artist A + Artist B',
        delimiters: const ['+'],
      ),
      ['Artist A', 'Artist B'],
    );
    // Preserves explicit whitespace boundaries (e.g. ' x ' won't split 'Alex').
    expect(
      ArtistNameService.splitArtists('Alex x Bob', delimiters: const [' x ']),
      ['Alex', 'Bob'],
    );
    // Bare alphanumeric delimiters enforce word boundaries so names aren't split.
    expect(ArtistNameService.splitArtists('Alex', delimiters: const ['x']), [
      'Alex',
    ]);
    expect(
      ArtistNameService.splitArtists('Alex x Bob', delimiters: const ['x']),
      ['Alex', 'Bob'],
    );
    expect(ArtistNameService.splitArtists('周杰伦x林俊杰', delimiters: const ['x']), [
      '周杰伦',
      '林俊杰',
    ]);
    expect(
      ArtistNameService.splitArtists('defeat.exe', delimiters: const ['feat.']),
      ['defeat.exe'],
    );
    expect(
      ArtistNameService.splitArtists(
        'featuring Artist',
        delimiters: const ['feat'],
      ),
      ['featuring Artist'],
    );
    // Empty custom delimiters only split on structural boundaries.
    expect(
      ArtistNameService.splitArtists('Artist A/Artist B', delimiters: const []),
      ['Artist A/Artist B'],
    );
  });

  test('formatNewFileName truncates excess artists with overflow suffix', () {
    // Default limit is 2 with '…' suffix.
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B/Artist C/Artist D',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
      ),
      'Artist A_Artist B… - Song.mp3',
    );

    // Exactly 2 artists should not be truncated.
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
      ),
      'Artist A_Artist B - Song.mp3',
    );

    // Supports '等', 'et al.', truncate-only '', and unlimited 0.
    expect(
      MetadataService.formatNewFileName(
        artist: '周杰伦/林俊杰/陈奕迅',
        title: '合唱',
        extension: '.flac',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        artistSeparator: '、',
        maxArtistsInFileName: 2,
        artistOverflowSuffix: '等',
      ),
      '周杰伦、林俊杰等 - 合唱.flac',
    );
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B/Artist C',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        maxArtistsInFileName: 2,
        artistOverflowSuffix: 'et al.',
      ),
      'Artist A_Artist B et al. - Song.mp3',
    );
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B/Artist C',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        maxArtistsInFileName: 1,
        artistOverflowSuffix: '',
      ),
      'Artist A - Song.mp3',
    );
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B/Artist C',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        maxArtistsInFileName: 0,
      ),
      'Artist A_Artist B_Artist C - Song.mp3',
    );

    // Compliance matching honors allowed separators together with truncation.
    expect(
      MetadataService.formatNewFileName(
        artist: 'Artist A/Artist B/Artist C',
        title: 'Song',
        extension: '.mp3',
        pattern: '{artist} - {title}',
        unknownArtist: 'Unknown artist',
        unknownTitle: 'Unknown title',
        unknownAlbum: 'Unknown album',
        untitledTrack: 'Untitled track',
        allowedArtistSeparators: ['_', '、'],
        currentFileName: 'Artist A、Artist B… - Song.mp3',
      ),
      'Artist A、Artist B… - Song.mp3',
    );
  });

  test('ArtistNameService keeps common band-name punctuation intact', () {
    expect(ArtistNameService.splitArtists('Simon & Garfunkel'), [
      'Simon & Garfunkel',
    ]);
    expect(ArtistNameService.splitArtists('Florence + The Machine'), [
      'Florence + The Machine',
    ]);
    expect(ArtistNameService.splitArtists('Tyler, The Creator'), [
      'Tyler, The Creator',
    ]);
    expect(ArtistNameService.splitArtists('Artist A feat. Artist B'), [
      'Artist A feat. Artist B',
    ]);
  });

  test('decodeId3TextFrameValues handles v2.4 unsynchronization flag', () {
    final values = MetadataService.decodeId3TextFrameValuesForTest(
      [0, 0x41, 0xFF, 0x00, 0x42],
      majorVersion: 4,
      formatFlags: 0x02,
    );

    expect(values, ['A\u00ffB']);
  });

  test('decodeId3TextFrameValues handles v2.4 data length indicator', () {
    final values = MetadataService.decodeId3TextFrameValuesForTest(
      [0, 0, 0, 3, 0, 65, 66],
      majorVersion: 4,
      formatFlags: 0x01,
    );

    expect(values, ['AB']);
  });

  test('decodeId3TextFrameValues returns empty for encrypted frames', () {
    // ID3v2.4 encryption flag (0x04)
    final v4Encrypted = MetadataService.decodeId3TextFrameValuesForTest(
      [0, 65, 66],
      majorVersion: 4,
      formatFlags: 0x04,
    );
    expect(v4Encrypted, isEmpty);

    // ID3v2.3 encryption flag (0x40)
    final v3Encrypted = MetadataService.decodeId3TextFrameValuesForTest(
      [0, 65, 66],
      majorVersion: 3,
      formatFlags: 0x40,
    );
    expect(v3Encrypted, isEmpty);
  });

  test(
    'decodeId3TextFrameValues removes unsynchronization before decompression in correct order',
    () {
      // Create raw text payload: encoding 0 + text
      final rawText = [0, ...latin1.encode('UnsyncCompressedArtist')];
      final compressed = zlib.encode(rawText);

      // Apply unsynchronization to compressed bytes (insert 0x00 after any 0xFF)
      final unsynced = <int>[];
      for (final b in compressed) {
        unsynced.add(b);
        if (b == 0xFF) {
          unsynced.add(0x00);
        }
      }

      // ID3v2.3 formatFlags 0x80 (compression) with 4-byte uncompressed size header + tagUnsynchronization true
      final v3Payload = [
        (rawText.length >> 24) & 0xFF,
        (rawText.length >> 16) & 0xFF,
        (rawText.length >> 8) & 0xFF,
        rawText.length & 0xFF,
        ...unsynced,
      ];

      final values = MetadataService.decodeId3TextFrameValuesForTest(
        v3Payload,
        majorVersion: 3,
        formatFlags: 0x80,
        tagUnsynchronization: true,
      );

      expect(values, ['UnsyncCompressedArtist']);
    },
  );

  test(
    'Mp3ArtistTagParser skips ID3v2.3 extended header with 4-byte size adjustment',
    () async {
      final dir = await Directory.systemTemp.createTemp('BRAGIMINT_id3_ext_');
      try {
        final file = File('${dir.path}/test.mp3');
        final builder = BytesBuilder();

        // Frame data to write
        final text = [0, ...latin1.encode('Pink Floyd')];

        // Frame header (10 bytes): 'TPE1' + 4 bytes size + 2 bytes flags
        final frameBytes = [
          0x54, 0x50, 0x45, 0x31, // TPE1
          0, 0, 0, text.length, // size
          0, 0, // flags
          ...text,
        ];

        // Extended header in ID3v2.3:
        // 4 bytes size: 6 (size of subsequent data, excluding 4 bytes length)
        // 2 bytes flags: 0, 0
        // 4 bytes padding: 0, 0, 0, 0
        final extHeader = [0, 0, 0, 6, 0, 0, 0, 0, 0, 0]; // 10 bytes total

        final tagDataSize = extHeader.length + frameBytes.length;

        // ID3v2.3 header (10 bytes): 'ID3', v2.3, flags 0x40 (extended header), syncsafe size
        builder.add([
          0x49, 0x44, 0x33, // 'ID3'
          3, 0, // major 3, revision 0
          0x40, // extended header flag
          (tagDataSize >> 21) & 0x7F,
          (tagDataSize >> 14) & 0x7F,
          (tagDataSize >> 7) & 0x7F,
          tagDataSize & 0x7F,
        ]);

        builder.add(extHeader);
        builder.add(frameBytes);

        file.writeAsBytesSync(builder.toBytes());

        final parsed = Mp3ArtistTagParser.readArtists(file.path);
        expect(parsed[AppConstants.tagArtistTrackKey], ['Pink Floyd']);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'Mp3ArtistTagParser.readStructuredArtists prefers ID3 frames and merges fallbacks',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'BRAGIMINT_id3_priority_',
      );
      try {
        List<int> textFrame(String id, String value) {
          final payload = [0, ...latin1.encode(value)];
          return [
            ...ascii.encode(id),
            0,
            0,
            0,
            payload.length,
            0,
            0,
            ...payload,
          ];
        }

        final file = File('${dir.path}/with_id3.mp3');
        final frames = [
          ...textFrame('TPE1', 'ID3 Track'),
          ...textFrame('TPE2', 'ID3 Album'),
        ];
        file.writeAsBytesSync([
          0x49,
          0x44,
          0x33,
          3,
          0,
          0,
          (frames.length >> 21) & 0x7F,
          (frames.length >> 14) & 0x7F,
          (frames.length >> 7) & 0x7F,
          frames.length & 0x7F,
          ...frames,
        ]);

        final fromId3 = Mp3ArtistTagParser.readStructuredArtists(
          file.path,
          leadPerformer: 'Fallback Track',
          bandOrOrchestra: 'Fallback Album',
          customMetadata: const {'ALBUM ARTIST': 'Custom Album'},
        );
        expect(fromId3[AppConstants.tagArtistTrackKey], ['ID3 Track']);
        expect(fromId3[AppConstants.tagArtistAlbumKey], ['ID3 Album']);

        final partialFile = File('${dir.path}/only_tpe1.mp3');
        final partialFrames = textFrame('TPE1', 'Only ID3 Track');
        partialFile.writeAsBytesSync([
          0x49,
          0x44,
          0x33,
          3,
          0,
          0,
          (partialFrames.length >> 21) & 0x7F,
          (partialFrames.length >> 14) & 0x7F,
          (partialFrames.length >> 7) & 0x7F,
          partialFrames.length & 0x7F,
          ...partialFrames,
        ]);

        final partial = Mp3ArtistTagParser.readStructuredArtists(
          partialFile.path,
          leadPerformer: 'Fallback Track',
          bandOrOrchestra: 'Fallback Band',
          customMetadata: const {'ALBUM ARTIST': 'Custom Album'},
        );
        expect(partial[AppConstants.tagArtistTrackKey], ['Only ID3 Track']);
        expect(partial[AppConstants.tagArtistAlbumKey], [
          'Fallback Band',
          'Custom Album',
        ]);

        final albumOnlyFile = File('${dir.path}/only_tpe2.mp3');
        final albumOnlyFrames = textFrame('TPE2', 'Only ID3 Album');
        albumOnlyFile.writeAsBytesSync([
          0x49,
          0x44,
          0x33,
          3,
          0,
          0,
          (albumOnlyFrames.length >> 21) & 0x7F,
          (albumOnlyFrames.length >> 14) & 0x7F,
          (albumOnlyFrames.length >> 7) & 0x7F,
          albumOnlyFrames.length & 0x7F,
          ...albumOnlyFrames,
        ]);

        final albumOnly = Mp3ArtistTagParser.readStructuredArtists(
          albumOnlyFile.path,
          leadPerformer: 'Fallback Track',
          bandOrOrchestra: 'Fallback Band',
          customMetadata: const {'ALBUM ARTIST': 'Custom Album'},
        );
        expect(albumOnly[AppConstants.tagArtistTrackKey], ['Fallback Track']);
        expect(albumOnly[AppConstants.tagArtistAlbumKey], ['Only ID3 Album']);

        final fallback = Mp3ArtistTagParser.readStructuredArtists(
          '${dir.path}/missing.mp3',
          leadPerformer: 'Fallback Track',
          bandOrOrchestra: 'Fallback Band',
          customMetadata: const {'ALBUM ARTIST': 'Custom Album'},
        );
        expect(fallback[AppConstants.tagArtistTrackKey], ['Fallback Track']);
        expect(fallback[AppConstants.tagArtistAlbumKey], [
          'Fallback Band',
          'Custom Album',
        ]);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('parseVorbisCommentBlock keeps multi-value artist and album artist', () {
    Uint8List block(List<String> comments) {
      final bytes = BytesBuilder();
      final vendor = utf8.encode('BragiMint');
      bytes.add([vendor.length, 0, 0, 0]);
      bytes.add(vendor);
      bytes.add([comments.length, 0, 0, 0]);
      for (final comment in comments) {
        final encoded = utf8.encode(comment);
        bytes.add([
          encoded.length & 0xFF,
          (encoded.length >> 8) & 0xFF,
          (encoded.length >> 16) & 0xFF,
          (encoded.length >> 24) & 0xFF,
        ]);
        bytes.add(encoded);
      }
      return bytes.toBytes();
    }

    final parsed = MetadataService.parseVorbisCommentBlockForTest(
      block([
        'ARTIST=Artist A',
        'ARTIST=Artist B',
        'ALBUMARTIST=Album A',
        'ALBUMARTIST=Album B',
      ]),
    );

    expect(parsed['trackArtist'], ['Artist A', 'Artist B']);
    expect(parsed['albumArtist'], ['Album A', 'Album B']);
  });

  test(
    'parseVorbisCommentBlock handles invalid UTF-8 gracefully without dropping all artists',
    () {
      final bytes = BytesBuilder();
      final vendor = utf8.encode('BragiMint');
      bytes.add([vendor.length, 0, 0, 0]);
      bytes.add(vendor);
      bytes.add([2, 0, 0, 0]); // 2 comments

      // Comment 1: invalid UTF-8 sequence [0xFF, 0xFE] in artist name
      final invalidComment = [
        ...utf8.encode('ARTIST=ValidPrefix'),
        0xFF,
        0xFE,
        ...utf8.encode('Suffix'),
      ];
      bytes.add([
        invalidComment.length & 0xFF,
        (invalidComment.length >> 8) & 0xFF,
        (invalidComment.length >> 16) & 0xFF,
        (invalidComment.length >> 24) & 0xFF,
      ]);
      bytes.add(invalidComment);

      // Comment 2: standard second artist
      final normalComment = utf8.encode('ARTIST=Second Artist');
      bytes.add([
        normalComment.length & 0xFF,
        (normalComment.length >> 8) & 0xFF,
        (normalComment.length >> 16) & 0xFF,
        (normalComment.length >> 24) & 0xFF,
      ]);
      bytes.add(normalComment);

      final parsed = MetadataService.parseVorbisCommentBlockForTest(
        bytes.toBytes(),
      );

      // Should not throw FormatException and should successfully retain artists
      expect(parsed['trackArtist'], contains('Second Artist'));
      expect(parsed['trackArtist']?.length, 2);
    },
  );

  group('MetadataService.repairFlacLastMetadataBlockFlag', () {
    Uint8List buildFlac({
      required List<({int type, bool isLast, List<int> payload})> blocks,
      List<int> audioFrames = const [0xFF, 0xF8, 0x59, 0x18, 0x00, 0x6B],
      List<int> prefix = const [],
    }) {
      final builder = BytesBuilder()
        ..add(prefix)
        ..add(utf8.encode('fLaC'));
      for (final block in blocks) {
        final headerByte = (block.isLast ? 0x80 : 0x00) | (block.type & 0x7F);
        final len = block.payload.length;
        builder
          ..add([headerByte, (len >> 16) & 0xFF, (len >> 8) & 0xFF, len & 0xFF])
          ..add(block.payload);
      }
      builder.add(audioFrames);
      return builder.toBytes();
    }

    test(
      'sets missing isLast bit on final metadata block before audio sync',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-fix-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/broken.flac');
        final streamInfo = List<int>.filled(34, 0);
        final padding = List<int>.filled(16, 0);
        final audio = [0xFF, 0xF8, 0x59, 0x18, 0x00, 0x6B, 0x4E, 0x00];
        final original = buildFlac(
          blocks: [
            (type: 0, isLast: false, payload: streamInfo),
            (type: 1, isLast: false, payload: padding),
          ],
          audioFrames: audio,
        );
        await file.writeAsBytes(original, flush: true);

        final repaired = await MetadataService.repairFlacLastMetadataBlockFlag(
          file.path,
        );
        expect(repaired, isTrue);

        final after = await file.readAsBytes();
        expect(after.length, original.length);
        // Block 0 (offset 4) stays isLast=false; Block 1 (offset 4+4+34=42) becomes 0x81.
        expect(after[4], 0x00);
        expect(after[42], 0x81);
        // Audio bytes remain bit-identical.
        expect(after.sublist(after.length - audio.length), audio);

        // Idempotent on second call.
        expect(
          await MetadataService.repairFlacLastMetadataBlockFlag(file.path),
          isFalse,
        );
      },
    );

    test(
      'clears premature isLast bit when valid blocks continue to audio sync',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-premature-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/premature.flac');
        final bytes = buildFlac(
          blocks: [
            (type: 0, isLast: true, payload: List<int>.filled(34, 0)),
            (type: 1, isLast: false, payload: List<int>.filled(12, 0)),
          ],
          audioFrames: const [0xFF, 0xF9, 0x10, 0x20],
        );
        await file.writeAsBytes(bytes, flush: true);

        expect(
          await MetadataService.repairFlacLastMetadataBlockFlag(file.path),
          isTrue,
        );
        final after = await file.readAsBytes();
        expect(after[4], 0x00);
        expect(after[42], 0x81);
      },
    );

    test(
      'handles ID3v2-prefixed FLAC and leaves valid or non-FLAC files untouched',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-id3-',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final id3Prefix = [
          0x49,
          0x44,
          0x33,
          0x03,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x04,
          0x00,
          0x00,
          0x00,
          0x00,
        ];
        final prefixedFile = File('${tempDir.path}/id3_prefixed.flac');
        await prefixedFile.writeAsBytes(
          buildFlac(
            prefix: id3Prefix,
            blocks: [
              (type: 0, isLast: false, payload: List<int>.filled(34, 0)),
              (type: 1, isLast: false, payload: List<int>.filled(8, 0)),
            ],
          ),
          flush: true,
        );
        expect(
          await MetadataService.repairFlacLastMetadataBlockFlag(
            prefixedFile.path,
          ),
          isTrue,
        );
        final repairedBytes = await prefixedFile.readAsBytes();
        expect(repairedBytes[id3Prefix.length + 4 + 4 + 34], 0x81);

        final validFile = File('${tempDir.path}/valid.flac');
        await validFile.writeAsBytes(
          buildFlac(
            blocks: [(type: 0, isLast: true, payload: List<int>.filled(34, 0))],
          ),
          flush: true,
        );
        expect(
          await MetadataService.repairFlacLastMetadataBlockFlag(validFile.path),
          isFalse,
        );

        final mp3File = File('${tempDir.path}/audio.mp3');
        await mp3File.writeAsBytes(const [
          0xFF,
          0xFB,
          0x90,
          0x64,
          0x00,
        ], flush: true);
        expect(
          await MetadataService.repairFlacLastMetadataBlockFlag(mp3File.path),
          isFalse,
        );

        for (final invalidPrefix in [
          // Version byte 0xFF is invalid per ID3v2 spec.
          [0x49, 0x44, 0x33, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
          // Synchsafe size byte with MSB set (0x80) is invalid.
          [0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80],
        ]) {
          final badId3File = File(
            '${tempDir.path}/bad_${invalidPrefix[3]}_${invalidPrefix[9]}.flac',
          );
          await badId3File.writeAsBytes(
            buildFlac(
              prefix: invalidPrefix,
              blocks: [
                (type: 0, isLast: false, payload: List<int>.filled(34, 0)),
                (type: 1, isLast: false, payload: List<int>.filled(8, 0)),
              ],
            ),
            flush: true,
          );
          expect(
            await MetadataService.repairFlacLastMetadataBlockFlag(
              badId3File.path,
            ),
            isFalse,
          );
        }
      },
    );

    test(
      'readTagForWrite and writeTag auto-repair corrupted FLAC isLast flag and retry',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-retry-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/broken_seektable.flac');
        // Matches STREAMINFO + SEEKTABLE + PADDING (isLast=false) before audio sync.
        final brokenBytes = buildFlac(
          blocks: [
            (type: 0, isLast: false, payload: List<int>.filled(34, 0)),
            (type: 3, isLast: false, payload: List<int>.filled(18, 0)),
            (type: 1, isLast: false, payload: List<int>.filled(16, 0)),
          ],
        );
        await file.writeAsBytes(brokenBytes, flush: true);

        var readCalls = 0;
        final tag = await MetadataService.readTagForWrite(
          file.path,
          reader: (path) async {
            readCalls++;
            final bytes = await File(path).readAsBytes();
            final paddingHeaderOffset = 4 + (4 + 34) + (4 + 18);
            if ((bytes[paddingHeaderOffset] & 0x80) == 0) {
              throw StateError('Simulated lofty EOF on broken isLast flag');
            }
            return at.Tag(title: 'Repaired', pictures: const []);
          },
        );
        expect(readCalls, 2);
        expect(tag?.title, 'Repaired');

        // Corrupt again, then verify writeTag repairs before retrying and after writing.
        await file.writeAsBytes(brokenBytes, flush: true);
        var writeCalls = 0;
        await MetadataService.writeTag(
          file.path,
          at.Tag(title: 'Updated', pictures: const []),
          writer: (path, tag) async {
            writeCalls++;
            final bytes = await File(path).readAsBytes();
            final paddingHeaderOffset = 4 + (4 + 34) + (4 + 18);
            if ((bytes[paddingHeaderOffset] & 0x80) == 0) {
              throw StateError('Simulated lofty EOF before write');
            }
            // Simulate lofty clearing isLast again during write.
            bytes[paddingHeaderOffset] = bytes[paddingHeaderOffset] & 0x7F;
            await File(path).writeAsBytes(bytes, flush: true);
          },
        );
        expect(writeCalls, 2);
        final finalBytes = await file.readAsBytes();
        final paddingHeaderOffset = 4 + (4 + 34) + (4 + 18);
        expect(finalBytes[paddingHeaderOffset], 0x81);
      },
    );

    test(
      'readTagForWrite and writeTag rethrow when file cannot be repaired',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-unrepairable-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final mp3File = File('${tempDir.path}/audio.mp3');
        await mp3File.writeAsBytes(const [0xFF, 0xFB, 0x90, 0x64], flush: true);

        await expectLater(
          MetadataService.readTagForWrite(
            mp3File.path,
            reader: (_) => throw StateError('read failed'),
          ),
          throwsStateError,
        );
        await expectLater(
          MetadataService.writeTag(
            mp3File.path,
            at.Tag(title: 'X', pictures: const []),
            writer: (_, _) => throw StateError('write failed'),
          ),
          throwsStateError,
        );
      },
    );

    test(
      'readTagForWrite and writeTag preserve original error when repair throws',
      () async {
        await expectLater(
          MetadataService.readTagForWrite(
            'dummy.flac',
            reader: (_) => throw const FormatException('original read error'),
            repairer: (_) => throw StateError('repair boom'),
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'original read error',
            ),
          ),
        );
        await expectLater(
          MetadataService.writeTag(
            'dummy.flac',
            at.Tag(title: 'X', pictures: const []),
            writer: (_, _) =>
                throw const FormatException('original write error'),
            repairer: (_) => throw StateError('repair boom'),
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'original write error',
            ),
          ),
        );
      },
    );

    test(
      'readTagForWrite and writeEmbeddedLyrics preserve multi-value Vorbis artists on FLAC',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-multi-artist-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/multi_artist.flac');

        List<int> le32(int value) => [
          value & 0xFF,
          (value >> 8) & 0xFF,
          (value >> 16) & 0xFF,
          (value >> 24) & 0xFF,
        ];
        final comments = [
          'ARTIST=Jay Chou',
          'ARTIST=Ashin',
          'ALBUMARTIST=Album A',
          'ALBUMARTIST=Album B',
        ];
        final vorbisPayload = <int>[
          ...le32(4),
          ...('test'.codeUnits),
          ...le32(comments.length),
          for (final comment in comments) ...[
            ...le32(comment.length),
            ...comment.codeUnits,
          ],
        ];
        // Valid 34-byte STREAMINFO (44100 Hz, 2ch, 16-bit, 44100 samples) so
        // audio_metadata_reader does not divide by zero on sampleRate == 0.
        final streamInfo = List<int>.filled(34, 0)
          ..[10] = 0x0A
          ..[11] = 0xC4
          ..[12] = 0x42
          ..[13] = 0xF0
          ..[16] = 0xAC
          ..[17] = 0x44;
        await file.writeAsBytes(
          buildFlac(
            blocks: [
              (type: 0, isLast: false, payload: streamInfo),
              (type: 4, isLast: true, payload: vorbisPayload),
            ],
          ),
          flush: true,
        );

        at.Tag? capturedTag;
        await MetadataService.writeEmbeddedLyrics(
          file.path,
          '[00:01.00]Hello',
          reader: (_) async => at.Tag(
            title: 'Song',
            // Simulate audiotags returning only the first Vorbis artist value.
            trackArtist: 'Jay Chou',
            albumArtist: 'Album A',
            album: 'Album',
            pictures: const [],
          ),
          writer: (_, tag) async {
            capturedTag = tag;
          },
          repairer: (_) async => false,
        );

        expect(capturedTag, isNotNull);
        expect(capturedTag!.trackArtist, 'Jay Chou; Ashin');
        expect(capturedTag!.albumArtist, 'Album A; Album B');
        expect(capturedTag!.lyrics, '[00:01.00]Hello');
        expect(capturedTag!.title, 'Song');
      },
    );

    test(
      'readTagForWrite does not split single artist containing slash or enumeration comma',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-slash-artist-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/acdc.flac');

        List<int> le32(int value) => [
          value & 0xFF,
          (value >> 8) & 0xFF,
          (value >> 16) & 0xFF,
          (value >> 24) & 0xFF,
        ];
        const comments = ['ARTIST=AC/DC', 'ALBUMARTIST=22/7'];
        final vorbisPayload = <int>[
          ...le32(4),
          ...('test'.codeUnits),
          ...le32(comments.length),
          for (final comment in comments) ...[
            ...le32(comment.length),
            ...comment.codeUnits,
          ],
        ];
        // Valid 34-byte STREAMINFO (44100 Hz, 2ch, 16-bit, 44100 samples) so
        // audio_metadata_reader does not divide by zero on sampleRate == 0.
        final streamInfo = List<int>.filled(34, 0)
          ..[10] = 0x0A
          ..[11] = 0xC4
          ..[12] = 0x42
          ..[13] = 0xF0
          ..[16] = 0xAC
          ..[17] = 0x44;
        await file.writeAsBytes(
          buildFlac(
            blocks: [
              (type: 0, isLast: false, payload: streamInfo),
              (type: 4, isLast: true, payload: vorbisPayload),
            ],
          ),
          flush: true,
        );

        final enriched = await MetadataService.readTagForWrite(
          file.path,
          reader: (_) async => at.Tag(
            title: 'Back In Black',
            trackArtist: 'AC/DC',
            albumArtist: '22/7',
            pictures: const [],
          ),
          repairer: (_) async => false,
        );

        expect(enriched?.trackArtist, 'AC/DC');
        expect(enriched?.albumArtist, '22/7');
      },
    );

    test(
      'readTagForWrite parses multi-value Vorbis artists after leading ID3v2 header on FLAC',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-id3v2-prefix-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/id3_prefixed.flac');

        List<int> le32(int value) => [
          value & 0xFF,
          (value >> 8) & 0xFF,
          (value >> 16) & 0xFF,
          (value >> 24) & 0xFF,
        ];
        const comments = ['ARTIST=Artist One', 'ARTIST=Artist Two'];
        final vorbisPayload = <int>[
          ...le32(4),
          ...('test'.codeUnits),
          ...le32(comments.length),
          for (final comment in comments) ...[
            ...le32(comment.length),
            ...comment.codeUnits,
          ],
        ];
        final flacBytes = buildFlac(
          blocks: [
            (type: 0, isLast: false, payload: List<int>.filled(34, 0)),
            (type: 4, isLast: true, payload: vorbisPayload),
          ],
        );
        // Valid 10-byte ID3v2.3 header with 16-byte payload (synchsafe 0,0,0,16).
        final id3Prefix = <int>[
          0x49,
          0x44,
          0x33,
          0x03,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x10,
          ...List<int>.filled(16, 0),
        ];
        await file.writeAsBytes([...id3Prefix, ...flacBytes], flush: true);

        final enriched = await MetadataService.readTagForWrite(
          file.path,
          reader: (_) async => at.Tag(
            title: 'Song',
            trackArtist: 'Artist One',
            pictures: const [],
          ),
          repairer: (_) async => false,
        );

        expect(enriched?.trackArtist, 'Artist One; Artist Two');
      },
    );

    test(
      'getTagDetails preserves structured multi-value artists containing delimiters',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'BragiMint-flac-structured-artists-',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/multi.flac');

        List<int> le32(int value) => [
          value & 0xFF,
          (value >> 8) & 0xFF,
          (value >> 16) & 0xFF,
          (value >> 24) & 0xFF,
        ];
        const comments = [
          'ARTIST=AC/DC',
          'ARTIST=22/7',
          'ALBUMARTIST=A/B',
          'ALBUMARTIST=C;D',
        ];
        final vorbisPayload = <int>[
          ...le32(4),
          ...('test'.codeUnits),
          ...le32(comments.length),
          for (final comment in comments) ...[
            ...le32(comment.length),
            ...comment.codeUnits,
          ],
        ];
        // Valid 34-byte STREAMINFO (44100 Hz, 2ch, 16-bit, 44100 samples) so
        // audio_metadata_reader does not divide by zero on sampleRate == 0.
        final streamInfo = List<int>.filled(34, 0)
          ..[10] = 0x0A
          ..[11] = 0xC4
          ..[12] = 0x42
          ..[13] = 0xF0
          ..[16] = 0xAC
          ..[17] = 0x44;
        await file.writeAsBytes(
          buildFlac(
            blocks: [
              (type: 0, isLast: false, payload: streamInfo),
              (type: 4, isLast: true, payload: vorbisPayload),
            ],
          ),
          flush: true,
        );

        final details = await MetadataService.getTagDetails(file.path);
        expect(details?.artists?.rawTrackArtists, ['AC/DC', '22/7']);
        expect(details?.artists?.trackArtist, 'AC/DC; 22/7');
        expect(details?.artists?.rawAlbumArtists, ['A/B', 'C;D']);
        expect(details?.artists?.albumArtist, 'A/B; C;D');
      },
    );

    test(
      'writeEmbeddedLyrics with null clears lyrics while preserving other tags',
      () async {
        at.Tag? writtenTag;
        await MetadataService.writeEmbeddedLyrics(
          'dummy.flac',
          null,
          reader: (_) async => at.Tag(
            title: 'Song',
            trackArtist: 'Artist',
            album: 'Album',
            lyrics: '[00:01.00]Initial',
            pictures: const [],
          ),
          writer: (_, tag) async => writtenTag = tag,
          repairer: (_) async => false,
        );

        expect(writtenTag, isNotNull);
        expect(writtenTag!.lyrics, isNull);
        expect(writtenTag!.title, 'Song');
        expect(writtenTag!.trackArtist, 'Artist');
        expect(writtenTag!.album, 'Album');
      },
    );

    test(
      'readEmbeddedLyrics returns null for blank lyrics and preserves text',
      () async {
        expect(
          await MetadataService.readEmbeddedLyrics(
            'dummy.flac',
            reader: (_) async => at.Tag(lyrics: '   ', pictures: const []),
          ),
          isNull,
        );
        expect(
          await MetadataService.readEmbeddedLyrics(
            'dummy.flac',
            reader: (_) async =>
                at.Tag(lyrics: '[00:01.00]Line', pictures: const []),
          ),
          '[00:01.00]Line',
        );
      },
    );

    test('leadingId3v2Offset validates header, version, MSB, and footer', () {
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x49,
          0x44,
          0x33,
          0x03,
          0x00,
          0x00,
          0x00,
          0x00,
          0x01,
          0x00,
        ]),
        10 + 128,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x49,
          0x44,
          0x33,
          0x04,
          0x00,
          0x10,
          0x00,
          0x00,
          0x00,
          0x05,
        ]),
        10 + 5 + 10,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([0x49, 0x44, 0x33, 0x03]),
        isNull,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x66,
          0x4C,
          0x61,
          0x43,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
        ]),
        isNull,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x49,
          0x44,
          0x33,
          0xFF,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
        ]),
        isNull,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x49,
          0x44,
          0x33,
          0x03,
          0xFF,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
        ]),
        isNull,
      );
      expect(
        Mp3ArtistTagParser.leadingId3v2Offset([
          0x49,
          0x44,
          0x33,
          0x03,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x80,
        ]),
        isNull,
      );
    });

    test('ArtistNameService.buildArtistMap separates collections and raw', () {
      final fromCollections = ArtistNameService.buildArtistMap(
        trackCollections: [
          [' A\nB ', 'A\nB', 'C'],
        ],
        albumCollections: [
          [' Album ', ' '],
        ],
      );
      expect(fromCollections[AppConstants.tagArtistTrackKey], ['A\nB', 'C']);
      expect(fromCollections[AppConstants.tagArtistAlbumKey], ['Album']);

      final fromRaw = ArtistNameService.buildArtistMap(
        rawTrackArtists: ['A\u200B\u0000B\r\nC', 'A'],
        rawAlbumArtists: ['X\nY'],
      );
      expect(fromRaw[AppConstants.tagArtistTrackKey], ['A', 'B', 'C']);
      expect(fromRaw[AppConstants.tagArtistAlbumKey], ['X', 'Y']);
    });

    test(
      'Mp3ArtistTagParser rejects compressed ID3 frame decompression bombs',
      () {
        final rawBomb = [
          0,
          ...List<int>.filled(AppConstants.id3TextFrameMaxBytes + 1024, 0x41),
        ];
        final compressed = zlib.encode(rawBomb);
        final v3Payload = [
          (rawBomb.length >> 24) & 0xFF,
          (rawBomb.length >> 16) & 0xFF,
          (rawBomb.length >> 8) & 0xFF,
          rawBomb.length & 0xFF,
          ...compressed,
        ];
        expect(
          MetadataService.decodeId3TextFrameValuesForTest(
            v3Payload,
            majorVersion: 3,
            formatFlags: 0x80,
          ),
          isEmpty,
        );
        int synch(int v, int shift) => (v >> shift) & 0x7F;
        final v4Payload = [
          synch(rawBomb.length, 21),
          synch(rawBomb.length, 14),
          synch(rawBomb.length, 7),
          synch(rawBomb.length, 0),
          ...compressed,
        ];
        expect(
          MetadataService.decodeId3TextFrameValuesForTest(
            v4Payload,
            majorVersion: 4,
            formatFlags: 0x09,
          ),
          isEmpty,
        );
      },
    );

    test('VorbisArtistTagParser falls back to legacy ALBUM ARTIST key', () {
      final comments = [
        'ARTIST=Track A',
        'ALBUMARTIST=',
        'ALBUM ARTIST=Legacy Album',
      ];
      final builder = BytesBuilder();
      void writeU32Le(int v) => builder.add([
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ]);
      writeU32Le(0);
      writeU32Le(comments.length);
      for (final c in comments) {
        final bytes = utf8.encode(c);
        writeU32Le(bytes.length);
        builder.add(bytes);
      }
      final parsed = MetadataService.parseVorbisCommentBlockForTest(
        builder.toBytes(),
      );
      expect(parsed[AppConstants.tagArtistTrackKey], ['Track A']);
      expect(parsed[AppConstants.tagArtistAlbumKey], ['Legacy Album']);
    });

    test(
      'Mp3ArtistTagParser rejects oversized ID3 extended header and skips oversized frames',
      () {
        final tempDir = Directory.systemTemp.createTempSync('mp3_bounds_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        // 1) ID3v2.3 with extended header size exceeding tagEnd -> empty map.
        final badExtFile = File('${tempDir.path}/bad_ext.mp3');
        badExtFile.writeAsBytesSync([
          0x49, 0x44, 0x33, // ID3
          3, 0, // v2.3
          0x40, // extended header flag
          0, 0, 0, 10, // tagSize = 10
          0, 0, 0, 100, // ext header size = 100 (> tagEnd)
          0, 0, 0, 0, 0, 0,
        ]);
        final badExt = Mp3ArtistTagParser.readArtists(badExtFile.path);
        expect(badExt[AppConstants.tagArtistTrackKey], isEmpty);
        expect(badExt[AppConstants.tagArtistAlbumKey], isEmpty);

        // 1b) ID3v2.4 with truncated extended header size (< 4) -> empty map.
        final shortV4ExtFile = File('${tempDir.path}/short_v4_ext.mp3');
        shortV4ExtFile.writeAsBytesSync([
          0x49, 0x44, 0x33, // ID3
          4, 0, // v2.4
          0x40, // extended header flag
          0, 0, 0, 10, // tagSize = 10
          0, 0, 0, 2, // ext header size = 2 (< 4)
          0, 0, 0, 0, 0, 0,
        ]);
        final shortV4Ext = Mp3ArtistTagParser.readArtists(shortV4ExtFile.path);
        expect(shortV4Ext[AppConstants.tagArtistTrackKey], isEmpty);
        expect(shortV4Ext[AppConstants.tagArtistAlbumKey], isEmpty);

        // 2) Oversized TPE1 + non-artist APIC frame followed by valid TPE2.
        final oversizedLen = AppConstants.id3TextFrameMaxBytes + 16;
        final apicPayload = [0, 1, 2, 3];
        final tpe2Payload = [3, ...utf8.encode('Valid Album Artist')];
        final totalTagSize =
            10 +
            oversizedLen +
            10 +
            apicPayload.length +
            10 +
            tpe2Payload.length;
        int synch(int v, int shift) => (v >> shift) & 0x7F;
        final skipFile = File('${tempDir.path}/skip_oversized.mp3');
        final bytes = BytesBuilder()
          ..add([
            0x49,
            0x44,
            0x33,
            3,
            0,
            0,
            synch(totalTagSize, 21),
            synch(totalTagSize, 14),
            synch(totalTagSize, 7),
            synch(totalTagSize, 0),
          ])
          ..add(utf8.encode('TPE1'))
          ..add([
            (oversizedLen >> 24) & 0xFF,
            (oversizedLen >> 16) & 0xFF,
            (oversizedLen >> 8) & 0xFF,
            oversizedLen & 0xFF,
            0,
            0,
          ])
          ..add(Uint8List(oversizedLen))
          ..add(utf8.encode('APIC'))
          ..add([0, 0, 0, apicPayload.length, 0, 0])
          ..add(apicPayload)
          ..add(utf8.encode('TPE2'))
          ..add([0, 0, 0, tpe2Payload.length, 0, 0])
          ..add(tpe2Payload);
        skipFile.writeAsBytesSync(bytes.toBytes());
        final result = Mp3ArtistTagParser.readArtists(skipFile.path);
        expect(result[AppConstants.tagArtistTrackKey], isEmpty);
        expect(result[AppConstants.tagArtistAlbumKey], ['Valid Album Artist']);
      },
    );

    test('VorbisArtistTagParser enforces comment block size bounds', () {
      final tempDir = Directory.systemTemp.createTempSync(
        'vorbis_bounds_test_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));

      Uint8List buildCommentPayload(int padLen) {
        final padComment = BytesBuilder()
          ..add(utf8.encode('PAD='))
          ..add(Uint8List(padLen)..fillRange(0, padLen, 0x61));
        final padBytes = padComment.toBytes();
        final artistBytes = utf8.encode('ARTIST=Alice');
        List<int> u32le(int v) => [
          v & 0xFF,
          (v >> 8) & 0xFF,
          (v >> 16) & 0xFF,
          (v >> 24) & 0xFF,
        ];
        return (BytesBuilder()
              ..add(u32le(0)) // vendorLen
              ..add(u32le(2)) // commentCount
              ..add(u32le(padBytes.length))
              ..add(padBytes)
              ..add(u32le(artistBytes.length))
              ..add(artistBytes))
            .toBytes();
      }

      void writeFlac(File file, Uint8List payload) {
        final len = payload.length;
        file.writeAsBytesSync(
          (BytesBuilder()
                ..add([
                  0x66, 0x4C, 0x61, 0x43, // fLaC
                  0x84, // isLast=1, blockType=4 (VORBIS_COMMENT)
                  (len >> 16) & 0xFF,
                  (len >> 8) & 0xFF,
                  len & 0xFF,
                ])
                ..add(payload))
              .toBytes(),
        );
      }

      void writeOgg(File file, Uint8List payload, {required int pageSize}) {
        final ogg = BytesBuilder();
        void writePage(List<int> pagePayload) {
          final fullSegs = pagePayload.length ~/ 255;
          final rem = pagePayload.length % 255;
          final segCount = fullSegs + (rem > 0 ? 1 : 0);
          ogg
            ..add(utf8.encode('OggS'))
            ..add(Uint8List(22))
            ..addByte(segCount)
            ..add(List<int>.filled(fullSegs, 255));
          if (rem > 0) ogg.addByte(rem);
          ogg.add(pagePayload);
        }

        final fullStream =
            (BytesBuilder()
                  ..add(utf8.encode('OpusTags'))
                  ..add(payload))
                .toBytes();
        for (var off = 0; off < fullStream.length; off += pageSize) {
          final end = (off + pageSize < fullStream.length)
              ? off + pageSize
              : fullStream.length;
          writePage(fullStream.sublist(off, end));
        }
        file.writeAsBytesSync(ogg.toBytes());
      }

      // 1) Below-limit control: complete artist-bearing payloads preserve Alice.
      final validPayload = buildCommentPayload(64);
      final validFlac = File('${tempDir.path}/valid.flac');
      writeFlac(validFlac, validPayload);
      expect(
        VorbisArtistTagParser.readArtists(
          validFlac.path,
        )[AppConstants.tagArtistTrackKey],
        ['Alice'],
      );
      final validOgg = File('${tempDir.path}/valid.ogg');
      writeOgg(validOgg, validPayload, pageSize: 32);
      expect(
        VorbisArtistTagParser.readArtists(
          validOgg.path,
        )[AppConstants.tagArtistTrackKey],
        ['Alice'],
      );

      // 2) Above-limit complete artist-bearing payloads are rejected by size cap.
      final oversizedPayload = buildCommentPayload(
        AppConstants.vorbisCommentMaxBytes,
      );
      final oversizedFlac = File('${tempDir.path}/oversized.flac');
      writeFlac(oversizedFlac, oversizedPayload);
      final flacParsed = VorbisArtistTagParser.readArtists(oversizedFlac.path);
      expect(flacParsed[AppConstants.tagArtistTrackKey], isEmpty);
      expect(flacParsed[AppConstants.tagArtistAlbumKey], isEmpty);

      final oversizedOgg = File('${tempDir.path}/oversized.ogg');
      writeOgg(oversizedOgg, oversizedPayload, pageSize: 255 * 255);
      final oggParsed = VorbisArtistTagParser.readArtists(oversizedOgg.path);
      expect(oggParsed[AppConstants.tagArtistTrackKey], isEmpty);
      expect(oggParsed[AppConstants.tagArtistAlbumKey], isEmpty);

      // 3) Truncated FLAC header with no payload still fails safely.
      final truncatedFlac = File('${tempDir.path}/truncated.flac');
      truncatedFlac.writeAsBytesSync([0x66, 0x4C, 0x61, 0x43, 0x84, 0, 0, 32]);
      expect(
        VorbisArtistTagParser.readArtists(
          truncatedFlac.path,
        )[AppConstants.tagArtistTrackKey],
        isEmpty,
      );
    });
  });
}
