import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/app_configs.dart';

void main() {
  group('AppConfigs custom ffmpeg paths', () {
    test('defaults to null for auto-detection', () {
      final defaults = AppConfigs.defaults();
      expect(defaults.ffmpegPath, isNull);
      expect(defaults.ffprobePath, isNull);
      expect(AppConfigs.fromJson({}).ffmpegPath, isNull);
      expect(AppConfigs.fromJson({}).ffprobePath, isNull);
    });

    test(
      'trims custom paths, round-trips json, and participates in equality',
      () {
        final config = AppConfigs.fromJson({
          'ffmpegPath': '  C:/tools/ffmpeg.exe  ',
          'ffprobePath': '   ',
        });
        expect(config.ffmpegPath, 'C:/tools/ffmpeg.exe');
        expect(config.ffprobePath, isNull);

        final restored = AppConfigs.fromJson(config.toJson());
        expect(restored, config);
        expect(restored.hashCode, config.hashCode);

        final different = AppConfigs.fromJson({
          'ffmpegPath': 'D:/tools/ffmpeg.exe',
        });
        expect(different == config, isFalse);
      },
    );
  });

  group('AppConfigs font family', () {
    test('defaults to built-in font (null)', () {
      expect(AppConfigs.defaults().fontFamily, isNull);
      expect(AppConfigs.fromJson({}).fontFamily, isNull);
    });

    test('reads trimmed custom font and round-trips via json', () {
      final config = AppConfigs.fromJson({'fontFamily': '  Segoe UI '});
      expect(config.fontFamily, 'Segoe UI');
      final restored = AppConfigs.fromJson(config.toJson());
      expect(restored.fontFamily, 'Segoe UI');
      expect(restored, config);
    });

    test('falls back to default for invalid or built-in values', () {
      expect(AppConfigs.fromJson({'fontFamily': 42}).fontFamily, isNull);
      expect(AppConfigs.fromJson({'fontFamily': '   '}).fontFamily, isNull);
      expect(
        AppConfigs.fromJson({
          'fontFamily': AppConstants.defaultFontFamily,
        }).fontFamily,
        isNull,
      );
    });

    test('participates in equality', () {
      final a = AppConfigs.fromJson({'fontFamily': 'Arial'});
      final b = AppConfigs.fromJson({'fontFamily': 'Consolas'});
      expect(a == b, isFalse);
    });
  });

  group('AppConfigs theme hue', () {
    test('reads themeHue field from json', () {
      final config = AppConfigs.fromJson({'themeHue': 250});
      expect(config.themeHue, 250);
    });

    test('migrates legacy seedColor to themeHue', () {
      final config = AppConfigs.fromJson({'seedColor': 'purple'});
      expect(config.themeHue, 285);
    });

    test('falls back to default hue when value is invalid', () {
      final config = AppConfigs.fromJson({'themeHue': 'invalid'});
      expect(config.themeHue, AppConstants.defaultThemeHue);
    });

    test('clamps numeric hue into valid range', () {
      final high = AppConfigs.fromJson({'themeHue': 999});
      final low = AppConfigs.fromJson({'themeHue': -10});
      expect(high.themeHue, AppConstants.themeHueMax);
      expect(low.themeHue, AppConstants.themeHueMin);
    });

    test('serializes themeHue field', () {
      final config = AppConfigs.defaults();
      final json = config.toJson();
      expect(json['themeHue'], config.themeHue);
      expect(json.containsKey('seedColor'), isFalse);
    });
  });

  group('AppConfigs theme mode and file add modes', () {
    test('reads and serializes themeMode and add modes', () {
      final config = AppConfigs.fromJson({
        'themeMode': 'dark',
        'singleFileAddMode': 'replace',
        'directoryAddMode': 'append',
      });

      expect(config.themeMode, ThemeMode.dark);
      expect(config.singleFileAddMode, FileAddMode.replace);
      expect(config.directoryAddMode, FileAddMode.append);

      final json = config.toJson();
      expect(json['themeMode'], 'dark');
      expect(json['singleFileAddMode'], 'replace');
      expect(json['directoryAddMode'], 'append');
    });

    test('falls back to defaults for missing or invalid values', () {
      final missing = AppConfigs.fromJson({});
      expect(missing.themeMode, AppConstants.defaultThemeMode);
      expect(missing.singleFileAddMode, AppConstants.defaultSingleFileAddMode);
      expect(missing.directoryAddMode, AppConstants.defaultDirectoryAddMode);

      final invalid = AppConfigs.fromJson({
        'themeMode': 'neon',
        'singleFileAddMode': 'merge',
        'directoryAddMode': 42,
      });
      expect(invalid.themeMode, AppConstants.defaultThemeMode);
      expect(invalid.singleFileAddMode, AppConstants.defaultSingleFileAddMode);
      expect(invalid.directoryAddMode, AppConstants.defaultDirectoryAddMode);
    });
  });

  group('AppConfigs sidebar expanded', () {
    test('falls back to default when sidebarExpanded is missing', () {
      final config = AppConfigs.fromJson({});
      expect(config.sidebarExpanded, AppConstants.defaultSidebarExpanded);
    });

    test('reads sidebarExpanded from json', () {
      final config = AppConfigs.fromJson({'sidebarExpanded': false});
      expect(config.sidebarExpanded, isFalse);
    });

    test('serializes sidebarExpanded field', () {
      final config = AppConfigs.fromJson({'sidebarExpanded': false});
      final json = config.toJson();
      expect(json['sidebarExpanded'], isFalse);
    });
  });

  group('AppConfigs transcode settings', () {
    test('reads and serializes transcode fields', () {
      final config = AppConfigs.fromJson({
        'transcodeOutputFormat': 'mp3',
        'transcodeLosslessPreset': 'studio24',
        'transcodeMp3BitRateKbps': 256,
        'allowFormatOnlyConversion': true,
        'enableTranscodeDither': true,
        'transcodeOutputMode': 'replaceOriginal',
        'transcodeOutputDirectory': 'E:/Music/Out',
        'transcodeConcurrency': 99,
      });

      expect(config.transcodeOutputFormat, TranscodeOutputFormat.mp3);
      expect(config.transcodeLosslessPreset, TranscodeLosslessPreset.studio24);
      expect(config.transcodeMp3BitRateKbps, 256);
      expect(config.allowFormatOnlyConversion, isTrue);
      expect(config.enableTranscodeDither, isTrue);
      expect(config.transcodeOutputMode, TranscodeOutputMode.replaceOriginal);
      expect(config.transcodeOutputDirectory, 'E:/Music/Out');
      expect(config.transcodeConcurrency, AppConstants.transcodeConcurrencyMax);

      final json = config.toJson();
      expect(json['transcodeOutputFormat'], 'mp3');
      expect(json['transcodeLosslessPreset'], 'studio24');
      expect(json['transcodeMp3BitRateKbps'], 256);
      expect(json['allowFormatOnlyConversion'], isTrue);
      expect(json['enableTranscodeDither'], isTrue);
      expect(json['transcodeOutputMode'], 'replaceOriginal');
      expect(json['transcodeOutputDirectory'], 'E:/Music/Out');
      expect(
        json['transcodeConcurrency'],
        AppConstants.transcodeConcurrencyMax,
      );
    });

    test(
      'falls back outputDirectory mode to default when directory is missing',
      () {
        final config = AppConfigs.fromJson({
          'transcodeOutputMode': 'outputDirectory',
        });
        expect(
          config.transcodeOutputMode,
          AppConstants.defaultTranscodeOutputMode,
        );
      },
    );

    test('preserves outputDirectory mode when directory is present', () {
      final config = AppConfigs.fromJson({
        'transcodeOutputMode': 'outputDirectory',
        'transcodeOutputDirectory': 'E:/Music/Out',
      });
      expect(config.transcodeOutputMode, TranscodeOutputMode.outputDirectory);
      expect(config.transcodeOutputDirectory, 'E:/Music/Out');
    });

    test('reads and serializes transcode sort/filter fields', () {
      final config = AppConfigs.fromJson({
        'transcodeSortCriteria': 'format',
        'transcodeSortAscending': false,
        'transcodeFilter': 'ready',
      });

      expect(config.transcodeSortCriteria, 'format');
      expect(config.transcodeSortAscending, isFalse);
      expect(config.transcodeFilter, TranscodeItemFilter.ready);

      final json = config.toJson();
      expect(json['transcodeSortCriteria'], 'format');
      expect(json['transcodeSortAscending'], isFalse);
      expect(json['transcodeFilter'], 'ready');
    });

    test('falls back transcode sort/filter to defaults when missing', () {
      final config = AppConfigs.fromJson({});

      expect(
        config.transcodeSortCriteria,
        AppConstants.defaultTranscodeSortCriteria,
      );
      expect(config.transcodeSortAscending, AppConstants.defaultSortAscending);
      expect(config.transcodeFilter, AppConstants.defaultTranscodeItemFilter);
    });

    test('falls back transcode sort criteria for invalid value', () {
      final config = AppConfigs.fromJson({'transcodeSortCriteria': 'invalid'});
      expect(
        config.transcodeSortCriteria,
        AppConstants.defaultTranscodeSortCriteria,
      );
    });
  });

  group('AppConfigs allowedArtistSeparators', () {
    test('reads allowedArtistSeparators from json', () {
      final config = AppConfigs.fromJson({
        'allowedArtistSeparators': [';', '、'],
      });
      expect(config.allowedArtistSeparators, [';', '、']);
      expect(config.artistSeparator, ';');
    });

    test('migrates legacy artistSeparator to allowedArtistSeparators', () {
      final config = AppConfigs.fromJson({'artistSeparator': '·'});
      expect(config.allowedArtistSeparators, ['·']);
      expect(config.artistSeparator, '·');
    });

    test('falls back to default when empty or invalid', () {
      final config = AppConfigs.fromJson({
        'allowedArtistSeparators': ['invalid', '/'],
      });
      expect(
        config.allowedArtistSeparators,
        AppConstants.defaultAllowedArtistSeparators,
      );
      expect(config.artistSeparator, AppConstants.defaultArtistSeparator);

      final emptyConfig = AppConfigs.fromJson({
        'allowedArtistSeparators': <String>[],
      });
      expect(
        emptyConfig.allowedArtistSeparators,
        AppConstants.defaultAllowedArtistSeparators,
      );
      expect(emptyConfig.artistSeparator, AppConstants.defaultArtistSeparator);
    });

    test('serializes allowedArtistSeparators and artistSeparator', () {
      final config = AppConfigs.fromJson({
        'allowedArtistSeparators': ['_', ';', '、'],
      });
      final json = config.toJson();
      expect(json['allowedArtistSeparators'], ['_', ';', '、']);
      expect(json['artistSeparator'], '_');
    });
  });

  group('AppConfigs artistSplitDelimiters', () {
    test('falls back to default delimiters when missing', () {
      final config = AppConfigs.fromJson({});
      expect(
        config.artistSplitDelimiters,
        AppConstants.defaultArtistSplitDelimiters,
      );
    });

    test('reads and serializes custom delimiters', () {
      final config = AppConfigs.fromJson({
        'artistSplitDelimiters': ['/', 'feat.', ' & ', '+'],
      });
      expect(config.artistSplitDelimiters, ['/', 'feat.', ' & ', '+']);
      expect(config.toJson()['artistSplitDelimiters'], [
        '/',
        'feat.',
        ' & ',
        '+',
      ]);
    });

    test('preserves explicit empty list and filters invalid entries', () {
      final emptyConfig = AppConfigs.fromJson({
        'artistSplitDelimiters': <String>[],
      });
      expect(emptyConfig.artistSplitDelimiters, isEmpty);

      final sanitizedConfig = AppConfigs.fromJson({
        'artistSplitDelimiters': ['', '   ', 'a\nb', '/', '/', '、'],
      });
      expect(sanitizedConfig.artistSplitDelimiters, ['/', '、']);
    });
  });

  group('AppConfigs maxArtistsInFileName and artistOverflowSuffix', () {
    test('falls back to defaults when missing or invalid', () {
      final missing = AppConfigs.fromJson({});
      expect(
        missing.maxArtistsInFileName,
        AppConstants.defaultMaxArtistsInFileName,
      );
      expect(
        missing.artistOverflowSuffix,
        AppConstants.defaultArtistOverflowSuffix,
      );

      final invalid = AppConfigs.fromJson({
        'maxArtistsInFileName': -5,
        'artistOverflowSuffix': '/',
      });
      expect(
        invalid.maxArtistsInFileName,
        AppConstants.defaultMaxArtistsInFileName,
      );
      expect(
        invalid.artistOverflowSuffix,
        AppConstants.defaultArtistOverflowSuffix,
      );
    });

    test('reads and serializes valid limit and suffix values', () {
      final config = AppConfigs.fromJson({
        'maxArtistsInFileName': 3,
        'artistOverflowSuffix': '等',
      });
      expect(config.maxArtistsInFileName, 3);
      expect(config.artistOverflowSuffix, '等');

      final json = config.toJson();
      expect(json['maxArtistsInFileName'], 3);
      expect(json['artistOverflowSuffix'], '等');

      final unlimited = AppConfigs.fromJson({
        'maxArtistsInFileName': 0,
        'artistOverflowSuffix': '',
      });
      expect(unlimited.maxArtistsInFileName, 0);
      expect(unlimited.artistOverflowSuffix, '');
    });
  });

  group('AppConfigs lyrics settings', () {
    test('falls back to defaults when missing or invalid', () {
      final missing = AppConfigs.fromJson({});
      expect(missing.lyricSaveTarget, AppConstants.defaultLyricSaveTarget);
      expect(missing.lyricSidecarDirectory, isNull);
      expect(missing.lyricOutputFormat, AppConstants.defaultLyricOutputFormat);
      expect(
        missing.lyricTranslationLayout,
        AppConstants.defaultLyricTranslationLayout,
      );
      expect(missing.lyricTrackOrder, AppConstants.defaultLyricTrackOrder);
      expect(
        missing.lyricConflictPolicy,
        AppConstants.defaultLyricConflictPolicy,
      );
      expect(
        missing.lyricIncludeMetadataHeaders,
        AppConstants.defaultLyricIncludeMetadataHeaders,
      );
      expect(
        missing.lyricSkipInstrumental,
        AppConstants.defaultLyricSkipInstrumental,
      );
      expect(missing.lyricEnabledSources, AppConstants.defaultLyricSourceOrder);
      expect(missing.lyricFilter, AppConstants.defaultLyricItemFilter);
      expect(missing.lyricSortCriteria, AppConstants.defaultLyricSortCriteria);
      expect(missing.lyricSortAscending, AppConstants.defaultSortAscending);

      final invalid = AppConfigs.fromJson({
        'lyricSaveTarget': 'unknown',
        'lyricSidecarDirectory': '   ',
        'lyricOutputFormat': 'invalid',
        'lyricTranslationLayout': 'invalid',
        'lyricTrackOrder': ['invalid'],
        'lyricConflictPolicy': 'invalid',
        'lyricIncludeMetadataHeaders': 'not_bool',
        'lyricSkipInstrumental': 'not_bool',
        'lyricEnabledSources': ['unknown'],
        'lyricFilter': 'invalid',
        'lyricSortCriteria': 'unknown',
        'lyricSortAscending': 'not_bool',
      });
      expect(invalid.lyricSaveTarget, AppConstants.defaultLyricSaveTarget);
      expect(invalid.lyricSidecarDirectory, isNull);
      expect(invalid.lyricOutputFormat, AppConstants.defaultLyricOutputFormat);
      expect(
        invalid.lyricTranslationLayout,
        AppConstants.defaultLyricTranslationLayout,
      );
      expect(invalid.lyricTrackOrder, AppConstants.defaultLyricTrackOrder);
      expect(
        invalid.lyricConflictPolicy,
        AppConstants.defaultLyricConflictPolicy,
      );
      expect(
        invalid.lyricIncludeMetadataHeaders,
        AppConstants.defaultLyricIncludeMetadataHeaders,
      );
      expect(
        invalid.lyricSkipInstrumental,
        AppConstants.defaultLyricSkipInstrumental,
      );
      expect(invalid.lyricEnabledSources, AppConstants.defaultLyricSourceOrder);
      expect(invalid.lyricFilter, AppConstants.defaultLyricItemFilter);
      expect(invalid.lyricSortCriteria, AppConstants.defaultLyricSortCriteria);
      expect(invalid.lyricSortAscending, AppConstants.defaultSortAscending);
    });

    test('persists Kuwo enabled sources and round-trips every source id', () {
      final kuwoOnly = AppConfigs.fromJson({
        'lyricEnabledSources': ['kuwo'],
      });
      expect(kuwoOnly.lyricEnabledSources, [LyricSourceId.kuwo]);
      expect(kuwoOnly.toJson()['lyricEnabledSources'], ['kuwo']);
      expect(AppConfigs.fromJson(kuwoOnly.toJson()), kuwoOnly);

      final allSources = AppConfigs.fromJson({
        'lyricEnabledSources': [
          for (final source in LyricSourceId.values) source.name,
        ],
      });
      expect(allSources.lyricEnabledSources, LyricSourceId.values);
      expect(allSources.toJson()['lyricEnabledSources'], [
        for (final source in LyricSourceId.values) source.name,
      ]);
      expect(AppConfigs.fromJson(allSources.toJson()), allSources);
    });

    test('reads, sanitizes, and serializes valid lyrics settings', () {
      final config = AppConfigs.fromJson({
        'lyricSaveTarget': 'both',
        'lyricSidecarDirectory': ' D:/Lyrics ',
        'lyricOutputFormat': 'ttml',
        'lyricTranslationLayout': 'slashInline',
        'lyricTrackOrder': ['translation', 'romanization'],
        'lyricConflictPolicy': 'overwrite',
        'lyricIncludeMetadataHeaders': false,
        'lyricSkipInstrumental': false,
        'lyricEnabledSources': ['qq', 'netease', 'qq'],
        'lyricFilter': 'lineOnly',
        'lyricSortCriteria': 'artist',
        'lyricSortAscending': false,
      });

      expect(config.lyricSaveTarget, LyricSaveTarget.both);
      expect(config.lyricSidecarDirectory, 'D:/Lyrics');
      expect(config.lyricOutputFormat, LyricOutputFormat.ttml);
      expect(config.lyricTranslationLayout, LyricTranslationLayout.slashInline);
      // Original track is always prepended when omitted.
      expect(config.lyricTrackOrder, [
        LyricTrackType.original,
        LyricTrackType.translation,
        LyricTrackType.romanization,
      ]);
      expect(config.lyricConflictPolicy, LyricConflictPolicy.overwrite);
      expect(config.lyricIncludeMetadataHeaders, isFalse);
      expect(config.lyricSkipInstrumental, isFalse);
      expect(config.lyricEnabledSources, [
        LyricSourceId.qq,
        LyricSourceId.netease,
      ]);
      expect(config.lyricFilter, LyricItemFilter.lineOnly);
      expect(config.lyricSortCriteria, 'artist');
      expect(config.lyricSortAscending, isFalse);

      final json = config.toJson();
      expect(json['lyricSaveTarget'], 'both');
      expect(json['lyricSidecarDirectory'], 'D:/Lyrics');
      expect(json['lyricOutputFormat'], 'ttml');
      expect(json['lyricTranslationLayout'], 'slashInline');
      expect(json['lyricTrackOrder'], [
        'original',
        'translation',
        'romanization',
      ]);
      expect(json['lyricConflictPolicy'], 'overwrite');
      expect(json['lyricIncludeMetadataHeaders'], isFalse);
      expect(json['lyricSkipInstrumental'], isFalse);
      expect(json['lyricEnabledSources'], ['qq', 'netease']);
      expect(json['lyricFilter'], 'lineOnly');
      expect(json['lyricSortCriteria'], 'artist');
      expect(json['lyricSortAscending'], isFalse);
      expect(AppConfigs.fromJson(json), config);
    });
  });

  group('AppConfigs cover compression settings', () {
    test('falls back to defaults when missing or invalid', () {
      final missing = AppConfigs.fromJson({});
      expect(
        missing.coverCompressionQuality,
        AppConstants.defaultCoverCompressionQuality,
      );
      expect(
        missing.coverCompressionMaxDimension,
        AppConstants.defaultCoverCompressionMaxDimension,
      );
      expect(
        missing.coverSidecarNaming,
        AppConstants.defaultCoverSidecarNaming,
      );
      expect(missing.coverSaveTarget, AppConstants.defaultCoverSaveTarget);

      final invalid = AppConfigs.fromJson({
        'coverCompressionQuality': 42,
        'coverCompressionMaxDimension': -100,
        'coverSidecarNaming': 'invalid_name',
        'coverSaveTarget': 'invalid_target',
      });
      expect(
        invalid.coverCompressionQuality,
        AppConstants.defaultCoverCompressionQuality,
      );
      expect(
        invalid.coverCompressionMaxDimension,
        AppConstants.defaultCoverCompressionMaxDimension,
      );
      expect(
        invalid.coverSidecarNaming,
        AppConstants.defaultCoverSidecarNaming,
      );
      expect(invalid.coverSaveTarget, AppConstants.defaultCoverSaveTarget);
    });

    test(
      'reads, serializes, and round-trips valid cover compression and sidecar values',
      () {
        final config = AppConfigs.fromJson({
          'coverCompressionQuality': 90,
          'coverCompressionMaxDimension': 600,
          'coverSidecarNaming': 'folder',
          'coverSaveTarget': 'both',
        });
        expect(config.coverCompressionQuality, 90);
        expect(config.coverCompressionMaxDimension, 600);
        expect(config.coverSidecarNaming, CoverSidecarNaming.folder);
        expect(config.coverSaveTarget, CoverSaveTarget.both);

        final json = config.toJson();
        expect(json['coverCompressionQuality'], 90);
        expect(json['coverCompressionMaxDimension'], 600);
        expect(json['coverSidecarNaming'], 'folder');
        expect(json['coverSaveTarget'], 'both');
        expect(AppConfigs.fromJson(json), config);
        expect(AppConfigs.fromJson(json).hashCode, config.hashCode);
        expect(
          config,
          isNot(
            AppConfigs.fromJson({...json, 'coverSidecarNaming': 'trackName'}),
          ),
        );
        expect(
          config,
          isNot(AppConfigs.fromJson({...json, 'coverSaveTarget': 'sidecar'})),
        );

        final unlimited = AppConfigs.fromJson({
          'coverCompressionQuality': '75',
          'coverCompressionMaxDimension': 0,
        });
        expect(unlimited.coverCompressionQuality, 75);
        expect(unlimited.coverCompressionMaxDimension, 0);
      },
    );

    test('persists metadataEnabledSources with fallback and deduplication', () {
      final missing = AppConfigs.fromJson({});
      expect(
        missing.metadataEnabledSources,
        AppConstants.defaultMetadataEnabledSources,
      );

      final invalid = AppConfigs.fromJson({
        'metadataEnabledSources': ['unknown_source'],
      });
      expect(
        invalid.metadataEnabledSources,
        AppConstants.defaultMetadataEnabledSources,
      );

      final custom = AppConfigs.fromJson({
        'metadataEnabledSources': ['deezer', 'itunes', 'deezer', 'invalid'],
      });
      expect(custom.metadataEnabledSources, [
        MetadataSourceId.deezer,
        MetadataSourceId.itunes,
      ]);
      final json = custom.toJson();
      expect(json['metadataEnabledSources'], ['deezer', 'itunes']);
      expect(AppConfigs.fromJson(json), custom);
      expect(AppConfigs.fromJson(json).hashCode, custom.hashCode);
      expect(
        custom,
        isNot(
          AppConfigs.fromJson({
            ...json,
            'metadataEnabledSources': ['itunes'],
          }),
        ),
      );
    });
  });
}
