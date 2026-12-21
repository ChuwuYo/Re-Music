import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants.dart';

class AppConfigs {
  final String? locale;
  final ThemeMode themeMode;
  final int themeHue;
  final String? fontFamily;
  final String sortCriteria;
  final bool sortAscending;
  final String pattern;
  final FileFilter filter;
  final List<String> allowedArtistSeparators;
  final String artistSeparator;
  final List<String> artistSplitDelimiters;
  final int maxArtistsInFileName;
  final String artistOverflowSuffix;
  final int coverCompressionQuality;
  final int coverCompressionMaxDimension;
  final CoverSidecarNaming coverSidecarNaming;
  final CoverSaveTarget coverSaveTarget;
  final List<MetadataSourceId> metadataEnabledSources;
  final FileAddMode singleFileAddMode;
  final FileAddMode directoryAddMode;
  final bool sidebarExpanded;
  final TranscodeOutputFormat transcodeOutputFormat;
  final TranscodeLosslessPreset transcodeLosslessPreset;
  final int transcodeMp3BitRateKbps;
  final bool allowFormatOnlyConversion;
  final bool enableTranscodeDither;
  final TranscodeOutputMode transcodeOutputMode;
  final String? transcodeOutputDirectory;
  final String? ffmpegPath;
  final String? ffprobePath;
  final int transcodeConcurrency;
  final String transcodeSortCriteria;
  final bool transcodeSortAscending;
  final TranscodeItemFilter transcodeFilter;
  final LyricSaveTarget lyricSaveTarget;
  final String? lyricSidecarDirectory;
  final LyricOutputFormat lyricOutputFormat;
  final LyricTranslationLayout lyricTranslationLayout;
  final List<LyricTrackType> lyricTrackOrder;
  final LyricConflictPolicy lyricConflictPolicy;
  final bool lyricIncludeMetadataHeaders;
  final bool lyricSkipInstrumental;
  final List<LyricSourceId> lyricEnabledSources;
  final LyricItemFilter lyricFilter;
  final String lyricSortCriteria;
  final bool lyricSortAscending;

  const AppConfigs({
    required this.locale,
    required this.themeMode,
    required this.themeHue,
    this.fontFamily,
    required this.sortCriteria,
    required this.sortAscending,
    required this.pattern,
    required this.filter,
    required this.allowedArtistSeparators,
    required this.artistSeparator,
    required this.artistSplitDelimiters,
    required this.maxArtistsInFileName,
    required this.artistOverflowSuffix,
    this.coverCompressionQuality = AppConstants.defaultCoverCompressionQuality,
    this.coverCompressionMaxDimension =
        AppConstants.defaultCoverCompressionMaxDimension,
    this.coverSidecarNaming = AppConstants.defaultCoverSidecarNaming,
    this.coverSaveTarget = AppConstants.defaultCoverSaveTarget,
    this.metadataEnabledSources = AppConstants.defaultMetadataEnabledSources,
    required this.singleFileAddMode,
    required this.directoryAddMode,
    required this.sidebarExpanded,
    required this.transcodeOutputFormat,
    required this.transcodeLosslessPreset,
    required this.transcodeMp3BitRateKbps,
    required this.allowFormatOnlyConversion,
    required this.enableTranscodeDither,
    required this.transcodeOutputMode,
    required this.transcodeOutputDirectory,
    this.ffmpegPath,
    this.ffprobePath,
    required this.transcodeConcurrency,
    required this.transcodeSortCriteria,
    required this.transcodeSortAscending,
    required this.transcodeFilter,
    this.lyricSaveTarget = AppConstants.defaultLyricSaveTarget,
    this.lyricSidecarDirectory,
    this.lyricOutputFormat = AppConstants.defaultLyricOutputFormat,
    this.lyricTranslationLayout = AppConstants.defaultLyricTranslationLayout,
    this.lyricTrackOrder = AppConstants.defaultLyricTrackOrder,
    this.lyricConflictPolicy = AppConstants.defaultLyricConflictPolicy,
    this.lyricIncludeMetadataHeaders =
        AppConstants.defaultLyricIncludeMetadataHeaders,
    this.lyricSkipInstrumental = AppConstants.defaultLyricSkipInstrumental,
    this.lyricEnabledSources = AppConstants.defaultLyricSourceOrder,
    this.lyricFilter = AppConstants.defaultLyricItemFilter,
    this.lyricSortCriteria = AppConstants.defaultLyricSortCriteria,
    this.lyricSortAscending = AppConstants.defaultSortAscending,
  });

