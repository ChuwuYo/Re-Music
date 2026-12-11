import 'package:flutter/foundation.dart' show immutable;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/lyric_source_registry.dart';
import 'package:bragimint/services/lyrics/lyrics_source.dart';
import 'package:bragimint/services/metadata/deezer_metadata_source.dart';
import 'package:bragimint/services/metadata/itunes_metadata_source.dart';
import 'package:bragimint/services/metadata/lyric_backed_metadata_source.dart';
import 'package:bragimint/services/metadata/metadata_source.dart';
import 'package:bragimint/services/metadata/musicbrainz_metadata_source.dart';

/// Construction and default enablement for an online metadata provider.
@immutable
class MetadataSourceDescriptor {
  const MetadataSourceDescriptor({
    required this.id,
    required this.defaultEnabled,
    required this.scoreProfileSourceId,
    required this.create,
    required this.labelBuilder,
  });

  factory MetadataSourceDescriptor.lyricBacked({
    required MetadataSourceId id,
    required LyricSourceId lyricSourceId,
    required bool defaultEnabled,
    LyricsSource Function({http.Client? client, Duration timeout})?
    createLyricsSource,
  }) => MetadataSourceDescriptor(
    id: id,
    defaultEnabled: defaultEnabled,
    scoreProfileSourceId: lyricSourceId,
    create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
        LyricBackedMetadataSource(
          id: id,
          inner:
              (createLyricsSource ??
                      LyricSourceRegistry.descriptorOf(lyricSourceId).create)
                  .call(client: client, timeout: timeout),
        ),
    labelBuilder: (l10n) => LyricSourceRegistry.labelOf(lyricSourceId, l10n),
  );

  final MetadataSourceId id;
  final bool defaultEnabled;
  final LyricSourceId scoreProfileSourceId;
  final MetadataSource Function({http.Client? client, Duration timeout}) create;
  final String Function(AppLocalizations l10n) labelBuilder;
}

/// Ordered catalog of the metadata providers supported by the application.
class MetadataSourceRegistry {
  MetadataSourceRegistry._();

  /// Localized display names for metadata candidates and source filters.
  static final List<MetadataSourceDescriptor> descriptors =
      List<MetadataSourceDescriptor>.unmodifiable([
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.netease,
          lyricSourceId: LyricSourceId.netease,
          defaultEnabled: true,
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.qq,
          lyricSourceId: LyricSourceId.qq,
          defaultEnabled: true,
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.kugou,
          lyricSourceId: LyricSourceId.kugou,
          defaultEnabled: true,
          createLyricsSource:
              ({client, timeout = AppConstants.lyricRequestTimeout}) =>
                  KugouLyricsSource(
                    client: client,
                    timeout: timeout,
                    allowLyricFallback: false,
                  ),
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.kuwo,
          lyricSourceId: LyricSourceId.kuwo,
          defaultEnabled: false,
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.migu,
          lyricSourceId: LyricSourceId.migu,
          defaultEnabled: false,
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.qianqian,
          lyricSourceId: LyricSourceId.qianqian,
          defaultEnabled: false,
        ),
        MetadataSourceDescriptor.lyricBacked(
          id: MetadataSourceId.joox,
          lyricSourceId: LyricSourceId.joox,
          defaultEnabled: false,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.itunes,
          defaultEnabled: true,
          scoreProfileSourceId: LyricSourceId.lrclib,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              ItunesMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceItunes,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.deezer,
          defaultEnabled: false,
          scoreProfileSourceId: LyricSourceId.lrclib,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              DeezerMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceDeezer,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.musicbrainz,
          defaultEnabled: true,
          scoreProfileSourceId: LyricSourceId.amll,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              MusicBrainzMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceMusicBrainz,
        ),
      ]);

  static final Map<MetadataSourceId, MetadataSourceDescriptor> _byId = {
    for (final descriptor in descriptors) descriptor.id: descriptor,
  };

  static MetadataSourceDescriptor descriptorOf(MetadataSourceId id) =>
      _byId[id]!;

  static String labelOf(MetadataSourceId id, AppLocalizations l10n) =>
      descriptorOf(id).labelBuilder(l10n);

  static List<MetadataSourceId> get allIds =>
      List.unmodifiable(descriptors.map((descriptor) => descriptor.id));

  static Set<MetadataSourceId> get defaultEnabledIds => Set.unmodifiable(
    descriptors
        .where((descriptor) => descriptor.defaultEnabled)
        .map((descriptor) => descriptor.id),
  );

  static List<MetadataSource> createAll({
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
  }) => [
    for (final descriptor in descriptors)
      descriptor.create(client: client, timeout: timeout),
  ];
}
