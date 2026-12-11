import 'package:flutter/foundation.dart' show immutable;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/services/lyrics/amll_ttml_db_source.dart';
import 'package:bragimint/services/lyrics/joox_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kuwo_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lrclib_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/lyrics/migu_lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qianqian_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';

@immutable
class LyricSourceDescriptor {
  const LyricSourceDescriptor({
    required this.id,
    required this.defaultEnabled,
    required this.supportsVerbatim,
    required this.supportsTranslation,
    required this.healthCheckQuery,
    required this.create,
    required this.labelBuilder,
  });

  final LyricSourceId id;
  final bool defaultEnabled;
  final bool supportsVerbatim;
  final bool supportsTranslation;
  final LyricSearchQuery healthCheckQuery;
  final LyricsSource Function({http.Client? client, Duration timeout}) create;
  final String Function(AppLocalizations l10n) labelBuilder;
}

class LyricSourceRegistry {
  LyricSourceRegistry._();

  static const chineseQuery = LyricSearchQuery(title: '稻香', artists: ['周杰伦']);
  static const internationalQuery = LyricSearchQuery(
    title: 'Hello',
    artists: ['Adele'],
  );

  static final List<LyricSourceDescriptor> descriptors = List.unmodifiable([
    LyricSourceDescriptor(
      id: LyricSourceId.netease,
      defaultEnabled: true,
      supportsVerbatim: true,
      supportsTranslation: true,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          NeteaseLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceNetease,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.qq,
      defaultEnabled: true,
      supportsVerbatim: true,
      supportsTranslation: true,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          QqMusicLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceQq,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.kugou,
      defaultEnabled: true,
      supportsVerbatim: true,
      supportsTranslation: true,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          KugouLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceKugou,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.kuwo,
      defaultEnabled: true,
      supportsVerbatim: true,
      supportsTranslation: true,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          KuwoLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceKuwo,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.migu,
      defaultEnabled: false,
      supportsVerbatim: false,
      supportsTranslation: false,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          MiguLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceMigu,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.qianqian,
      defaultEnabled: false,
      supportsVerbatim: false,
      supportsTranslation: false,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          QianqianLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceQianqian,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.joox,
      defaultEnabled: false,
      supportsVerbatim: false,
      supportsTranslation: false,
      healthCheckQuery: chineseQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          JooxLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceJoox,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.amll,
      defaultEnabled: true,
      supportsVerbatim: true,
      supportsTranslation: true,
      healthCheckQuery: internationalQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          AmllTtmlDbSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceAmll,
    ),
    LyricSourceDescriptor(
      id: LyricSourceId.lrclib,
      defaultEnabled: true,
      supportsVerbatim: false,
      supportsTranslation: false,
      healthCheckQuery: internationalQuery,
      create: ({client, timeout = AppConstants.lyricRequestTimeout}) =>
          LrclibLyricsSource(client: client, timeout: timeout),
      labelBuilder: (l10n) => l10n.lyricsSourceLrclib,
    ),
  ]);

  static final Map<LyricSourceId, LyricSourceDescriptor> _byId = {
    for (final descriptor in descriptors) descriptor.id: descriptor,
  };

  static LyricSourceDescriptor descriptorOf(LyricSourceId id) => _byId[id]!;

  static String labelOf(LyricSourceId id, AppLocalizations l10n) =>
      descriptorOf(id).labelBuilder(l10n);

  static List<LyricSourceId> get allIds =>
      List.unmodifiable(descriptors.map((descriptor) => descriptor.id));

  static List<LyricSourceId> get defaultEnabledIds => List.unmodifiable(
    descriptors
        .where((descriptor) => descriptor.defaultEnabled)
        .map((descriptor) => descriptor.id),
  );

  static LyricsSource create(
    LyricSourceId id, {
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) => descriptorOf(id).create(client: client, timeout: timeout);

  static List<LyricsSource> createAll({
    http.Client? client,
    Duration timeout = AppConstants.lyricRequestTimeout,
  }) => [
    for (final descriptor in descriptors)
      descriptor.create(client: client, timeout: timeout),
  ];
}
