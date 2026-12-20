import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:bragimint/constants.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';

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

  test('uses custom paths with custom source when both exist', () {
    final result = service.resolveDetailed(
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
    () {
      final missing = p.join(tempDir.path, 'missing_ffmpeg.exe');
      final result = service.resolveDetailed(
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
      expect(service.resolveFfmpeg(customFfmpegPath: missing), isNull);
    },
  );

  test(
    'reports explicit error instead of falling back on invalid custom ffprobe',
    () {
      final missing = p.join(tempDir.path, 'missing_ffprobe.exe');
      final result = service.resolveDetailed(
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

  test('matches executables inside a selected directory', () {
    final matched = service.matchBinariesInDirectory(tempDir.path);
    expect(matched.ffmpegPath, fakeFfmpeg.path);
    expect(matched.ffprobePath, fakeFfprobe.path);
  });

  test('computes platform-appropriate executable names', () {
    expect(
      AppConstants.executableNameFor('ffmpeg', isWindows: true),
      'ffmpeg.exe',
    );
    expect(
      AppConstants.executableNameFor('ffmpeg', isWindows: false),
      'ffmpeg',
    );
    expect(
      AppConstants.executableNameFor('ffprobe', isWindows: true),
      'ffprobe.exe',
    );
    expect(
      AppConstants.executableNameFor('ffprobe', isWindows: false),
      'ffprobe',
    );
  });
}
