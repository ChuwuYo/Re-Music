import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:bragimint/constants.dart';
import 'package:bragimint/models/audio_probe_info.dart';
import 'package:bragimint/models/transcode_decision.dart';
import 'package:bragimint/models/transcode_item.dart';
import 'package:bragimint/models/transcode_request.dart';
import 'package:bragimint/services/probe_service.dart';
import 'package:bragimint/services/transcode_command_builder.dart';
import 'package:bragimint/services/transcode_task_queue.dart';

void main() {
  group('TranscodeTaskQueue', () {
    test('parses progress and marks successful jobs complete', () async {
      final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
      try {
        final inputPath = p.join(dir.path, 'source.flac');
        await File(inputPath).writeAsString('input');
        final outputPath = p.join(dir.path, 'source.mp3');
        final updates = <({TranscodeItemStatus status, double? progress})>[];

        final queue = TranscodeTaskQueue(
          ffmpegExecutablePath: 'ffmpeg',
          probeService: ProbeService(
            ffprobeExecutablePath: 'ffprobe',
            runner: (executable, arguments) async {
              expect(arguments.last, outputPath);
              return _probeJson(
                codecName: 'mp3',
                sampleRate: 44100,
                bitRate: 320000,
                durationSeconds: 10,
              );
            },
          ),
          commandBuilder: const TranscodeCommandBuilder(),
          processStarter: (executable, arguments) async {
            await File(arguments.last).writeAsString('output');
            return _FakeProcessHandle(
              stderr: Stream<List<int>>.fromIterable([
                utf8.encode('time=00:00:05.00 bitrate=320.0kbits/s\n'),
              ]),
              exitCode: 0,
            );
          },
        );

        final item = TranscodeItem(
          inputPath: inputPath,
          probeInfo: _inputProbe(
            path: inputPath,
            kind: AudioEncodingKind.flac,
            sampleRate: 96000,
            bitDepth: 24,
            durationSeconds: 10,
          ),
          decision: const TranscodeDecision(
            shouldTranscode: true,
            outputFormat: TranscodeOutputFormat.mp3,
            targetSampleRate: 44100,
            targetBitDepth: null,
            targetBitRateKbps: 320,
            requiresFormatChange: true,
            requiresSampleRateChange: true,
            requiresBitDepthChange: false,
          ),
          status: TranscodeItemStatus.ready,
        );

        final results = await queue.run(
          items: [item],
          request: _request(outputFormat: TranscodeOutputFormat.mp3),
          onItemUpdated: (updatedItem) {
            updates.add((
              status: updatedItem.status,
              progress: updatedItem.progress,
            ));
          },
        );

        expect(results, hasLength(1));
        expect(results.single.isSuccess, isTrue);
        expect(item.status, TranscodeItemStatus.success);
        expect(item.actualOutputPath, outputPath);
        expect(
          updates.any(
            (snapshot) =>
                snapshot.status == TranscodeItemStatus.running &&
                snapshot.progress != null &&
                snapshot.progress! > 0 &&
                snapshot.progress! < 1,
          ),
          isTrue,
        );
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test(
      'accepts minor MP3 bitrate variance during output validation',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');
          final outputPath = p.join(dir.path, 'source.mp3');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async {
                expect(arguments.last, outputPath);
                return _probeJson(
                  codecName: 'mp3',
                  sampleRate: 44100,
                  bitRate: 319000,
                  durationSeconds: 10,
                );
              },
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              await File(arguments.last).writeAsString('output');
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  utf8.encode('time=00:00:09.00 bitrate=319.0kbits/s\n'),
                ]),
                exitCode: 0,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.mp3),
            onItemUpdated: (_) {},
          );

          expect(results.single.isSuccess, isTrue);
          expect(item.status, TranscodeItemStatus.success);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'falls back to indeterminate item progress when duration is unknown',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');
          final outputPath = p.join(dir.path, 'source.mp3');
          final runningProgress = <double?>[];

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async {
                return _probeJson(
                  codecName: 'mp3',
                  sampleRate: 44100,
                  bitRate: 320000,
                  durationSeconds: 10,
                );
              },
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              await File(arguments.last).writeAsString('output');
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  utf8.encode('time=00:00:05.00 bitrate=320.0kbits/s\n'),
                ]),
                exitCode: 0,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: null,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.ready,
          );

          await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.mp3),
            onItemUpdated: (updatedItem) {
              if (updatedItem.status == TranscodeItemStatus.running) {
                runningProgress.add(updatedItem.progress);
              }
            },
          );

          expect(item.status, TranscodeItemStatus.success);
          expect(item.actualOutputPath, outputPath);
          expect(runningProgress, contains(isNull));
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'replaces original file with new extension and removes old source',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.wav');
          final finalOutputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async {
                expect(
                  arguments.last,
                  contains(AppConstants.replaceTempFileMarker),
                );
                return _probeJson(
                  codecName: 'flac',
                  sampleRate: 44100,
                  bitDepth: 16,
                  durationSeconds: 10,
                );
              },
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              await File(arguments.last).writeAsString('output');
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  utf8.encode('time=00:00:09.00 bitrate=1000.0kbits/s\n'),
                ]),
                exitCode: 0,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.wav,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.flac,
              targetSampleRate: 44100,
              targetBitDepth: 16,
              targetBitRateKbps: null,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: true,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(
              outputFormat: TranscodeOutputFormat.flac,
              outputMode: TranscodeOutputMode.replaceOriginal,
            ),
            onItemUpdated: (_) {},
          );

          expect(results.single.isSuccess, isTrue);
          expect(item.actualOutputPath, finalOutputPath);
          expect(await File(finalOutputPath).exists(), isTrue);
          expect(await File(inputPath).exists(), isFalse);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'cleans up failed output when validation does not match target',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          final outputPath = p.join(dir.path, 'source.wav');
          await File(inputPath).writeAsString('input');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async {
                expect(arguments.last, outputPath);
                return _probeJson(
                  codecName: 'pcm_s24le',
                  sampleRate: 48000,
                  bitDepth: 24,
                  durationSeconds: 10,
                );
              },
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              await File(arguments.last).writeAsString('bad-output');
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  utf8.encode('time=00:00:09.00 bitrate=2304.0kbits/s\n'),
                ]),
                exitCode: 0,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.wav,
              targetSampleRate: 44100,
              targetBitDepth: 16,
              targetBitRateKbps: null,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: true,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.wav),
            onItemUpdated: (_) {},
          );

          expect(results.single.isSuccess, isFalse);
          expect(item.status, TranscodeItemStatus.error);
          expect(await File(outputPath).exists(), isFalse);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'does not fail when output bit depth is unknown but target is set',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async {
                return '''
{
  "streams": [
    {
      "codec_type": "audio",
      "codec_name": "flac",
      "sample_rate": "44100",
      "sample_fmt": "s32"
    }
  ],
  "format": {
    "duration": "10.0"
  }
}
''';
              },
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              await File(arguments.last).writeAsString('output');
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  utf8.encode('time=00:00:09.00 bitrate=1000.0kbits/s\n'),
                ]),
                exitCode: 0,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.flac,
              targetSampleRate: 44100,
              targetBitDepth: 24,
              targetBitRateKbps: null,
              requiresFormatChange: false,
              requiresSampleRateChange: true,
              requiresBitDepthChange: true,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.flac),
            onItemUpdated: (_) {},
          );

          expect(results.single.isSuccess, isTrue);
          expect(item.status, TranscodeItemStatus.success);
          expect(item.actualOutputPath, isNotNull);
          expect(await File(item.actualOutputPath!).exists(), isTrue);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'handles process startup failures as item errors without throwing',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async => _probeJson(
                codecName: 'mp3',
                sampleRate: 44100,
                bitRate: 320000,
                durationSeconds: 10,
              ),
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) {
              throw ProcessException(
                executable,
                arguments,
                'mock startup failure',
                575,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.mp3),
            onItemUpdated: (_) {},
          );

          expect(results, hasLength(1));
          expect(results.single.isSuccess, isFalse);
          expect(item.status, TranscodeItemStatus.error);
          expect(item.message, contains('mock startup failure'));
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'tolerates malformed stderr bytes and reports ffmpeg error message',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputPath = p.join(dir.path, 'source.flac');
          await File(inputPath).writeAsString('input');

          final queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async => _probeJson(
                codecName: 'mp3',
                sampleRate: 44100,
                bitRate: 320000,
                durationSeconds: 10,
              ),
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              return _FakeProcessHandle(
                stderr: Stream<List<int>>.fromIterable([
                  <int>[0x80, 0x80, 0x0A],
                  utf8.encode('Error opening output file\n'),
                ]),
                exitCode: 1,
              );
            },
          );

          final item = TranscodeItem(
            inputPath: inputPath,
            probeInfo: _inputProbe(
              path: inputPath,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.ready,
          );

          final results = await queue.run(
            items: [item],
            request: _request(outputFormat: TranscodeOutputFormat.mp3),
            onItemUpdated: (_) {},
          );

          expect(results, hasLength(1));
          expect(results.single.isSuccess, isFalse);
          expect(item.status, TranscodeItemStatus.error);
          expect(item.message, contains('Error opening output file'));
          expect(item.message, isNot(contains('FormatException')));
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );

    test(
      'resets all runnable error items to queued before starting workers and restores unstarted queued items on cancel',
      () async {
        final dir = await Directory.systemTemp.createTemp('BRAGIMINT_queue_');
        try {
          final inputA = p.join(dir.path, 'a.flac');
          final inputB = p.join(dir.path, 'b.flac');
          await File(inputA).writeAsString('a');
          await File(inputB).writeAsString('b');

          final startedFirst = Completer<void>();
          final firstExit = Completer<int>();
          late TranscodeTaskQueue queue;

          final itemA = TranscodeItem(
            inputPath: inputA,
            probeInfo: _inputProbe(
              path: inputA,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.error,
            message: 'previous error A',
          );
          final itemB = TranscodeItem(
            inputPath: inputB,
            probeInfo: _inputProbe(
              path: inputB,
              kind: AudioEncodingKind.flac,
              sampleRate: 96000,
              bitDepth: 24,
              durationSeconds: 10,
            ),
            decision: const TranscodeDecision(
              shouldTranscode: true,
              outputFormat: TranscodeOutputFormat.mp3,
              targetSampleRate: 44100,
              targetBitDepth: null,
              targetBitRateKbps: 320,
              requiresFormatChange: true,
              requiresSampleRateChange: true,
              requiresBitDepthChange: false,
            ),
            status: TranscodeItemStatus.error,
            message: 'previous error B',
          );

          TranscodeItemStatus? itemBStatusWhenAStarted;
          double? itemBProgressWhenAStarted;
          String? itemBMessageWhenAStarted;

          queue = TranscodeTaskQueue(
            ffmpegExecutablePath: 'ffmpeg',
            probeService: ProbeService(
              ffprobeExecutablePath: 'ffprobe',
              runner: (executable, arguments) async => _probeJson(
                codecName: 'mp3',
                sampleRate: 44100,
                bitRate: 320000,
                durationSeconds: 10,
              ),
            ),
            commandBuilder: const TranscodeCommandBuilder(),
            processStarter: (executable, arguments) async {
              itemBStatusWhenAStarted = itemB.status;
              itemBProgressWhenAStarted = itemB.progress;
              itemBMessageWhenAStarted = itemB.message;
              if (!startedFirst.isCompleted) {
                startedFirst.complete();
              }
              return _FakeProcessHandle(
                stderr: const Stream<List<int>>.empty(),
                exitCodeFuture: firstExit.future,
                onKill: () {
                  if (!firstExit.isCompleted) {
                    firstExit.complete(-1);
                  }
                },
              );
            },
          );

          final runFuture = queue.run(
            items: [itemA, itemB],
            request: const TranscodeRequest(
              outputFormat: TranscodeOutputFormat.mp3,
              losslessPreset: TranscodeLosslessPreset.cd16,
              mp3BitRateKbps: 320,
              allowFormatOnlyConversion: false,
              enableDither: false,
              outputMode: TranscodeOutputMode.keepOriginal,
              outputDirectory: null,
              concurrency: 1,
            ),
            onItemUpdated: (_) {},
          );

          await startedFirst.future;
          // While itemA is running, previously errored itemB must already be
          // queued at progress 0.0 so aggregate progress is not inflated.
          expect(itemBStatusWhenAStarted, TranscodeItemStatus.queued);
          expect(itemBProgressWhenAStarted, 0.0);
          expect(itemBMessageWhenAStarted, isNull);

          queue.cancel();
          final results = await runFuture;

          expect(results, isEmpty);
          expect(itemA.status, TranscodeItemStatus.ready);
          expect(itemA.progress, isNull);
          expect(itemB.status, TranscodeItemStatus.ready);
          expect(itemB.progress, isNull);
          expect(itemB.canRun, isTrue);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );
  });
}

