import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants.dart';
import 'configs/lyrics_config.dart';
import 'configs/metadata_config.dart';
import 'configs/naming_config.dart';
import 'configs/transcode_config.dart';
import 'configs/ui_config.dart';

export 'configs/lyrics_config.dart';
export 'configs/metadata_config.dart';
export 'configs/naming_config.dart';
export 'configs/transcode_config.dart';
export 'configs/ui_config.dart';

class AppConfigs {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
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
    this.schemaVersion = currentSchemaVersion,
    this.locale = AppConstants.defaultLocale,
    this.themeMode = AppConstants.defaultThemeMode,
    this.themeHue = AppConstants.defaultThemeHue,
    this.fontFamily,
    this.sortCriteria = AppConstants.defaultSortCriteria,
    this.sortAscending = AppConstants.defaultSortAscending,
    this.pattern = AppConstants.defaultNamingPattern,
    this.filter = AppConstants.defaultFileFilter,
    this.allowedArtistSeparators = AppConstants.defaultAllowedArtistSeparators,
    this.artistSeparator = AppConstants.defaultArtistSeparator,
    this.artistSplitDelimiters = AppConstants.defaultArtistSplitDelimiters,
    this.maxArtistsInFileName = AppConstants.defaultMaxArtistsInFileName,
    this.artistOverflowSuffix = AppConstants.defaultArtistOverflowSuffix,
    this.coverCompressionQuality = AppConstants.defaultCoverCompressionQuality,
    this.coverCompressionMaxDimension =
        AppConstants.defaultCoverCompressionMaxDimension,
    this.coverSidecarNaming = AppConstants.defaultCoverSidecarNaming,
    this.coverSaveTarget = AppConstants.defaultCoverSaveTarget,
    this.metadataEnabledSources = AppConstants.defaultMetadataEnabledSources,
    this.singleFileAddMode = AppConstants.defaultSingleFileAddMode,
    this.directoryAddMode = AppConstants.defaultDirectoryAddMode,
    this.sidebarExpanded = AppConstants.defaultSidebarExpanded,
    this.transcodeOutputFormat = AppConstants.defaultTranscodeOutputFormat,
    this.transcodeLosslessPreset = AppConstants.defaultTranscodeLosslessPreset,
    this.transcodeMp3BitRateKbps = AppConstants.defaultTranscodeMp3BitRateKbps,
    this.allowFormatOnlyConversion =
        AppConstants.defaultAllowFormatOnlyConversion,
    this.enableTranscodeDither = AppConstants.defaultEnableTranscodeDither,
    this.transcodeOutputMode = AppConstants.defaultTranscodeOutputMode,
    this.transcodeOutputDirectory,
    this.ffmpegPath,
    this.ffprobePath,
    this.transcodeConcurrency = AppConstants.defaultTranscodeConcurrency,
    this.transcodeSortCriteria = AppConstants.defaultTranscodeSortCriteria,
    this.transcodeSortAscending = AppConstants.defaultSortAscending,
    this.transcodeFilter = AppConstants.defaultTranscodeItemFilter,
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

  UiConfig get ui => UiConfig(
    locale: locale,
    themeMode: themeMode,
    themeHue: themeHue,
    fontFamily: fontFamily,
    sidebarExpanded: sidebarExpanded,
    singleFileAddMode: singleFileAddMode,
    directoryAddMode: directoryAddMode,
  );

  NamingConfig get naming => NamingConfig(
    sortCriteria: sortCriteria,
    sortAscending: sortAscending,
    pattern: pattern,
    filter: filter,
    allowedArtistSeparators: allowedArtistSeparators,
    artistSeparator: artistSeparator,
    artistSplitDelimiters: artistSplitDelimiters,
    maxArtistsInFileName: maxArtistsInFileName,
    artistOverflowSuffix: artistOverflowSuffix,
  );

  MetadataConfig get metadata => MetadataConfig(
    coverCompressionQuality: coverCompressionQuality,
    coverCompressionMaxDimension: coverCompressionMaxDimension,
    coverSidecarNaming: coverSidecarNaming,
    coverSaveTarget: coverSaveTarget,
    metadataEnabledSources: metadataEnabledSources,
  );