  static AppConfigs defaults() {
    return const AppConfigs(
      locale: AppConstants.defaultLocale,
      themeMode: AppConstants.defaultThemeMode,
      themeHue: AppConstants.defaultThemeHue,
      fontFamily: null,
      sortCriteria: AppConstants.defaultSortCriteria,
      sortAscending: AppConstants.defaultSortAscending,
      pattern: AppConstants.defaultNamingPattern,
      filter: AppConstants.defaultFileFilter,
      allowedArtistSeparators: AppConstants.defaultAllowedArtistSeparators,
      artistSeparator: AppConstants.defaultArtistSeparator,
      artistSplitDelimiters: AppConstants.defaultArtistSplitDelimiters,
      maxArtistsInFileName: AppConstants.defaultMaxArtistsInFileName,
      artistOverflowSuffix: AppConstants.defaultArtistOverflowSuffix,
      coverCompressionQuality: AppConstants.defaultCoverCompressionQuality,
      coverCompressionMaxDimension:
          AppConstants.defaultCoverCompressionMaxDimension,
      coverSidecarNaming: AppConstants.defaultCoverSidecarNaming,
      coverSaveTarget: AppConstants.defaultCoverSaveTarget,
      metadataEnabledSources: AppConstants.defaultMetadataEnabledSources,
      singleFileAddMode: AppConstants.defaultSingleFileAddMode,
      directoryAddMode: AppConstants.defaultDirectoryAddMode,
      sidebarExpanded: AppConstants.defaultSidebarExpanded,
      transcodeOutputFormat: AppConstants.defaultTranscodeOutputFormat,
      transcodeLosslessPreset: AppConstants.defaultTranscodeLosslessPreset,
      transcodeMp3BitRateKbps: AppConstants.defaultTranscodeMp3BitRateKbps,
      allowFormatOnlyConversion: AppConstants.defaultAllowFormatOnlyConversion,
      enableTranscodeDither: AppConstants.defaultEnableTranscodeDither,
      transcodeOutputMode: AppConstants.defaultTranscodeOutputMode,
      transcodeOutputDirectory: null,
      ffmpegPath: null,
      ffprobePath: null,
      transcodeConcurrency: AppConstants.defaultTranscodeConcurrency,
      transcodeSortCriteria: AppConstants.defaultTranscodeSortCriteria,
      transcodeSortAscending: AppConstants.defaultSortAscending,
      transcodeFilter: AppConstants.defaultTranscodeItemFilter,
      lyricSaveTarget: AppConstants.defaultLyricSaveTarget,
      lyricSidecarDirectory: null,
      lyricOutputFormat: AppConstants.defaultLyricOutputFormat,
      lyricTranslationLayout: AppConstants.defaultLyricTranslationLayout,
      lyricTrackOrder: AppConstants.defaultLyricTrackOrder,
      lyricConflictPolicy: AppConstants.defaultLyricConflictPolicy,
      lyricIncludeMetadataHeaders:
          AppConstants.defaultLyricIncludeMetadataHeaders,
      lyricSkipInstrumental: AppConstants.defaultLyricSkipInstrumental,
      lyricEnabledSources: AppConstants.defaultLyricSourceOrder,
      lyricFilter: AppConstants.defaultLyricItemFilter,
      lyricSortCriteria: AppConstants.defaultLyricSortCriteria,
      lyricSortAscending: AppConstants.defaultSortAscending,
    );
  }

