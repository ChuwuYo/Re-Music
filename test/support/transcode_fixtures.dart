import 'package:bragimint/constants.dart';
import 'package:bragimint/models/audio_probe_info.dart';
import 'package:bragimint/models/transcode_request.dart';
import 'package:path/path.dart' as p;

String _extensionForAudioKind(AudioEncodingKind kind) => switch (kind) {
  AudioEncodingKind.flac => 'flac',
  AudioEncodingKind.wav => 'wav',
  AudioEncodingKind.alac => 'm4a',
  AudioEncodingKind.mp3 => 'mp3',
  AudioEncodingKind.aac => 'aac',
  AudioEncodingKind.ogg => 'ogg',
  AudioEncodingKind.opus => 'opus',
  AudioEncodingKind.wma => 'wma',
  AudioEncodingKind.unknown => 'bin',
};

String _codecForAudioKind(AudioEncodingKind kind) => switch (kind) {
  AudioEncodingKind.flac => 'flac',
  AudioEncodingKind.wav => 'pcm_s16le',
  AudioEncodingKind.alac => 'alac',
  AudioEncodingKind.mp3 => 'mp3',
  AudioEncodingKind.aac => 'aac',
  AudioEncodingKind.ogg => 'vorbis',
  AudioEncodingKind.opus => 'opus',
  AudioEncodingKind.wma => 'wmav2',
  AudioEncodingKind.unknown => 'unknown',
};

AudioProbeInfo makeAudioProbeInfo({
  String? path,
  required AudioEncodingKind kind,
  int? sampleRate = 96000,
  int? bitDepth = 24,
  int? bitRate,
  double? durationSeconds = 60,
}) {
  final resolvedPath = path ?? 'E:/music/input.${_extensionForAudioKind(kind)}';
  final ext = p.extension(resolvedPath).replaceFirst('.', '');
  return AudioProbeInfo(
    path: resolvedPath,
    extension: ext.isEmpty ? _extensionForAudioKind(kind) : ext,
    codecName: _codecForAudioKind(kind),
    kind: kind,
    sampleRate: sampleRate,
    bitDepth: bitDepth,
    bitRate: bitRate,
    durationSeconds: durationSeconds,
  );
}

TranscodeRequest makeTranscodeRequest({
  required TranscodeOutputFormat outputFormat,
  TranscodeLosslessPreset losslessPreset = TranscodeLosslessPreset.cd16,
  int mp3BitRateKbps = 320,
  bool allowFormatOnlyConversion = false,
  bool enableDither = false,
  TranscodeOutputMode outputMode = TranscodeOutputMode.keepOriginal,
  String? outputDirectory,
  int concurrency = 2,
}) {
  return TranscodeRequest(
    outputFormat: outputFormat,
    losslessPreset: losslessPreset,
    mp3BitRateKbps: mp3BitRateKbps,
    allowFormatOnlyConversion: allowFormatOnlyConversion,
    enableDither: enableDither,
    outputMode: outputMode,
    outputDirectory: outputDirectory,
    concurrency: concurrency,
  );
}
