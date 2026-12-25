import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations_en.dart';
import 'package:bragimint/services/error_message_mapper.dart';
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
        expect(utf16Result.hasDecodingWarning, isFalse);
        expect(utf16Result.sidecarText, lrcText);

        // UTF-8 BOM stripped cleanly without warning
        final utf8BomFile = File(p.join(dir.path, 'bom.lrc'));
        await utf8BomFile.writeAsBytes([
          0xEF,
          0xBB,
          0xBF,
          ...utf8.encode('[00:01.00]你好'),
        ]);
        final bomLoaded = await service.readLyricFile(utf8BomFile.path);
        expect(bomLoaded.text, '[00:01.00]你好');
        expect(bomLoaded.hasDecodingWarning, isFalse);

        // Legacy GBK bytes for "[00:02.00]你好": decoded cleanly on Windows via GB18030.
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
        if (Platform.isWindows) {
          expect(gbkResult.sidecarText, '[00:02.00]你好');
          expect(gbkResult.hasDecodingWarning, isFalse);
        } else {
          expect(gbkResult.hasDecodingWarning, isTrue);
        }

        // Truly malformed non-UTF-8 / non-GB18030 bytes always warn.
        final badAudio = p.join(dir.path, 'bad.mp3');
        await File(
          p.join(dir.path, 'bad.lrc'),
        ).writeAsBytes([...utf8.encode('[00:03.00]'), 0xFF, 0xFF, 0x80]);
        final badResult = await service.inspectLocalLyrics(
          badAudio,
          hasPreloadedEmbeddedLyrics: true,
        );
        expect(badResult.syncType, LyricSyncType.line);
        expect(badResult.hasDecodingWarning, isTrue);

        // UTF-16 BE BOM
        final utf16BeAudio = p.join(dir.path, 'utf16be.mp3');
        final utf16BeBytes = <int>[0xFE, 0xFF];
        for (final unit in lrcText.codeUnits) {
          utf16BeBytes
            ..add((unit >> 8) & 0xFF)
            ..add(unit & 0xFF);
        }
        await File(p.join(dir.path, 'utf16be.lrc')).writeAsBytes(utf16BeBytes);
        final utf16BeResult = await service.inspectLocalLyrics(
          utf16BeAudio,
          hasPreloadedEmbeddedLyrics: true,
        );
        expect(utf16BeResult.syncType, LyricSyncType.line);
        expect(utf16BeResult.sidecarPath, p.join(dir.path, 'utf16be.lrc'));
        expect(utf16BeResult.hasDecodingWarning, isFalse);
        expect(utf16BeResult.sidecarText, lrcText);

        // Odd-length UTF-16 LE triggers decoding warning
        final oddUtf16File = File(p.join(dir.path, 'odd_utf16.lrc'));
        await oddUtf16File.writeAsBytes([...utf16Bytes, 0x41]);
        final oddLoaded = await service.readLyricFile(oddUtf16File.path);
        expect(oddLoaded.hasDecodingWarning, isTrue);
      },
    );

    test(
      'writeLyrics writes and overwrites sidecar atomically without temp leftovers',
      () async {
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
        expect(
          dir.listSync().where((e) => p.basename(e.path).contains('.tmp')),
          isEmpty,
        );

        final overwrittenPath = await service.writeLyrics(
          audioFilePath: audioPath,
          formattedText: '[00:02.00]Updated lyrics',
          saveTarget: LyricSaveTarget.sidecar,
          outputFormat: LyricOutputFormat.lineLrc,
        );
        expect(overwrittenPath, sidecarPath);
        expect(
          await File(sidecarPath).readAsString(),
          '[00:02.00]Updated lyrics',
        );
        expect(
          dir.listSync().where((e) => p.basename(e.path).contains('.tmp')),
          isEmpty,
        );
      },
    );

    test(
      'custom sidecarDirectory writes to missing folder and takes inspection priority',
      () async {
        final root = await Directory.systemTemp.createTemp('lyrics_sidecar_');
        addTearDown(() => root.delete(recursive: true));
        final audioDir = Directory(p.join(root.path, 'audio'));
        await audioDir.create(recursive: true);
        final customDir = p.join(root.path, 'custom_lrc', 'nested');
        final audioPath = p.join(audioDir.path, 'track.flac');

        final written = await service.writeLyrics(
          audioFilePath: audioPath,
          formattedText: '[00:01.00]Custom[00:02.00]Dir',
          saveTarget: LyricSaveTarget.sidecar,
          outputFormat: LyricOutputFormat.verbatimLrc,
          sidecarDirectory: customDir,
        );
        expect(written, p.join(customDir, 'track.lrc'));
        expect(await File(written!).exists(), isTrue);

        // Also place a lower-sync fallback in audio folder; custom verbatim wins.
        await File(
          p.join(audioDir.path, 'track.lrc'),
        ).writeAsString('[00:01.00]AudioDir');
        final inspection = await service.inspectLocalLyrics(
          audioPath,
          hasPreloadedEmbeddedLyrics: true,
          sidecarDirectory: customDir,
        );
        expect(inspection.sidecarPath, written);
        expect(inspection.syncType, LyricSyncType.verbatim);

        // Falls back to audio folder when custom folder has no sidecar for another track.
        final otherAudio = p.join(audioDir.path, 'other.flac');
        final otherSidecar = p.join(audioDir.path, 'other.lrc');
        await File(otherSidecar).writeAsString('[00:05.00]Fallback');
        final fallback = await service.inspectLocalLyrics(
          otherAudio,
          hasPreloadedEmbeddedLyrics: true,
          sidecarDirectory: customDir,
        );
        expect(fallback.sidecarPath, otherSidecar);
        expect(fallback.syncType, LyricSyncType.line);

        // Configured sidecarDirectory stays authoritative even if audio folder has higher sync.
        final authAudio = p.join(audioDir.path, 'auth.flac');
        final customLine = p.join(customDir, 'auth.lrc');
        final audioVerbatim = p.join(audioDir.path, 'auth.ttml');
        await File(customLine).writeAsString('[00:01.00]CustomLine');
        await File(audioVerbatim).writeAsString(
          '<tt><body><div><p begin="1s" end="2s"><span begin="1s" end="2s">AudioVerb</span></p></div></body></tt>',
        );
        final authInspection = await service.inspectLocalLyrics(
          authAudio,
          hasPreloadedEmbeddedLyrics: true,
          sidecarDirectory: customDir,
        );
        expect(authInspection.sidecarPath, customLine);
        expect(authInspection.syncType, LyricSyncType.line);
      },
    );

    test(
      'writeLyrics in both mode does not write sidecar when embedded write fails',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('lyrics_both_');
        addTearDown(() => tempDir.delete(recursive: true));
        final missingAudio = p.join(tempDir.path, 'missing.flac');
        final sidecarPath = p.join(tempDir.path, 'missing.lrc');
        var embeddedWriteAttempts = 0;
        String? capturedPath;
        String? capturedText;
        final failingService = LyricsIoService(
          embeddedWriter: (path, text) async {
            embeddedWriteAttempts++;
            capturedPath = path;
            capturedText = text;
            throw FileSystemException('Missing audio file', path);
          },
        );

        await expectLater(
          failingService.writeLyrics(
            audioFilePath: missingAudio,
            formattedText: '[00:01.00]Hello',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(embeddedWriteAttempts, 1);
        expect(capturedPath, missingAudio);
        expect(capturedText, '[00:01.00]Hello');
        expect(await File(sidecarPath).exists(), isFalse);

        // Pre-existing sidecar must remain untouched when embedded write fails.
        final existingSidecar = File(sidecarPath);
        await existingSidecar.writeAsString('[00:00.50]Existing');
        await expectLater(
          failingService.writeLyrics(
            audioFilePath: missingAudio,
            formattedText: '[00:01.00]Hello',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(await existingSidecar.readAsString(), '[00:00.50]Existing');
      },
    );

    test(
      'writeLyrics in both mode rolls back embedded lyrics when sidecar replace fails',
      () async {
        final dir = await Directory.systemTemp.createTemp('lyrics_rollback_');
        addTearDown(() => dir.delete(recursive: true));
        final audioPath = p.join(dir.path, 'song.flac');

        // 1. Rollback restores previous embedded lyrics and rethrows original error.
        final writes = <String?>[];
        final rollbackService = LyricsIoService(
          embeddedReader: (_) async => '[00:00.50]Old embedded',
          embeddedWriter: (_, text) async => writes.add(text),
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Disk full'),
        );
        await expectLater(
          rollbackService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(writes, ['[00:01.00]New lyrics', '[00:00.50]Old embedded']);

        // 2. Rollback clears embedded lyrics (writes null) when none existed before.
        final clearWrites = <String?>[];
        final clearRollbackService = LyricsIoService(
          embeddedReader: (_) async => null,
          embeddedWriter: (_, text) async => clearWrites.add(text),
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Disk full'),
        );
        await expectLater(
          clearRollbackService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(clearWrites, ['[00:01.00]New lyrics', null]);

        // 3a. Rollback throws before mutating disk -> re-read confirms new lyrics remain saved.
        var writeCalls = 0;
        String? diskEmbedded = '[00:00.50]Old embedded';
        final failedRollbackService = LyricsIoService(
          embeddedReader: (_) async => diskEmbedded,
          embeddedWriter: (_, text) async {
            writeCalls++;
            if (writeCalls == 2) {
              throw const FileSystemException('Rollback failed');
            }
            diskEmbedded = text;
          },
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Sidecar locked'),
        );
        await expectLater(
          failedRollbackService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(
            isA<LyricPartialSaveException>().having(
              (e) => e.embeddedSaved,
              'embeddedSaved',
              isTrue,
            ),
          ),
        );

        // 3b. Rollback restores old lyrics on disk then throws (e.g. post-write FLAC repair)
        // -> re-read confirms rollback succeeded and rethrows original sidecar error.
        var repairWriteCalls = 0;
        String? repairDiskEmbedded = '[00:00.50]Old embedded';
        final repairFailRollbackService = LyricsIoService(
          embeddedReader: (_) async => repairDiskEmbedded,
          embeddedWriter: (_, text) async {
            repairWriteCalls++;
            repairDiskEmbedded = text;
            if (repairWriteCalls == 2) {
              throw const FileSystemException('FLAC repair out of space');
            }
          },
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Sidecar locked'),
        );
        await expectLater(
          repairFailRollbackService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(isA<FileSystemException>()),
        );

        // 3c. Rollback fails and post-failure re-read also throws
        // -> reports unknown state (embeddedSaved: false).
        var unknownReadCalls = 0;
        var unknownWriteCalls = 0;
        final unknownRollbackService = LyricsIoService(
          embeddedReader: (_) async {
            unknownReadCalls++;
            if (unknownReadCalls == 1) return '[00:00.50]Old embedded';
            throw const FileSystemException('Verify read failed');
          },
          embeddedWriter: (_, _) async {
            unknownWriteCalls++;
            if (unknownWriteCalls == 2) {
              throw const FileSystemException('Rollback failed');
            }
          },
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Sidecar locked'),
        );
        await expectLater(
          unknownRollbackService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(
            isA<LyricPartialSaveException>().having(
              (e) => e.embeddedSaved,
              'embeddedSaved',
              isFalse,
            ),
          ),
        );

        // 4. When pre-write snapshot read fails, does not wipe embedded lyrics on rollback.
        final snapshotFailWrites = <String?>[];
        final snapshotFailService = LyricsIoService(
          embeddedReader: (_) async =>
              throw const FileSystemException('Read failed'),
          embeddedWriter: (_, text) async => snapshotFailWrites.add(text),
          fileReplacer: (_, _) async =>
              throw const FileSystemException('Sidecar locked'),
        );
        await expectLater(
          snapshotFailService.writeLyrics(
            audioFilePath: audioPath,
            formattedText: '[00:01.00]New lyrics',
            saveTarget: LyricSaveTarget.both,
            outputFormat: LyricOutputFormat.lineLrc,
          ),
          throwsA(
            isA<LyricPartialSaveException>().having(
              (e) => e.embeddedSaved,
              'embeddedSaved',
              isTrue,
            ),
          ),
        );
        expect(snapshotFailWrites, ['[00:01.00]New lyrics']);
      },
    );

    test(
      'readLyricFile rejects files exceeding lyricTextMaxBytes and inspectLocalLyrics skips them',
      () async {
        final dir = await Directory.systemTemp.createTemp('lyrics_size_cap_');
        addTearDown(() => dir.delete(recursive: true));
        final audioPath = p.join(dir.path, 'huge.flac');
        final lrcFile = File(p.join(dir.path, 'huge.lrc'));
        final raf = await lrcFile.open(mode: FileMode.write);
        await raf.truncate(AppConstants.lyricTextMaxBytes + 1);
        await raf.close();

        await expectLater(
          service.readLyricFile(lrcFile.path),
          throwsFormatException,
        );
        final inspection = await service.inspectLocalLyrics(
          audioPath,
          hasPreloadedEmbeddedLyrics: true,
        );
        expect(inspection.sidecarPath, isNull);
        expect(inspection.syncType, LyricSyncType.none);
        await expectLater(
          service.inspectLocalLyrics(
            audioPath,
            hasPreloadedEmbeddedLyrics: true,
            throwOnReadError: true,
          ),
          throwsFormatException,
        );

        final failingEmbeddedService = LyricsIoService(
          embeddedReader: (_) async => throw const PathAccessException(
            '/a.flac',
            OSError('Access denied', 5),
          ),
        );
        final bestEffort = await failingEmbeddedService.inspectLocalLyrics(
          audioPath,
        );
        expect(bestEffort.hasEmbeddedLyric, isFalse);
        await expectLater(
          failingEmbeddedService.inspectLocalLyrics(
            audioPath,
            throwOnReadError: true,
          ),
          throwsA(isA<PathAccessException>()),
        );
      },
    );

    test('ErrorMessageMapper unwraps LyricPartialSaveException cause', () {
      final l10n = AppLocalizationsEn();
      expect(
        ErrorMessageMapper.format(
          const LyricPartialSaveException(
            PathAccessException('/a.lrc', OSError('Access denied', 5)),
            embeddedSaved: true,
          ),
          l10n,
        ),
        l10n.errorPermissionDenied,
      );
      expect(
        ErrorMessageMapper.format(
          const LyricPartialSaveException(
            FormatException('corrupt'),
            embeddedSaved: true,
          ),
          l10n,
        ),
        l10n.errorInvalidFormat,
      );
      expect(
        ErrorMessageMapper.format(
          const LyricPartialSaveException(
            SocketException('offline'),
            embeddedSaved: true,
          ),
          l10n,
        ),
        l10n.errorNetworkFailed,
      );
    });
  });
}