  static AppConfigs fromJson(Map<String, dynamic> json) {
    final locale = json['locale'];
    final themeModeRaw = json['themeMode'];
    final themeHueRaw = json['themeHue'];
    final seedColorRaw = json['seedColor'];
    final sortCriteriaRaw = json['sortCriteria'];
    final sortAscendingRaw = json['sortAscending'];
    final pattern = json['pattern'];
    final filterRaw = json['filter'];
    final allowedArtistSeparatorsRaw = json['allowedArtistSeparators'];
    final artistSeparatorRaw = json['artistSeparator'];
    final allowedArtistSeparators = _parseAllowedArtistSeparators(
      allowedArtistSeparatorsRaw,
      legacySeparator: artistSeparatorRaw,
    );
    final artistSplitDelimiters = _parseArtistSplitDelimiters(
      json['artistSplitDelimiters'],
    );
    final maxArtistsInFileName = _parseMaxArtistsInFileName(
      json['maxArtistsInFileName'],
    );
    final artistOverflowSuffix = _parseArtistOverflowSuffix(
      json['artistOverflowSuffix'],
    );
    final coverCompressionQuality = _parseCoverCompressionQuality(
      json['coverCompressionQuality'],
    );
    final coverCompressionMaxDimension = _parseCoverCompressionMaxDimension(
      json['coverCompressionMaxDimension'],
    );
    final coverSidecarNaming = _parseCoverSidecarNaming(
      json['coverSidecarNaming'],
    );
    final coverSaveTarget = _parseCoverSaveTarget(json['coverSaveTarget']);
    final singleFileAddModeRaw = json['singleFileAddMode'];
    final directoryAddModeRaw = json['directoryAddMode'];
    final sidebarExpandedRaw = json['sidebarExpanded'];
    final transcodeOutputFormatRaw = json['transcodeOutputFormat'];
    final transcodeLosslessPresetRaw = json['transcodeLosslessPreset'];
    final transcodeMp3BitRateKbpsRaw = json['transcodeMp3BitRateKbps'];
    final allowFormatOnlyConversionRaw = json['allowFormatOnlyConversion'];
    final enableTranscodeDitherRaw = json['enableTranscodeDither'];
    final transcodeOutputModeRaw = json['transcodeOutputMode'];
    final transcodeOutputDirectoryRaw = json['transcodeOutputDirectory'];
    final transcodeConcurrencyRaw = json['transcodeConcurrency'];
    final transcodeSortCriteriaRaw = json['transcodeSortCriteria'];
    final transcodeSortAscendingRaw = json['transcodeSortAscending'];
    final transcodeFilterRaw = json['transcodeFilter'];

    return AppConfigs(
      locale: locale is String && locale.isNotEmpty ? locale : null,
      themeMode: _parseThemeMode(themeModeRaw),
      themeHue: _parseThemeHue(themeHueRaw, legacySeedColor: seedColorRaw),
      fontFamily: _parseFontFamily(json['fontFamily']),
      sortCriteria: _parseSortCriteria(sortCriteriaRaw),
      sortAscending: sortAscendingRaw is bool
          ? sortAscendingRaw
          : AppConstants.defaultSortAscending,
      pattern: pattern is String && pattern.isNotEmpty
          ? pattern
          : AppConstants.defaultNamingPattern,
      filter: _parseFilter(filterRaw),
      allowedArtistSeparators: allowedArtistSeparators,
      artistSeparator: allowedArtistSeparators.first,
      artistSplitDelimiters: artistSplitDelimiters,
      maxArtistsInFileName: maxArtistsInFileName,
      artistOverflowSuffix: artistOverflowSuffix,
      coverCompressionQuality: coverCompressionQuality,
      coverCompressionMaxDimension: coverCompressionMaxDimension,
      coverSidecarNaming: coverSidecarNaming,
      coverSaveTarget: coverSaveTarget,
      metadataEnabledSources: _parseMetadataEnabledSources(
        json['metadataEnabledSources'],
      ),
      singleFileAddMode: _parseFileAddMode(
        singleFileAddModeRaw,
        AppConstants.defaultSingleFileAddMode,
      ),
      directoryAddMode: _parseFileAddMode(
        directoryAddModeRaw,
        AppConstants.defaultDirectoryAddMode,
      ),
      sidebarExpanded: sidebarExpandedRaw is bool
          ? sidebarExpandedRaw
          : AppConstants.defaultSidebarExpanded,
      transcodeOutputFormat: _parseTranscodeOutputFormat(
        transcodeOutputFormatRaw,
      ),
      transcodeLosslessPreset: _parseTranscodeLosslessPreset(
        transcodeLosslessPresetRaw,
      ),
      transcodeMp3BitRateKbps: _parseTranscodeMp3BitRateKbps(
        transcodeMp3BitRateKbpsRaw,
      ),
      allowFormatOnlyConversion: allowFormatOnlyConversionRaw is bool
          ? allowFormatOnlyConversionRaw
          : AppConstants.defaultAllowFormatOnlyConversion,
      enableTranscodeDither: enableTranscodeDitherRaw is bool
          ? enableTranscodeDitherRaw
          : AppConstants.defaultEnableTranscodeDither,
      transcodeOutputMode: _parseSafeTranscodeOutputMode(
        transcodeOutputModeRaw,
        transcodeOutputDirectoryRaw,
      ),
      transcodeOutputDirectory: _parseOptionalPath(transcodeOutputDirectoryRaw),
      ffmpegPath: _parseOptionalPath(json['ffmpegPath']),
      ffprobePath: _parseOptionalPath(json['ffprobePath']),
      transcodeConcurrency: _parseTranscodeConcurrency(transcodeConcurrencyRaw),
      transcodeSortCriteria: _parseTranscodeSortCriteria(
        transcodeSortCriteriaRaw,
      ),
      transcodeSortAscending: transcodeSortAscendingRaw is bool
          ? transcodeSortAscendingRaw
          : AppConstants.defaultSortAscending,
      transcodeFilter: _parseTranscodeFilter(transcodeFilterRaw),
      lyricSaveTarget: _parseLyricSaveTarget(json['lyricSaveTarget']),
      lyricSidecarDirectory: _parseOptionalPath(json['lyricSidecarDirectory']),
      lyricOutputFormat: _parseLyricOutputFormat(json['lyricOutputFormat']),
      lyricTranslationLayout: _parseLyricTranslationLayout(
        json['lyricTranslationLayout'],
      ),
      lyricTrackOrder: _parseLyricTrackOrder(json['lyricTrackOrder']),
      lyricConflictPolicy: _parseLyricConflictPolicy(
        json['lyricConflictPolicy'],
      ),
      lyricIncludeMetadataHeaders: json['lyricIncludeMetadataHeaders'] is bool
          ? json['lyricIncludeMetadataHeaders'] as bool
          : AppConstants.defaultLyricIncludeMetadataHeaders,
      lyricSkipInstrumental: json['lyricSkipInstrumental'] is bool
          ? json['lyricSkipInstrumental'] as bool
          : AppConstants.defaultLyricSkipInstrumental,
      lyricEnabledSources: _parseLyricEnabledSources(
        json['lyricEnabledSources'],
      ),
      lyricFilter: _parseLyricFilter(json['lyricFilter']),
      lyricSortCriteria: _parseLyricSortCriteria(json['lyricSortCriteria']),
      lyricSortAscending: json['lyricSortAscending'] is bool
          ? json['lyricSortAscending'] as bool
          : AppConstants.defaultSortAscending,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'locale': locale,
      'themeMode': themeMode.name,
      'themeHue': themeHue,
      'fontFamily': fontFamily,
      'sortCriteria': sortCriteria,
      'sortAscending': sortAscending,
      'pattern': pattern,
      'filter': filter.name,
      'allowedArtistSeparators': allowedArtistSeparators,
      'artistSeparator': artistSeparator,
      'artistSplitDelimiters': artistSplitDelimiters,
      'maxArtistsInFileName': maxArtistsInFileName,
      'artistOverflowSuffix': artistOverflowSuffix,
      'coverCompressionQuality': coverCompressionQuality,
      'coverCompressionMaxDimension': coverCompressionMaxDimension,
      'coverSidecarNaming': coverSidecarNaming.name,
      'coverSaveTarget': coverSaveTarget.name,
      'metadataEnabledSources': metadataEnabledSources
          .map((s) => s.name)
          .toList(),
      'singleFileAddMode': singleFileAddMode.name,
      'directoryAddMode': directoryAddMode.name,
      'sidebarExpanded': sidebarExpanded,
      'transcodeOutputFormat': transcodeOutputFormat.name,
      'transcodeLosslessPreset': transcodeLosslessPreset.name,
      'transcodeMp3BitRateKbps': transcodeMp3BitRateKbps,
      'allowFormatOnlyConversion': allowFormatOnlyConversion,
      'enableTranscodeDither': enableTranscodeDither,
      'transcodeOutputMode': transcodeOutputMode.name,
      'transcodeOutputDirectory': transcodeOutputDirectory,
      'ffmpegPath': ffmpegPath,
      'ffprobePath': ffprobePath,
      'transcodeConcurrency': transcodeConcurrency,
      'transcodeSortCriteria': transcodeSortCriteria,
      'transcodeSortAscending': transcodeSortAscending,
      'transcodeFilter': transcodeFilter.name,
      'lyricSaveTarget': lyricSaveTarget.name,
      'lyricSidecarDirectory': lyricSidecarDirectory,
      'lyricOutputFormat': lyricOutputFormat.name,
      'lyricTranslationLayout': lyricTranslationLayout.name,
      'lyricTrackOrder': lyricTrackOrder.map((t) => t.name).toList(),
      'lyricConflictPolicy': lyricConflictPolicy.name,
      'lyricIncludeMetadataHeaders': lyricIncludeMetadataHeaders,
      'lyricSkipInstrumental': lyricSkipInstrumental,
      'lyricEnabledSources': lyricEnabledSources.map((s) => s.name).toList(),
      'lyricFilter': lyricFilter.name,
      'lyricSortCriteria': lyricSortCriteria,
      'lyricSortAscending': lyricSortAscending,
    };
  }

