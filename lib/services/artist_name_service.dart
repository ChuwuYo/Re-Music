import 'package:flutter/foundation.dart';

import '../constants.dart';

class ArtistNameService {
  ArtistNameService._();

  static final RegExp _asciiAlnum = RegExp(r'[A-Za-z0-9]');
  static final RegExp _structuralSplitPattern = RegExp(r'(?:\u0000+|\r?\n+)');

  static List<String>? _cachedDelimiters;
  static RegExp? _cachedSplitPattern;

  static RegExp buildSplitPattern(Iterable<String> delimiters) {
    final sanitized = AppConstants.sanitizeArtistSplitDelimiters(delimiters);
    if (_cachedDelimiters != null &&
        _cachedSplitPattern != null &&
        listEquals(_cachedDelimiters, sanitized)) {
      return _cachedSplitPattern!;
    }

    final RegExp pattern;
    if (sanitized.isEmpty) {
      pattern = _structuralSplitPattern;
    } else {
      final sorted = List<String>.from(sanitized)
        ..sort((a, b) => b.length.compareTo(a.length));
      final parts = <String>[r'\u0000+', r'\r?\n+'];
      for (final delimiter in sorted) {
        final escaped = RegExp.escape(delimiter);
        // If user explicitly included leading/trailing whitespace (e.g. ' x '),
        // match it verbatim so it won't split inside words like 'Alex'.
        if (delimiter != delimiter.trim()) {
          parts.add(escaped);
        } else {
          final needsLeadingGuard = _asciiAlnum.hasMatch(delimiter[0]);
          final needsTrailingGuard = _asciiAlnum.hasMatch(
            delimiter[delimiter.length - 1],
          );
          parts.add(
            r'\s*' +
                (needsLeadingGuard ? r'(?<![A-Za-z0-9])' : '') +
                escaped +
                (needsTrailingGuard ? r'(?![A-Za-z0-9])' : '') +
                r'\s*',
          );
        }
      }
      pattern = RegExp(parts.join('|'), caseSensitive: false);
    }

    _cachedDelimiters = sanitized;
    _cachedSplitPattern = pattern;
    return pattern;
  }

  static List<String> splitArtists(
    String? rawValue, {
    Iterable<String> delimiters = AppConstants.defaultArtistSplitDelimiters,
  }) {
    if (rawValue == null) return const [];

    final normalized = rawValue
        .replaceAll(AppConstants.zeroWidthChars, '')
        .trim();
    if (normalized.isEmpty) return const [];

    final parts = normalized
        .split(buildSplitPattern(delimiters))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();

    if (parts.isEmpty) return const [];

    final unique = <String>[];
    for (final value in parts) {
      if (!unique.contains(value)) {
        unique.add(value);
      }
    }
    return unique;
  }

  static List<String> splitArtistValues(
    Iterable<String?> rawValues, {
    Iterable<String> delimiters = AppConstants.defaultArtistSplitDelimiters,
  }) {
    final unique = <String>[];
    for (final rawValue in rawValues) {
      for (final artist in splitArtists(rawValue, delimiters: delimiters)) {
        if (!unique.contains(artist)) {
          unique.add(artist);
        }
      }
    }
    return unique;
  }

  static List<String> mergeArtistSources({
    Iterable<String?> rawValues = const [],
    Iterable<Iterable<String>> collections = const [],
    Iterable<String> delimiters = AppConstants.defaultArtistSplitDelimiters,
  }) {
    final merged = <String>[];

    void addValues(Iterable<String> values) {
      for (final value in values) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || merged.contains(trimmed)) continue;
        merged.add(trimmed);
      }
    }

    for (final value in rawValues) {
      addValues(splitArtists(value, delimiters: delimiters));
    }
    for (final values in collections) {
      addValues(values);
    }

    return merged;
  }

  static Map<String, List<String>> buildArtistMap({
    Iterable<String> rawTrackArtists = const [],
    Iterable<String> rawAlbumArtists = const [],
    Iterable<Iterable<String>> trackCollections = const [],
    Iterable<Iterable<String>> albumCollections = const [],
  }) => {
    AppConstants.tagArtistTrackKey: mergeArtistSources(
      rawValues: rawTrackArtists,
      collections: trackCollections,
      delimiters: const [],
    ),
    AppConstants.tagArtistAlbumKey: mergeArtistSources(
      rawValues: rawAlbumArtists,
      collections: albumCollections,
      delimiters: const [],
    ),
  };

  static String joinArtists(
    Iterable<String> artists, {
    String separator = AppConstants.internalArtistDisplaySeparator,
    String fallback = '',
  }) {
    final safeSeparator =
        separator == AppConstants.internalArtistDisplaySeparator
        ? AppConstants.internalArtistDisplaySeparator
        : AppConstants.isValidArtistSeparator(separator)
        ? separator
        : AppConstants.defaultArtistSeparator;
    // Deduplicate without re-splitting — callers are responsible for splitting.
    final unique = _deduplicateArtists(artists);
    if (unique.isEmpty) return fallback;
    return unique.join(safeSeparator);
  }

  static String formatArtistsForFileName(
    Iterable<String> artists, {
    String separator = AppConstants.defaultArtistSeparator,
    String fallback = '',
    int maxArtists = AppConstants.defaultMaxArtistsInFileName,
    String overflowSuffix = AppConstants.defaultArtistOverflowSuffix,
  }) {
    final safeSeparator = AppConstants.isValidArtistSeparator(separator)
        ? separator
        : AppConstants.defaultArtistSeparator;
    final safeMaxArtists = AppConstants.isValidMaxArtistsInFileName(maxArtists)
        ? maxArtists
        : AppConstants.defaultMaxArtistsInFileName;
    final safeOverflowSuffix =
        AppConstants.isValidArtistOverflowSuffix(overflowSuffix)
        ? overflowSuffix
        : AppConstants.defaultArtistOverflowSuffix;

    final unique = _deduplicateArtists(artists);
    if (unique.isEmpty) return fallback;

    if (safeMaxArtists > 0 && unique.length > safeMaxArtists) {
      final joined = unique.take(safeMaxArtists).join(safeSeparator);
      if (safeOverflowSuffix.isEmpty) return joined;
      if (safeOverflowSuffix == 'et al.') return '$joined $safeOverflowSuffix';
      return '$joined$safeOverflowSuffix';
    }
    return unique.join(safeSeparator);
  }

  static List<String> _deduplicateArtists(Iterable<String> artists) {
    final unique = <String>[];
    for (final value in artists) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty && !unique.contains(trimmed)) {
        unique.add(trimmed);
      }
    }
    return unique;
  }
}
