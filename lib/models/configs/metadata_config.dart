import 'package:flutter/foundation.dart';

import '../../constants.dart';

/// Metadata and cover-art preferences view of [AppConfigs].
class MetadataConfig {
  const MetadataConfig({
    this.coverCompressionQuality = AppConstants.defaultCoverCompressionQuality,
    this.coverCompressionMaxDimension =
        AppConstants.defaultCoverCompressionMaxDimension,
    this.coverSidecarNaming = AppConstants.defaultCoverSidecarNaming,
    this.coverSaveTarget = AppConstants.defaultCoverSaveTarget,
    this.metadataEnabledSources = AppConstants.defaultMetadataEnabledSources,
  });

  final int coverCompressionQuality;
  final int coverCompressionMaxDimension;
  final CoverSidecarNaming coverSidecarNaming;
  final CoverSaveTarget coverSaveTarget;
  final List<MetadataSourceId> metadataEnabledSources;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MetadataConfig &&
          other.coverCompressionQuality == coverCompressionQuality &&
          other.coverCompressionMaxDimension == coverCompressionMaxDimension &&
          other.coverSidecarNaming == coverSidecarNaming &&
          other.coverSaveTarget == coverSaveTarget &&
          listEquals(other.metadataEnabledSources, metadataEnabledSources);

  @override
  int get hashCode => Object.hash(
    coverCompressionQuality,
    coverCompressionMaxDimension,
    coverSidecarNaming,
    coverSaveTarget,
    Object.hashAll(metadataEnabledSources),
  );
}