  static ThemeMode _parseThemeMode(Object? raw) {
    if (raw is String) {
      switch (raw) {
        case 'dark':
          return ThemeMode.dark;
        case 'light':
          return ThemeMode.light;
      }
    }
    return AppConstants.defaultThemeMode;
  }

  static int _parseThemeHue(Object? raw, {Object? legacySeedColor}) {
    if (raw is int) {
      return _clampThemeHue(raw);
    }
    if (raw is num) {
      return _clampThemeHue(raw.round());
    }
    if (raw is String) {
      final parsed = int.tryParse(raw);
      if (parsed != null) {
        return _clampThemeHue(parsed);
      }
    }

    final legacyHue = _legacySeedColorToHue(legacySeedColor);
    if (legacyHue != null) {
      return legacyHue;
    }

    return AppConstants.defaultThemeHue;
  }

  /// 非空字符串视为自定义字体，否则回退到内置默认字体（null）。
  static String? _parseFontFamily(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty || trimmed == AppConstants.defaultFontFamily
        ? null
        : trimmed;
  }

  static int _clampThemeHue(int hue) {
    return hue.clamp(AppConstants.themeHueMin, AppConstants.themeHueMax);
  }

  static int? _legacySeedColorToHue(Object? raw) {
    if (raw is! String) return null;
    return switch (raw) {
      'teal' => 180,
      'blue' => 220,
      'indigo' => 255,
      'purple' => 285,
      'pink' => 330,
      'orange' => 35,
      'green' => 140,
      'red' => 0,
      _ => null,
    };
  }

