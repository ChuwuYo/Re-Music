import 'package:flutter/foundation.dart';

import '../../constants.dart';

/// Lyrics workbench preferences view of [AppConfigs].
class LyricsConfig {
  const LyricsConfig({
    this.saveTarget = AppConstants.defaultLyricSaveTarget,
    this.sidecarDirectory,
    this.outputFormat = AppConstants.defaultLyricOutputFormat,
    this.translationLayout = AppConstants.defaultLyricTranslationLayout,
    this.trackOrder = AppConstants.defaultLyricTrackOrder,
    this.conflictPolicy = AppConstants.defaultLyricConflictPolicy,
    this.includeMetadataHeaders =
        AppConstants.defaultLyricIncludeMetadataHeaders,
    this.skipInstrumental = AppConstants.defaultLyricSkipInstrumental,
    this.enabledSources = AppConstants.defaultLyricSourceOrder,
    this.filter = AppConstants.defaultLyricItemFilter,
    this.sortCriteria = AppConstants.defaultLyricSortCriteria,
    this.sortAscending = AppConstants.defaultSortAscending,
  });

  final LyricSaveTarget saveTarget;
  final String? sidecarDirectory;
  final LyricOutputFormat outputFormat;
  final LyricTranslationLayout translationLayout;
  final List<LyricTrackType> trackOrder;
  final LyricConflictPolicy conflictPolicy;
  final bool includeMetadataHeaders;
  final bool skipInstrumental;
  final List<LyricSourceId> enabledSources;
  final LyricItemFilter filter;
  final String sortCriteria;
  final bool sortAscending;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LyricsConfig &&
          other.saveTarget == saveTarget &&
          other.sidecarDirectory == sidecarDirectory &&
          other.outputFormat == outputFormat &&
          other.translationLayout == translationLayout &&
          listEquals(other.trackOrder, trackOrder) &&
          other.conflictPolicy == conflictPolicy &&
          other.includeMetadataHeaders == includeMetadataHeaders &&
          other.skipInstrumental == skipInstrumental &&
          listEquals(other.enabledSources, enabledSources) &&
          other.filter == filter &&
          other.sortCriteria == sortCriteria &&
          other.sortAscending == sortAscending;

  @override
  int get hashCode => Object.hash(
    saveTarget,
    sidecarDirectory,
    outputFormat,
    translationLayout,
    Object.hashAll(trackOrder),
    conflictPolicy,
    includeMetadataHeaders,
    skipInstrumental,
    Object.hashAll(enabledSources),
    filter,
    sortCriteria,
    sortAscending,
  );
}
