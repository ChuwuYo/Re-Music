import 'package:flutter_test/flutter_test.dart';

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/app_configs.dart';

void main() {
  test(
    'missing and invalid json fields fall back to AppConfigs.defaults()',
    () {
      final defaults = AppConfigs.defaults();
      expect(AppConfigs.fromJson({}), defaults);
      final parsed = AppConfigs.fromJson({
        'locale': 123,
        'ffmpegPath': '   ',
        'ffprobePath': 123,
        'fontFamily': AppConstants.defaultFontFamily,
        'themeHue': 'invalid',
        'themeMode': 'neon',
        'sortCriteria': 'invalid',
        'sortAscending': 'not_bool',
        'pattern': 123,
        'filter': 'unknown_filter',
        'singleFileAddMode': 'merge',
        'directoryAddMode': 42,
        'sidebarExpanded': 'not_bool',
        'transcodeOutputFormat': 'invalid',
        'transcodeLosslessPreset': 'invalid',
        'transcodeMp3BitRateKbps': 'invalid',
        'allowFormatOnlyConversion': 'not_bool',
        'enableTranscodeDither': 'not_bool',
        'transcodeOutputDirectory': 123,
        'transcodeConcurrency': 'invalid',
        'transcodeSortCriteria': 'invalid',
        'transcodeSortAscending': 'not_bool',
        'transcodeFilter': 'invalid',
        'transcodeOutputMode': 'outputDirectory',
        'allowedArtistSeparators': ['invalid', '/'],
        'artistSeparator': 123,
        'artistSplitDelimiters': 'not_list',
        'maxArtistsInFileName': -5,
        'artistOverflowSuffix': '/',
        'coverCompressionQuality': 42,
        'coverCompressionMaxDimension': -100,
        'coverSidecarNaming': 'invalid_name',
        'coverSaveTarget': 'invalid_target',
        'metadataEnabledSources': ['unknown_source'],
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
      expect(parsed.toJson(), defaults.toJson());
      expect(parsed, defaults);
      expect(AppConfigs.fromJson({'fontFamily': 42}).fontFamily, isNull);
      expect(AppConfigs.fromJson({'fontFamily': '   '}).fontFamily, isNull);
      expect(
        AppConfigs.fromJson({
          'allowedArtistSeparators': <String>[],
        }).allowedArtistSeparators,
        AppConstants.defaultAllowedArtistSeparators,
      );
    },
  );

  test(
    'full non-default config round-trips through json with equality and hashCode',
    () {
      final input = {
        'locale': 'zh',
        'themeMode': 'dark',
        'themeHue': 250,
        'fontFamily': '  Segoe UI ',
        'sortCriteria': 'artist',
        'sortAscending': false,
        'pattern': '{title}',
        'filter': 'valid',
        'allowedArtistSeparators': [';', '、'],
        'artistSplitDelimiters': ['/', 'feat.', ' & ', '+'],
        'maxArtistsInFileName': 3,
        'artistOverflowSuffix': '等',
        'coverCompressionQuality': 90,
        'coverCompressionMaxDimension': 600,
        'coverSidecarNaming': 'folder',
        'coverSaveTarget': 'both',
        'metadataEnabledSources': ['deezer', 'itunes', 'deezer', 'invalid'],
        'singleFileAddMode': 'replace',
        'directoryAddMode': 'append',
        'sidebarExpanded': false,
        'transcodeOutputFormat': 'mp3',
        'transcodeLosslessPreset': 'studio24',
        'transcodeMp3BitRateKbps': 256,
        'allowFormatOnlyConversion': true,
        'enableTranscodeDither': true,
        'transcodeOutputMode': 'outputDirectory',
        'transcodeOutputDirectory': 'E:/Music/Out',
        'ffmpegPath': '  C:/tools/ffmpeg.exe  ',
        'ffprobePath': '   ',
        'transcodeConcurrency': 99,
        'transcodeSortCriteria': 'format',
        'transcodeSortAscending': false,
        'transcodeFilter': 'ready',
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
      };
      final config = AppConfigs.fromJson(input);
      expect(config.fontFamily, 'Segoe UI');
      expect(config.ffmpegPath, 'C:/tools/ffmpeg.exe');
      expect(config.ffprobePath, isNull);
      expect(config.artistSeparator, ';');
      expect(config.metadataEnabledSources, [
        MetadataSourceId.deezer,
        MetadataSourceId.itunes,
      ]);
      expect(config.transcodeOutputMode, TranscodeOutputMode.outputDirectory);
      expect(config.transcodeConcurrency, AppConstants.transcodeConcurrencyMax);
      expect(config.lyricSidecarDirectory, 'D:/Lyrics');
      expect(config.lyricTrackOrder, [
        LyricTrackType.original,
        LyricTrackType.translation,
        LyricTrackType.romanization,
      ]);
      expect(config.lyricEnabledSources, [
        LyricSourceId.qq,
        LyricSourceId.netease,
      ]);

      final json = config.toJson();
      expect(json.containsKey('seedColor'), isFalse);
      expect(json['artistSeparator'], ';');
      expect(json['metadataEnabledSources'], ['deezer', 'itunes']);
      expect(json['lyricTrackOrder'], [
        'original',
        'translation',
        'romanization',
      ]);
      expect(json['lyricEnabledSources'], ['qq', 'netease']);

      final restored = AppConfigs.fromJson(json);
      expect(restored, config);
      expect(restored.hashCode, config.hashCode);

      expect(
        config,
        isNot(
          AppConfigs.fromJson({...json, 'ffmpegPath': 'D:/tools/ffmpeg.exe'}),
        ),
      );
      expect(
        config,
        isNot(AppConfigs.fromJson({...json, 'fontFamily': 'Arial'})),
      );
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
      expect(
        config,
        isNot(
          AppConfigs.fromJson({
            ...json,
            'metadataEnabledSources': ['itunes'],
          }),
        ),
      );
    },
  );

  test(
    'legacy migrations, clamping, string ints, and explicit empty lists',
    () {
      expect(AppConfigs.fromJson({'seedColor': 'purple'}).themeHue, 285);
      expect(
        AppConfigs.fromJson({'themeHue': 999}).themeHue,
        AppConstants.themeHueMax,
      );
      expect(
        AppConfigs.fromJson({'themeHue': -10}).themeHue,
        AppConstants.themeHueMin,
      );

      final legacySep = AppConfigs.fromJson({'artistSeparator': '·'});
      expect(legacySep.allowedArtistSeparators, ['·']);
      expect(legacySep.artistSeparator, '·');

      expect(
        AppConfigs.fromJson({
          'artistSplitDelimiters': <String>[],
        }).artistSplitDelimiters,
        isEmpty,
      );
      expect(
        AppConfigs.fromJson({
          'artistSplitDelimiters': ['', '   ', 'a\nb', '/', '/', '、'],
        }).artistSplitDelimiters,
        ['/', '、'],
      );

      final unlimited = AppConfigs.fromJson({
        'maxArtistsInFileName': 0,
        'artistOverflowSuffix': '',
        'coverCompressionQuality': '75',
        'coverCompressionMaxDimension': 0,
      });
      expect(unlimited.maxArtistsInFileName, 0);
      expect(unlimited.artistOverflowSuffix, '');
      expect(unlimited.coverCompressionQuality, 75);
      expect(unlimited.coverCompressionMaxDimension, 0);

      final allSources = AppConfigs.fromJson({
        'lyricEnabledSources': [for (final s in LyricSourceId.values) s.name],
      });
      expect(allSources.lyricEnabledSources, LyricSourceId.values);
      expect(AppConfigs.fromJson(allSources.toJson()), allSources);
      expect(
        AppConfigs.fromJson({
          'lyricEnabledSources': ['kuwo'],
        }).lyricEnabledSources,
        [LyricSourceId.kuwo],
      );

      final rawSchemaInput = <String, dynamic>{'themeHue': 210};
      expect(
        AppConfigs.migrateJson(rawSchemaInput)['schemaVersion'],
        AppConfigs.currentSchemaVersion,
      );
      expect(rawSchemaInput.containsKey('schemaVersion'), isFalse);
      for (final invalid in [-1, 'bad', 0.5, double.nan, double.infinity]) {
        expect(
          AppConfigs.migrateJson({'schemaVersion': invalid})['schemaVersion'],
          AppConfigs.currentSchemaVersion,
        );
      }
      expect(AppConfigs.migrateJson({'schemaVersion': 2})['schemaVersion'], 2);
      expect(AppConfigs.fromJson({'schemaVersion': 2}).schemaVersion, 2);
      expect(
        AppConfigs.fromJson({'schemaVersion': 0.5}).schemaVersion,
        AppConfigs.currentSchemaVersion,
      );
      expect(
        AppConfigs.fromJson({'themeHue': double.infinity}).themeHue,
        AppConstants.defaultThemeHue,
      );
    },
  );
}
