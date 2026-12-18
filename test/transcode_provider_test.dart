import 'package:flutter_test/flutter_test.dart';
import 'package:bragimint/constants.dart';
import 'package:bragimint/providers/transcode_provider.dart';
import 'package:bragimint/services/ffmpeg_binary_service.dart';
import 'package:bragimint/services/file_task_coordinator.dart';

class _TestBinaryService extends FfmpegBinaryService {
  const _TestBinaryService();

  @override
  FfmpegBinaryPaths? resolve({String? executablePath}) =>
      const FfmpegBinaryPaths(ffmpegPath: 'ffmpeg', ffprobePath: 'ffprobe');
}

void main() {
  group('numeric setting input', () {
    test('accepts allowed MP3 bitrate', () {
      final provider = TranscodeProvider();
      addTearDown(provider.dispose);

      provider.setMp3BitRateKbps(192);
      expect(provider.mp3BitRateKbps, 192);
    });

    test('accepts concurrency in range and rejects out-of-range values', () {
      final provider = TranscodeProvider();
      addTearDown(provider.dispose);

      expect(provider.trySetConcurrency(' 4 '), isTrue);
      expect(provider.concurrency, 4);

      expect(provider.trySetConcurrency('0'), isFalse);
      expect(provider.trySetConcurrency('6'), isFalse);
      expect(provider.concurrency, 4);
    });
  });

  test(
    'updates queued TranscodeItem inputPath on coordinator rename',
    () async {
      final coordinator = FileTaskCoordinator();
      final provider = TranscodeProvider(
        coordinator: coordinator,
        binaryService: const _TestBinaryService(),
        probeRunner: (_, args) async =>
            '{"format":{"format_name":"flac","duration":"120.0"},'
            '"streams":[{"codec_type":"audio","codec_name":"flac",'
            '"sample_rate":"96000","bits_per_raw_sample":"24"}]}',
      );
      addTearDown(provider.dispose);

      await provider.addFiles(['C:/Music/queued.flac']);
      final item = provider.items.single;
      item.status = TranscodeItemStatus.queued;

      coordinator.notifyFileRenamed(
        'C:/Music/queued.flac',
        'C:/Music/renamed.flac',
      );
      expect(identical(provider.items.single, item), isTrue);
      expect(item.inputPath, 'C:/Music/renamed.flac');
      expect(item.probeInfo?.path, 'C:/Music/renamed.flac');
    },
  );
}