  static FileFilter _parseFilter(Object? raw) {
    if (raw is String) {
      for (final v in FileFilter.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultFileFilter;
  }

  static String _parseSortCriteria(Object? raw) {
    if (raw is String) {
      switch (raw) {
        case 'name':
        case 'artist':
        case 'title':
        case 'size':
        case 'modified':
          return raw;
      }
    }
    return AppConstants.defaultSortCriteria;
  }

  static FileAddMode _parseFileAddMode(Object? raw, FileAddMode fallback) {
    if (raw is String) {
      for (final v in FileAddMode.values) {
        if (v.name == raw) return v;
      }
    }
    return fallback;
  }

  static List<String> _parseAllowedArtistSeparators(
    Object? raw, {
    Object? legacySeparator,
  }) {
    if (raw is List) {
      final parsed = raw.whereType<String>().toList();
      return AppConstants.sanitizeAllowedArtistSeparators(parsed);
    }
    if (legacySeparator is String &&
        AppConstants.isValidArtistSeparator(legacySeparator)) {
      return [legacySeparator];
    }
    return AppConstants.defaultAllowedArtistSeparators;
  }

  static List<String> _parseArtistSplitDelimiters(Object? raw) {
    if (raw is List) {
      final parsed = raw.whereType<String>().toList();
      return AppConstants.sanitizeArtistSplitDelimiters(parsed);
    }
    return List<String>.from(AppConstants.defaultArtistSplitDelimiters);
  }

  static int _parseMaxArtistsInFileName(Object? raw) {
    final parsed = switch (raw) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value),
      _ => null,
    };
    if (parsed != null && AppConstants.isValidMaxArtistsInFileName(parsed)) {
      return parsed;
    }
    return AppConstants.defaultMaxArtistsInFileName;
  }

