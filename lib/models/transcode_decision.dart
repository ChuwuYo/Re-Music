import '../constants.dart';

class TranscodeDecision {
  final bool shouldTranscode;
  final String? skipReasonKey;
  final TranscodeOutputFormat outputFormat;
  final int? targetSampleRate;
  final int? targetBitDepth;
  final int? targetBitRateKbps;
  final bool requiresFormatChange;
  final bool requiresSampleRateChange;
  final bool requiresBitDepthChange;

  const TranscodeDecision({
    required this.shouldTranscode,
    required this.outputFormat,
    required this.targetSampleRate,
    required this.targetBitDepth,
    required this.targetBitRateKbps,
    required this.requiresFormatChange,
    required this.requiresSampleRateChange,
    required this.requiresBitDepthChange,
    this.skipReasonKey,
  });

  String get targetSummary {
    final parts = <String>[
      _formatLabel(outputFormat),
      if (targetSampleRate != null) formatSampleRate(targetSampleRate!),
      if (outputFormat == TranscodeOutputFormat.mp3 &&
          targetBitRateKbps != null)
        '${targetBitRateKbps!}k'
      else if (outputFormat != TranscodeOutputFormat.mp3 &&
          targetBitDepth != null)
        '${targetBitDepth!}bit',
    ];
    return parts.join(' / ');
  }

  String get conflictSuffix {
    final parts = outputFormat == TranscodeOutputFormat.mp3
        ? ['MP3', if (targetBitRateKbps != null) '${targetBitRateKbps!}k']
        : [
            _formatLabel(outputFormat),
            if (targetSampleRate != null) formatSampleRate(targetSampleRate!),
            if (targetBitDepth != null) '${targetBitDepth!}bit',
          ];
    return parts.join(' ');
  }

  static String _formatLabel(TranscodeOutputFormat format) => switch (format) {
    TranscodeOutputFormat.flac => 'FLAC',
    TranscodeOutputFormat.wav => 'WAV',
    TranscodeOutputFormat.alac => 'ALAC',
    TranscodeOutputFormat.mp3 => 'MP3',
  };

  static String formatSampleRate(int sampleRate) => sampleRate % 1000 == 0
      ? '${sampleRate ~/ 1000}kHz'
      : '${(sampleRate / 1000).toStringAsFixed(1)}kHz';
}