class _FakeProcessHandle implements TranscodeProcessHandle {
  final Stream<List<int>> _stdout;
  final Stream<List<int>> _stderr;
  final Future<int> _exitCode;
  final void Function()? _onKill;
  bool killed = false;

  _FakeProcessHandle({
    Stream<List<int>>? stdout,
    required Stream<List<int>> stderr,
    int? exitCode,
    Future<int>? exitCodeFuture,
    void Function()? onKill,
  }) : _stdout = stdout ?? Stream<List<int>>.empty(),
       _stderr = stderr,
       _exitCode = exitCodeFuture ?? Future<int>.value(exitCode ?? 0),
       _onKill = onKill;

  @override
  Stream<List<int>> get stdout => _stdout;

  @override
  Stream<List<int>> get stderr => _stderr;

  @override
  Future<int> get exitCode => _exitCode;

  @override
  bool kill() {
    killed = true;
    _onKill?.call();
    return true;
  }
}

AudioProbeInfo _inputProbe({
  required String path,
  required AudioEncodingKind kind,
  required int sampleRate,
  required int? bitDepth,
  required double? durationSeconds,
}) {
  return AudioProbeInfo(
    path: path,
    extension: p.extension(path).replaceFirst('.', ''),
    codecName: switch (kind) {
      AudioEncodingKind.flac => 'flac',
      AudioEncodingKind.wav => 'pcm_s16le',
      AudioEncodingKind.alac => 'alac',
      AudioEncodingKind.mp3 => 'mp3',
      AudioEncodingKind.aac => 'aac',
      AudioEncodingKind.ogg => 'vorbis',
      AudioEncodingKind.opus => 'opus',
      AudioEncodingKind.wma => 'wmav2',
      AudioEncodingKind.unknown => 'unknown',
    },
    kind: kind,
    sampleRate: sampleRate,
    bitDepth: bitDepth,
    durationSeconds: durationSeconds,
  );
}

