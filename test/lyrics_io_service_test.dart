import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/services/lyrics/lyrics_io_service.dart';

void main() {
  group('LyricsIoService', () {
    const service = LyricsIoService();

    test(
      'inspectLocalLyrics checks all sidecar extensions and picks highest sync level',
      () async {
        final dir = await Directory.systemTemp.createTemp('lyrics_io_');
        addTearDown(() => dir.delete(recursive: true));
        final audioPath = p.join(dir.path, 'track.flac');
        await File(audioPath).writeAsBytes(const [0, 1, 2, 3]);
        await File(
          p.join(dir.path, 'track.lrc'),
        ).writeAsString('[00:01.00]Line only');
        await File(p.join(dir.path, 'track.ttml')).writeAsString(
          '<tt><body><div><p begin="1s" end="2s">'
          '<span begin="1s" end="2s">Verbatim</span></p></div></body></tt>',
        );

        final result = await service.inspectLocalLyrics(
          audioPath,
          hasPreloadedEmbeddedLyrics: true,
          preloadedEmbeddedLyrics: null,
        );
        expect(result.syncType, LyricSyncType.verbatim);
        expect(result.sidecarPath, p.join(dir.path, 'track.ttml'));
      },
    );

    test(
      'inspectLocalLyrics reads UTF-16 BOM and non-UTF-8 sidecars without misreporting none',
      () async {
        final dir = await Directory.systemTemp.createTemp('lyrics_io_enc_');
        addTearDown(() => dir.delete(recursive: true));

        // UTF-16 LE BOM
        final utf16Audio = p.join(dir.path, 'utf16.mp3');
        const lrcText = '[00:01.00]Hello';
        final utf16Bytes = <int>[0xFF, 0xFE];
        for (final unit in lrcText.codeUnits) {
          utf16Bytes
            ..add(unit & 0xFF)
            ..add((unit >> 8) & 0xFF);
        }
        await File(p.join(dir.path, 'utf16.lrc')).writeAsBytes(utf16Bytes);
        final utf16Result = await service.inspectLocalLyrics(
          utf16Audio,
          hasPreloadedEmbeddedLyrics: true,
        );
        expect(utf16Result.syncType, LyricSyncType.line);
        expect(utf16Result.sidecarPath, p.join(dir.path, 'utf16.lrc'));

        // Legacy GBK / invalid UTF-8 bytes
        final gbkAudio = p.join(dir.path, 'gbk.mp3');
        await File(
          p.join(dir.path, 'gbk.lrc'),
        ).writeAsBytes([...utf8.encode('[00:02.00]'), 0xC4, 0xE3, 0xBA, 0xC3]);
        final gbkResult = await service.inspectLocalLyrics(
          gbkAudio,
          hasPreloadedEmbeddedLyrics: true,
        );
        expect(gbkResult.syncType, LyricSyncType.line);
        expect(gbkResult.sidecarPath, p.join(dir.path, 'gbk.lrc'));
      },
    );

    test('writeLyrics writes sidecar atomically', () async {
      final dir = await Directory.systemTemp.createTemp('lyrics_io_write_');
      addTearDown(() => dir.delete(recursive: true));
      final audioPath = p.join(dir.path, 'song.flac');
      final sidecarPath = await service.writeLyrics(
        audioFilePath: audioPath,
        formattedText: '[00:01.00]New lyrics',
        saveTarget: LyricSaveTarget.sidecar,
        outputFormat: LyricOutputFormat.lineLrc,
      );
      expect(sidecarPath, p.join(dir.path, 'song.lrc'));
      expect(await File(sidecarPath!).readAsString(), '[00:01.00]New lyrics');
    });
  });
}
