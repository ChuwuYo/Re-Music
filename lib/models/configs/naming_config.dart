import 'package:flutter/foundation.dart';

import '../../constants.dart';

/// Batch rename and file-list preferences view of [AppConfigs].
class NamingConfig {
  const NamingConfig({
    this.sortCriteria = AppConstants.defaultSortCriteria,
    this.sortAscending = AppConstants.defaultSortAscending,
    this.pattern = AppConstants.defaultNamingPattern,
    this.filter = AppConstants.defaultFileFilter,
    this.allowedArtistSeparators = AppConstants.defaultAllowedArtistSeparators,
    this.artistSeparator = AppConstants.defaultArtistSeparator,
    this.artistSplitDelimiters = AppConstants.defaultArtistSplitDelimiters,
    this.maxArtistsInFileName = AppConstants.defaultMaxArtistsInFileName,
    this.artistOverflowSuffix = AppConstants.defaultArtistOverflowSuffix,
  });

  final String sortCriteria;
  final bool sortAscending;
  final String pattern;
  final FileFilter filter;
  final List<String> allowedArtistSeparators;
  final String artistSeparator;
  final List<String> artistSplitDelimiters;
  final int maxArtistsInFileName;
  final String artistOverflowSuffix;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NamingConfig &&
          other.sortCriteria == sortCriteria &&
          other.sortAscending == sortAscending &&
          other.pattern == pattern &&
          other.filter == filter &&
          listEquals(other.allowedArtistSeparators, allowedArtistSeparators) &&
          other.artistSeparator == artistSeparator &&
          listEquals(other.artistSplitDelimiters, artistSplitDelimiters) &&
          other.maxArtistsInFileName == maxArtistsInFileName &&
          other.artistOverflowSuffix == artistOverflowSuffix;

  @override
  int get hashCode => Object.hash(
    sortCriteria,
    sortAscending,
    pattern,
    filter,
    Object.hashAll(allowedArtistSeparators),
    artistSeparator,
    Object.hashAll(artistSplitDelimiters),
    maxArtistsInFileName,
    artistOverflowSuffix,
  );
}