  static String _parseArtistOverflowSuffix(Object? raw) {
    if (raw is String && AppConstants.isValidArtistOverflowSuffix(raw)) {
      return raw;
    }
    return AppConstants.defaultArtistOverflowSuffix;
  }

  static int _parseCoverCompressionQuality(Object? raw) {
    final parsed = switch (raw) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value),
      _ => null,
    };
    if (parsed != null && AppConstants.isValidCoverCompressionQuality(parsed)) {
      return parsed;
    }
    return AppConstants.defaultCoverCompressionQuality;
  }

  static int _parseCoverCompressionMaxDimension(Object? raw) {
    final parsed = switch (raw) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value),
      _ => null,
    };
    if (parsed != null &&
        AppConstants.isValidCoverCompressionMaxDimension(parsed)) {
      return parsed;
    }
    return AppConstants.defaultCoverCompressionMaxDimension;
  }

  static TranscodeOutputFormat _parseTranscodeOutputFormat(Object? raw) {
    if (raw is String) {
      for (final v in TranscodeOutputFormat.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultTranscodeOutputFormat;
  }

  static TranscodeLosslessPreset _parseTranscodeLosslessPreset(Object? raw) {
    if (raw is String) {
      for (final v in TranscodeLosslessPreset.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultTranscodeLosslessPreset;
  }

  static int _parseTranscodeMp3BitRateKbps(Object? raw) {
    final parsed = switch (raw) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value),
      _ => null,
    };
    if (parsed != null &&
        AppConstants.transcodeMp3BitRateOptions.contains(parsed)) {
      return parsed;
    }
    return AppConstants.defaultTranscodeMp3BitRateKbps;
  }

  static TranscodeOutputMode _parseTranscodeOutputMode(Object? raw) {
    if (raw is String) {
      for (final v in TranscodeOutputMode.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultTranscodeOutputMode;
  }

  static TranscodeOutputMode _parseSafeTranscodeOutputMode(
    Object? raw,
    Object? directoryRaw,
  ) {
    final mode = _parseTranscodeOutputMode(raw);
    if (mode == TranscodeOutputMode.outputDirectory &&
        _parseOptionalPath(directoryRaw) == null) {
      return AppConstants.defaultTranscodeOutputMode;
    }
    return mode;
  }

  static String? _parseOptionalPath(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int _parseTranscodeConcurrency(Object? raw) {
    final parsed = switch (raw) {
      int value => value,
      num value => value.round(),
      String value => int.tryParse(value),
      _ => null,
    };
    if (parsed == null) return AppConstants.defaultTranscodeConcurrency;
    return parsed
        .clamp(
          AppConstants.transcodeConcurrencyMin,
          AppConstants.transcodeConcurrencyMax,
        )
        .toInt();
  }

  static String _parseTranscodeSortCriteria(Object? raw) {
    if (raw is String) {
      switch (raw) {
        case 'name':
        case 'format':
        case 'sampleRate':
        case 'status':
          return raw;
      }
    }
    return AppConstants.defaultTranscodeSortCriteria;
  }

  static TranscodeItemFilter _parseTranscodeFilter(Object? raw) {
    if (raw is String) {
      for (final v in TranscodeItemFilter.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultTranscodeItemFilter;
  }

  static LyricSaveTarget _parseLyricSaveTarget(Object? raw) {
    if (raw is String) {
      for (final v in LyricSaveTarget.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultLyricSaveTarget;
  }

  static LyricOutputFormat _parseLyricOutputFormat(Object? raw) {
    if (raw is String) {
      for (final v in LyricOutputFormat.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultLyricOutputFormat;
  }

  static LyricTranslationLayout _parseLyricTranslationLayout(Object? raw) {
    if (raw is String) {
      for (final v in LyricTranslationLayout.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultLyricTranslationLayout;
  }

  static List<LyricTrackType> _parseLyricTrackOrder(Object? raw) {
    if (raw is List) {
      final parsed = <LyricTrackType>[];
      for (final item in raw) {
        if (item is String) {
          for (final v in LyricTrackType.values) {
            if (v.name == item) {
              parsed.add(v);
              break;
            }
          }
        }
      }
      if (parsed.isNotEmpty) {
        return AppConstants.sanitizeLyricTrackOrder(parsed);
      }
    }
    return List<LyricTrackType>.from(AppConstants.defaultLyricTrackOrder);
  }

  static LyricConflictPolicy _parseLyricConflictPolicy(Object? raw) {
    if (raw is String) {
      for (final v in LyricConflictPolicy.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultLyricConflictPolicy;
  }

  static List<LyricSourceId> _parseLyricEnabledSources(Object? raw) {
    if (raw is List) {
      final parsed = <LyricSourceId>[];
      for (final item in raw) {
        if (item is String) {
          for (final v in LyricSourceId.values) {
            if (v.name == item) {
              parsed.add(v);
              break;
            }
          }
        }
      }
      if (parsed.isNotEmpty) {
        return AppConstants.sanitizeLyricSourceOrder(parsed);
      }
    }
    return List<LyricSourceId>.from(AppConstants.defaultLyricSourceOrder);
  }

  static LyricItemFilter _parseLyricFilter(Object? raw) {
    if (raw is String) {
      for (final v in LyricItemFilter.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultLyricItemFilter;
  }

  static CoverSidecarNaming _parseCoverSidecarNaming(Object? raw) {
    if (raw is String) {
      for (final v in CoverSidecarNaming.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultCoverSidecarNaming;
  }

  static CoverSaveTarget _parseCoverSaveTarget(Object? raw) {
    if (raw is String) {
      for (final v in CoverSaveTarget.values) {
        if (v.name == raw) return v;
      }
    }
    return AppConstants.defaultCoverSaveTarget;
  }

  static List<MetadataSourceId> _parseMetadataEnabledSources(Object? raw) {
    if (raw is List) {
      final parsed = <MetadataSourceId>[];
      for (final item in raw) {
        if (item is String) {
          for (final v in MetadataSourceId.values) {
            if (v.name == item) {
              parsed.add(v);
              break;
            }
          }
        }
      }
      if (parsed.isNotEmpty) {
        return AppConstants.sanitizeMetadataEnabledSources(parsed);
      }
    }
    return List<MetadataSourceId>.from(
      AppConstants.defaultMetadataEnabledSources,
    );
  }

  static String _parseLyricSortCriteria(Object? raw) {
    if (raw is String) {
      switch (raw) {
        case 'name':
        case 'title':
        case 'artist':
        case 'status':
          return raw;
      }
    }
    return AppConstants.defaultLyricSortCriteria;
  }

  @override
  bool operator ==(Object other) {
    return other is AppConfigs &&
        other.locale == locale &&
        other.themeMode == themeMode &&
        other.themeHue == themeHue &&
        other.fontFamily == fontFamily &&
        other.sortCriteria == sortCriteria &&
        other.sortAscending == sortAscending &&
        other.pattern == pattern &&
        other.filter == filter &&
        listEquals(other.allowedArtistSeparators, allowedArtistSeparators) &&
        other.artistSeparator == artistSeparator &&
        listEquals(other.artistSplitDelimiters, artistSplitDelimiters) &&
        other.maxArtistsInFileName == maxArtistsInFileName &&
        other.artistOverflowSuffix == artistOverflowSuffix &&
        other.coverCompressionQuality == coverCompressionQuality &&
        other.coverCompressionMaxDimension == coverCompressionMaxDimension &&
        other.coverSidecarNaming == coverSidecarNaming &&
        other.coverSaveTarget == coverSaveTarget &&
        listEquals(other.metadataEnabledSources, metadataEnabledSources) &&
        other.singleFileAddMode == singleFileAddMode &&
        other.directoryAddMode == directoryAddMode &&
        other.sidebarExpanded == sidebarExpanded &&
        other.transcodeOutputFormat == transcodeOutputFormat &&
        other.transcodeLosslessPreset == transcodeLosslessPreset &&
        other.transcodeMp3BitRateKbps == transcodeMp3BitRateKbps &&
        other.allowFormatOnlyConversion == allowFormatOnlyConversion &&
        other.enableTranscodeDither == enableTranscodeDither &&
        other.transcodeOutputMode == transcodeOutputMode &&
        other.transcodeOutputDirectory == transcodeOutputDirectory &&
        other.ffmpegPath == ffmpegPath &&
        other.ffprobePath == ffprobePath &&
        other.transcodeConcurrency == transcodeConcurrency &&
        other.transcodeSortCriteria == transcodeSortCriteria &&
        other.transcodeSortAscending == transcodeSortAscending &&
        other.transcodeFilter == transcodeFilter &&
        other.lyricSaveTarget == lyricSaveTarget &&
        other.lyricSidecarDirectory == lyricSidecarDirectory &&
        other.lyricOutputFormat == lyricOutputFormat &&
        other.lyricTranslationLayout == lyricTranslationLayout &&
        listEquals(other.lyricTrackOrder, lyricTrackOrder) &&
        other.lyricConflictPolicy == lyricConflictPolicy &&
        other.lyricIncludeMetadataHeaders == lyricIncludeMetadataHeaders &&
        other.lyricSkipInstrumental == lyricSkipInstrumental &&
        listEquals(other.lyricEnabledSources, lyricEnabledSources) &&
        other.lyricFilter == lyricFilter &&
        other.lyricSortCriteria == lyricSortCriteria &&
        other.lyricSortAscending == lyricSortAscending;
  }

  @override
  int get hashCode => Object.hashAll([
    locale,
    themeMode,
    themeHue,
    fontFamily,
    sortCriteria,
    sortAscending,
    pattern,
    filter,
    Object.hashAll(allowedArtistSeparators),
    artistSeparator,
    Object.hashAll(artistSplitDelimiters),
    maxArtistsInFileName,
    artistOverflowSuffix,
    coverCompressionQuality,
    coverCompressionMaxDimension,
    coverSidecarNaming,
    coverSaveTarget,
    Object.hashAll(metadataEnabledSources),
    singleFileAddMode,
    directoryAddMode,
    sidebarExpanded,
    transcodeOutputFormat,
    transcodeLosslessPreset,
    transcodeMp3BitRateKbps,
    allowFormatOnlyConversion,
    enableTranscodeDither,
    transcodeOutputMode,
    transcodeOutputDirectory,
    ffmpegPath,
    ffprobePath,
    transcodeConcurrency,
    transcodeSortCriteria,
    transcodeSortAscending,
    transcodeFilter,
    lyricSaveTarget,
    lyricSidecarDirectory,
    lyricOutputFormat,
    lyricTranslationLayout,
    Object.hashAll(lyricTrackOrder),
    lyricConflictPolicy,
    lyricIncludeMetadataHeaders,
    lyricSkipInstrumental,
    Object.hashAll(lyricEnabledSources),
    lyricFilter,
    lyricSortCriteria,
    lyricSortAscending,
  ]);
}
