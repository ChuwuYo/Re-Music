import 'package:flutter/foundation.dart';

import '../constants.dart';

/// Shared preferences synced across Home, Transcode, and Lyrics workbenches.
class SharedWorkspacePreferences {
  FileAddMode singleFileAddMode = AppConstants.defaultSingleFileAddMode;
  FileAddMode directoryAddMode = AppConstants.defaultDirectoryAddMode;
  List<String> _artistSplitDelimiters = List<String>.from(
    AppConstants.defaultArtistSplitDelimiters,
  );

  List<String> get artistSplitDelimiters =>
      List<String>.unmodifiable(_artistSplitDelimiters);

  /// Updates the delimiter list if sanitized content differs.
  ///
  /// Returns an unmodifiable snapshot when changed, or `null` otherwise.
  List<String>? updateArtistSplitDelimiters(Iterable<String> delimiters) {
    final sanitized = AppConstants.sanitizeArtistSplitDelimiters(delimiters);
    if (listEquals(_artistSplitDelimiters, sanitized)) return null;
    _artistSplitDelimiters = sanitized;
    return List<String>.unmodifiable(_artistSplitDelimiters);
  }
}
