import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:bragimint/services/ffmpeg_binary_service.dart';

import 'support/process_fakes.dart';

void main() {
  late Directory tempDir;
  late File fakeFfmpeg;
  late File fakeFfprobe;
  const service = FfmpegBinaryService();

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bragimint_ffmpeg_test_');
    fakeFfmpeg = File(
      p.join(tempDir.path, FfmpegBinaryService.executableName('ffmpeg')),
    )..writeAsStringSync('');
    fakeFfprobe = File(
      p.join(tempDir.path, FfmpegBinaryService.executableName('ffprobe')),
    )..writeAsStringSync('');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('uses custom paths with custom source when both exist', () async {
    final result = await service.resolveDetailed(
      customFfmpegPath: fakeFfmpeg.path,
      customFfprobePath: fakeFfprobe.path,
    );
    expect(result.isFound, isTrue);
    expect(result.paths?.ffmpegPath, fakeFfmpeg.path);
    expect(result.paths?.ffprobePath, fakeFfprobe.path);
    expect(result.paths?.ffmpegSource, FfmpegBinarySource.custom);
    expect(result.paths?.ffprobeSource, FfmpegBinarySource.custom);
  });

  test(
    'reports explicit error instead of falling back on invalid custom ffmpeg',
    () async {
      final missing = p.join(tempDir.path, 'missing_ffmpeg.exe');
      final result = await service.resolveDetailed(
        customFfmpegPath: missing,
        customFfprobePath: fakeFfprobe.path,
      );
      expect(result.isFound, isFalse);
      expect(result.errorKind, FfmpegBinaryErrorKind.customFfmpegInvalid);
      expect(result.errorPath, missing);
      expect(result.effectiveFfmpegStatus.isInvalid, isTrue);
      expect(result.effectiveFfprobeStatus.isFound, isTrue);
      expect(result.effectiveFfprobeStatus.path, fakeFfprobe.path);
      expect(result.effectiveFfprobeStatus.source, FfmpegBinarySource.custom);
      expect(await service.resolveFfmpeg(customFfmpegPath: missing), isNull);
    },
  );

  test(
    'reports explicit error instead of falling back on invalid custom ffprobe',
    () async {
      final missing = p.join(tempDir.path, 'missing_ffprobe.exe');
      final result = await service.resolveDetailed(
        customFfmpegPath: fakeFfmpeg.path,
        customFfprobePath: missing,
      );
      expect(result.isFound, isFalse);
      expect(result.errorKind, FfmpegBinaryErrorKind.customFfprobeInvalid);
      expect(result.errorPath, missing);
      expect(result.effectiveFfmpegStatus.isFound, isTrue);
      expect(result.effectiveFfmpegStatus.path, fakeFfmpeg.path);
      expect(result.effectiveFfprobeStatus.isInvalid, isTrue);
    },
  );

  test('matches executables inside a selected directory', () async {
    final matched = await service.matchBinariesInDirectory(tempDir.path);
    expect(matched.ffmpegPath, fakeFfmpeg.path);
    expect(matched.ffprobePath, fakeFfprobe.path);
  });

  group('validateBinary', () {
    test('accepts matching tool output including malformed UTF-8', () async {
      final ok = await service.validateBinary(
        fakeFfmpeg.path,
        expectedTool: 'ffmpeg',
        startProcess: (_, _) async => FakeProcess(
          exitCode: 0,
          stdoutBytes: [0xff, 0xfe, ...utf8.encode('ffmpeg version 7.1')],
        ),
      );
      expect(ok, isTrue);
    });

    test('rejects wrong tool name and non-zero exit code', () async {
      final wrongTool = await service.validateBinary(
        fakeFfmpeg.path,
        expectedTool: 'ffmpeg',
        startProcess: (_, _) async => FakeProcess(
          exitCode: 0,
          stdoutBytes: utf8.encode('ffprobe version 7.1'),
        ),
      );
      final nonZero = await service.validateBinary(
        fakeFfmpeg.path,
        expectedTool: 'ffmpeg',
        startProcess: (_, _) async => FakeProcess(
          exitCode: 1,
          stdoutBytes: utf8.encode('ffmpeg version 7.1'),
        ),
      );
      expect(wrongTool, isFalse);
      expect(nonZero, isFalse);
    });

    test('returns false and escalates kill on timeout', () async {
      final process = FakeProcess(hang: true);
      final ok = await service.validateBinary(
        fakeFfmpeg.path,
        expectedTool: 'ffmpeg',
        timeout: const Duration(milliseconds: 20),
        startProcess: (_, _) async => process,
      );
      expect(ok, isFalse);
      expect(process.killSignals, [
        ProcessSignal.sigterm,
        ProcessSignal.sigkill,
      ]);
    });
  });
}