  TranscodeConfig get transcode => TranscodeConfig(
    outputFormat: transcodeOutputFormat,
    losslessPreset: transcodeLosslessPreset,
    mp3BitRateKbps: transcodeMp3BitRateKbps,
    allowFormatOnlyConversion: allowFormatOnlyConversion,
    enableDither: enableTranscodeDither,
    outputMode: transcodeOutputMode,
    outputDirectory: transcodeOutputDirectory,
    ffmpegPath: ffmpegPath,
    ffprobePath: ffprobePath,
    concurrency: transcodeConcurrency,
    sortCriteria: transcodeSortCriteria,
    sortAscending: transcodeSortAscending,
    filter: transcodeFilter,
  );

  LyricsConfig get lyrics => LyricsConfig(
    saveTarget: lyricSaveTarget,
    sidecarDirectory: lyricSidecarDirectory,
    outputFormat: lyricOutputFormat,
    translationLayout: lyricTranslationLayout,
    trackOrder: lyricTrackOrder,
    conflictPolicy: lyricConflictPolicy,
    includeMetadataHeaders: lyricIncludeMetadataHeaders,
    skipInstrumental: lyricSkipInstrumental,
    enabledSources: lyricEnabledSources,
    filter: lyricFilter,
    sortCriteria: lyricSortCriteria,
    sortAscending: lyricSortAscending,
  );

  /// Applies forward schema migrations before parsing persisted JSON.
  static Map<String, dynamic> migrateJson(Map<String, dynamic> rawJson) {
    final migrated = Map<String, dynamic>.of(rawJson);
    final rawVersion = _parseInt(migrated['schemaVersion']) ?? 0;
    if (rawVersion < 1) {
      migrated['schemaVersion'] = currentSchemaVersion;
    }
    return migrated;
  }

  static AppConfigs defaults() => const AppConfigs();