TranscodeRequest _request({
  required TranscodeOutputFormat outputFormat,
  TranscodeOutputMode outputMode = TranscodeOutputMode.keepOriginal,
}) {
  return TranscodeRequest(
    outputFormat: outputFormat,
    losslessPreset: TranscodeLosslessPreset.cd16,
    mp3BitRateKbps: 320,
    allowFormatOnlyConversion: false,
    enableDither: false,
    outputMode: outputMode,
    outputDirectory: null,
    concurrency: AppConstants.transcodeConcurrencyMax + 2,
  );
}

String _probeJson({
  required String codecName,
  required int sampleRate,
  int? bitDepth,
  int? bitRate,
  required double durationSeconds,
}) {
  final stream = <String, dynamic>{
    'codec_type': 'audio',
    'codec_name': codecName,
    'sample_rate': '$sampleRate',
    'sample_fmt': codecName == 'mp3' ? 'fltp' : 's16',
    'duration': '$durationSeconds',
    if (bitDepth != null) 'bits_per_raw_sample': '$bitDepth',
    if (bitRate != null) 'bit_rate': '$bitRate',
  };
  return jsonEncode({
    'streams': [stream],
    'format': {
      'duration': '$durationSeconds',
      if (bitRate != null) 'bit_rate': '$bitRate',
    },
  });
}
