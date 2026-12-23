import '../../constants.dart';

/// Transcoding workbench preferences view of [AppConfigs].
class TranscodeConfig {
  const TranscodeConfig({
    this.outputFormat = AppConstants.defaultTranscodeOutputFormat,
    this.losslessPreset = AppConstants.defaultTranscodeLosslessPreset,
    this.mp3BitRateKbps = AppConstants.defaultTranscodeMp3BitRateKbps,
    this.allowFormatOnlyConversion =
        AppConstants.defaultAllowFormatOnlyConversion,
    this.enableDither = AppConstants.defaultEnableTranscodeDither,
    this.outputMode = AppConstants.defaultTranscodeOutputMode,
    this.outputDirectory,
    this.ffmpegPath,
    this.ffprobePath,
    this.concurrency = AppConstants.defaultTranscodeConcurrency,
    this.sortCriteria = AppConstants.defaultTranscodeSortCriteria,
    this.sortAscending = AppConstants.defaultSortAscending,
    this.filter = AppConstants.defaultTranscodeItemFilter,
  });

  final TranscodeOutputFormat outputFormat;
  final TranscodeLosslessPreset losslessPreset;
  final int mp3BitRateKbps;
  final bool allowFormatOnlyConversion;
  final bool enableDither;
  final TranscodeOutputMode outputMode;
  final String? outputDirectory;
  final String? ffmpegPath;
  final String? ffprobePath;
  final int concurrency;
  final String sortCriteria;
  final bool sortAscending;
  final TranscodeItemFilter filter;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TranscodeConfig &&
          other.outputFormat == outputFormat &&
          other.losslessPreset == losslessPreset &&
          other.mp3BitRateKbps == mp3BitRateKbps &&
          other.allowFormatOnlyConversion == allowFormatOnlyConversion &&
          other.enableDither == enableDither &&
          other.outputMode == outputMode &&
          other.outputDirectory == outputDirectory &&
          other.ffmpegPath == ffmpegPath &&
          other.ffprobePath == ffprobePath &&
          other.concurrency == concurrency &&
          other.sortCriteria == sortCriteria &&
          other.sortAscending == sortAscending &&
          other.filter == filter;

  @override
  int get hashCode => Object.hash(
    outputFormat,
    losslessPreset,
    mp3BitRateKbps,
    allowFormatOnlyConversion,
    enableDither,
    outputMode,
    outputDirectory,
    ffmpegPath,
    ffprobePath,
    concurrency,
    sortCriteria,
    sortAscending,
    filter,
  );
}