  static AppConfigs fromJson(Map<String, dynamic> rawJson) {
    final json = migrateJson(rawJson);
    final allowedArtistSeparators = _parseAllowedArtistSeparators(
      json['allowedArtistSeparators'],
      legacySeparator: json['artistSeparator'],
    );
    final transcodeOutputDirectory = _parseOptionalPath(
      json['transcodeOutputDirectory'],
    );
    final outputMode = _parseEnum(
      json['transcodeOutputMode'],
      TranscodeOutputMode.values,
      AppConstants.defaultTranscodeOutputMode,
    );
    return AppConfigs(
      schemaVersion: currentSchemaVersion,
      locale: _parseNonEmptyString(json['locale']),
      themeMode: _parseEnum(
        json['themeMode'],
        ThemeMode.values,
        AppConstants.defaultThemeMode,
      ),
      themeHue: _parseThemeHue(
        json['themeHue'],
        legacySeedColor: json['seedColor'],
      ),
      fontFamily: _parseFontFamily(json['fontFamily']),
      sortCriteria: _parseAllowedString(json['sortCriteria'], const {
        'name',
        'artist',
        'title',
        'size',
        'modified',
      }, AppConstants.defaultSortCriteria),
      sortAscending: _parseBool(
        json['sortAscending'],
        AppConstants.defaultSortAscending,
      ),
      pattern:
          _parseNonEmptyString(json['pattern']) ??
          AppConstants.defaultNamingPattern,
      filter: _parseEnum(
        json['filter'],
        FileFilter.values,
        AppConstants.defaultFileFilter,
      ),
      allowedArtistSeparators: allowedArtistSeparators,
      artistSeparator: allowedArtistSeparators.first,
      artistSplitDelimiters: json['artistSplitDelimiters'] is List
          ? AppConstants.sanitizeArtistSplitDelimiters(
              (json['artistSplitDelimiters'] as List).whereType<String>(),
            )
          : List<String>.from(AppConstants.defaultArtistSplitDelimiters),
      maxArtistsInFileName: _parseValidatedInt(
        json['maxArtistsInFileName'],
        AppConstants.isValidMaxArtistsInFileName,
        AppConstants.defaultMaxArtistsInFileName,
      ),
      artistOverflowSuffix:
          json['artistOverflowSuffix'] is String &&
              AppConstants.isValidArtistOverflowSuffix(
                json['artistOverflowSuffix'] as String,
              )
          ? json['artistOverflowSuffix'] as String
          : AppConstants.defaultArtistOverflowSuffix,
      coverCompressionQuality: _parseValidatedInt(
        json['coverCompressionQuality'],
        AppConstants.isValidCoverCompressionQuality,
        AppConstants.defaultCoverCompressionQuality,
      ),
      coverCompressionMaxDimension: _parseValidatedInt(
        json['coverCompressionMaxDimension'],
        AppConstants.isValidCoverCompressionMaxDimension,
        AppConstants.defaultCoverCompressionMaxDimension,
      ),
      coverSidecarNaming: _parseEnum(
        json['coverSidecarNaming'],
        CoverSidecarNaming.values,
        AppConstants.defaultCoverSidecarNaming,
      ),
      coverSaveTarget: _parseEnum(
        json['coverSaveTarget'],
        CoverSaveTarget.values,
        AppConstants.defaultCoverSaveTarget,
      ),
      metadataEnabledSources: _parseEnumList(
        json['metadataEnabledSources'],
        MetadataSourceId.values,
        AppConstants.sanitizeMetadataEnabledSources,
        AppConstants.defaultMetadataEnabledSources,
      ),
      singleFileAddMode: _parseEnum(
        json['singleFileAddMode'],
        FileAddMode.values,
        AppConstants.defaultSingleFileAddMode,
      ),
      directoryAddMode: _parseEnum(
        json['directoryAddMode'],
        FileAddMode.values,
        AppConstants.defaultDirectoryAddMode,
      ),
      sidebarExpanded: _parseBool(
        json['sidebarExpanded'],
        AppConstants.defaultSidebarExpanded,
      ),
      transcodeOutputFormat: _parseEnum(
        json['transcodeOutputFormat'],
        TranscodeOutputFormat.values,
        AppConstants.defaultTranscodeOutputFormat,
      ),
      transcodeLosslessPreset: _parseEnum(
        json['transcodeLosslessPreset'],
        TranscodeLosslessPreset.values,
        AppConstants.defaultTranscodeLosslessPreset,
      ),
      transcodeMp3BitRateKbps: _parseValidatedInt(
        json['transcodeMp3BitRateKbps'],
        AppConstants.transcodeMp3BitRateOptions.contains,
        AppConstants.defaultTranscodeMp3BitRateKbps,
      ),
      allowFormatOnlyConversion: _parseBool(
        json['allowFormatOnlyConversion'],
        AppConstants.defaultAllowFormatOnlyConversion,
      ),
      enableTranscodeDither: _parseBool(
        json['enableTranscodeDither'],
        AppConstants.defaultEnableTranscodeDither,
      ),
      transcodeOutputMode:
          outputMode == TranscodeOutputMode.outputDirectory &&
              transcodeOutputDirectory == null
          ? AppConstants.defaultTranscodeOutputMode
          : outputMode,
      transcodeOutputDirectory: transcodeOutputDirectory,
      ffmpegPath: _parseOptionalPath(json['ffmpegPath']),
      ffprobePath: _parseOptionalPath(json['ffprobePath']),
      transcodeConcurrency:
          _parseInt(json['transcodeConcurrency'])
              ?.clamp(
                AppConstants.transcodeConcurrencyMin,
                AppConstants.transcodeConcurrencyMax,
              )
              .toInt() ??
          AppConstants.defaultTranscodeConcurrency,
      transcodeSortCriteria: _parseAllowedString(
        json['transcodeSortCriteria'],
        const {'name', 'format', 'sampleRate', 'status'},
        AppConstants.defaultTranscodeSortCriteria,
      ),
      transcodeSortAscending: _parseBool(
        json['transcodeSortAscending'],
        AppConstants.defaultSortAscending,
      ),
      transcodeFilter: _parseEnum(
        json['transcodeFilter'],
        TranscodeItemFilter.values,
        AppConstants.defaultTranscodeItemFilter,
      ),
      lyricSaveTarget: _parseEnum(
        json['lyricSaveTarget'],
        LyricSaveTarget.values,
        AppConstants.defaultLyricSaveTarget,
      ),
      lyricSidecarDirectory: _parseOptionalPath(json['lyricSidecarDirectory']),
      lyricOutputFormat: _parseEnum(
        json['lyricOutputFormat'],
        LyricOutputFormat.values,
        AppConstants.defaultLyricOutputFormat,
      ),
      lyricTranslationLayout: _parseEnum(
        json['lyricTranslationLayout'],
        LyricTranslationLayout.values,
        AppConstants.defaultLyricTranslationLayout,
      ),
      lyricTrackOrder: _parseEnumList(
        json['lyricTrackOrder'],
        LyricTrackType.values,
        AppConstants.sanitizeLyricTrackOrder,
        AppConstants.defaultLyricTrackOrder,
      ),
      lyricConflictPolicy: _parseEnum(
        json['lyricConflictPolicy'],
        LyricConflictPolicy.values,
        AppConstants.defaultLyricConflictPolicy,
      ),
      lyricIncludeMetadataHeaders: _parseBool(
        json['lyricIncludeMetadataHeaders'],
        AppConstants.defaultLyricIncludeMetadataHeaders,
      ),
      lyricSkipInstrumental: _parseBool(
        json['lyricSkipInstrumental'],
        AppConstants.defaultLyricSkipInstrumental,
      ),
      lyricEnabledSources: _parseEnumList(
        json['lyricEnabledSources'],
        LyricSourceId.values,
        AppConstants.sanitizeLyricSourceOrder,
        AppConstants.defaultLyricSourceOrder,
      ),
      lyricFilter: _parseEnum(
        json['lyricFilter'],
        LyricItemFilter.values,
        AppConstants.defaultLyricItemFilter,
      ),
      lyricSortCriteria: _parseAllowedString(json['lyricSortCriteria'], const {
        'name',
        'title',
        'artist',
        'status',
      }, AppConstants.defaultLyricSortCriteria),
      lyricSortAscending: _parseBool(
        json['lyricSortAscending'],
        AppConstants.defaultSortAscending,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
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

  static bool _parseBool(Object? raw, bool fallback) =>
      raw is bool ? raw : fallback;

  static String? _parseNonEmptyString(Object? raw) =>
      raw is String && raw.isNotEmpty ? raw : null;

  static String? _parseOptionalPath(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 非空字符串视为自定义字体，否则回退到内置默认字体（null）。
  static String? _parseFontFamily(Object? raw) {
    final trimmed = _parseOptionalPath(raw);
    return trimmed == AppConstants.defaultFontFamily ? null : trimmed;
  }

  static int? _parseInt(Object? raw) => switch (raw) {
    int value => value,
    num value => value.round(),
    String value => int.tryParse(value),
    _ => null,
  };

  static int _parseValidatedInt(
    Object? raw,
    bool Function(int) isValid,
    int fallback,
  ) {
    final parsed = _parseInt(raw);
    return parsed != null && isValid(parsed) ? parsed : fallback;
  }

  static String _parseAllowedString(
    Object? raw,
    Set<String> allowed,
    String fallback,
  ) => raw is String && allowed.contains(raw) ? raw : fallback;

  static T _parseEnum<T extends Enum>(Object? raw, List<T> values, T fallback) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    return fallback;
  }

  static List<T> _parseEnumList<T extends Enum>(
    Object? raw,
    List<T> values,
    List<T> Function(Iterable<T>) sanitize,
    List<T> fallback,
  ) {
    if (raw is List) {
      final parsed = [
        for (final item in raw)
          if (item is String) ...values.where((v) => v.name == item),
      ];
      if (parsed.isNotEmpty) return sanitize(parsed);
    }
    return List<T>.from(fallback);
  }

  static int _parseThemeHue(Object? raw, {Object? legacySeedColor}) {
    final parsed = _parseInt(raw);
    if (parsed != null) {
      return parsed.clamp(AppConstants.themeHueMin, AppConstants.themeHueMax);
    }
    return switch (legacySeedColor) {
          'teal' => 180,
          'blue' => 220,
          'indigo' => 255,
          'purple' => 285,
          'pink' => 330,
          'orange' => 35,
          'green' => 140,
          'red' => 0,
          _ => null,
        } ??
        AppConstants.defaultThemeHue;
  }

  static List<String> _parseAllowedArtistSeparators(
    Object? raw, {
    Object? legacySeparator,
  }) {
    if (raw is List) {
      return AppConstants.sanitizeAllowedArtistSeparators(
        raw.whereType<String>(),
      );
    }
    if (legacySeparator is String &&
        AppConstants.isValidArtistSeparator(legacySeparator)) {
      return [legacySeparator];
    }
    return AppConstants.defaultAllowedArtistSeparators;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppConfigs &&
        other.schemaVersion == schemaVersion &&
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
    schemaVersion,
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
