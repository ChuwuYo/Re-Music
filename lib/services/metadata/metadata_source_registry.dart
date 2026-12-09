import 'package:flutter/foundation.dart' show immutable;
import 'package:http/http.dart' as http;
import 'package:bragimint/constants.dart';
import 'package:bragimint/l10n/app_localizations.dart';
import 'package:bragimint/services/lyrics/kugou_lyrics_source.dart';
import 'package:bragimint/services/lyrics/kuwo_lyrics_source.dart';
import 'package:bragimint/services/lyrics/netease_lyrics_source.dart';
import 'package:bragimint/services/lyrics/qq_music_lyrics_source.dart';
import 'package:bragimint/services/metadata/deezer_metadata_source.dart';
import 'package:bragimint/services/metadata/gdstudio_metadata_source.dart';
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
    required this.create,
    required this.labelBuilder,
  });

  final MetadataSourceId id;
  final bool defaultEnabled;
  final MetadataSource Function({http.Client? client, Duration timeout}) create;
  final String Function(AppLocalizations l10n) labelBuilder;
}

/// Ordered catalog of the metadata providers supported by the application.
class MetadataSourceRegistry {
  MetadataSourceRegistry._();

  /// Localized display names for metadata candidates and source filters.
  static final List<MetadataSourceDescriptor> descriptors =
      List<MetadataSourceDescriptor>.unmodifiable([
        MetadataSourceDescriptor(
          id: MetadataSourceId.netease,
          defaultEnabled: true,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              LyricBackedMetadataSource(
                id: MetadataSourceId.netease,
                inner: NeteaseLyricsSource(client: client, timeout: timeout),
              ),
          labelBuilder: (l10n) => l10n.lyricsSourceNetease,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.qq,
          defaultEnabled: true,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              LyricBackedMetadataSource(
                id: MetadataSourceId.qq,
                inner: QqMusicLyricsSource(client: client, timeout: timeout),
              ),
          labelBuilder: (l10n) => l10n.lyricsSourceQq,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.kugou,
          defaultEnabled: true,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              LyricBackedMetadataSource(
                id: MetadataSourceId.kugou,
                inner: KugouLyricsSource(
                  client: client,
                  timeout: timeout,
                  allowLyricFallback: false,
                ),
              ),
          labelBuilder: (l10n) => l10n.lyricsSourceKugou,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.kuwo,
          defaultEnabled: false,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              LyricBackedMetadataSource(
                id: MetadataSourceId.kuwo,
                inner: KuwoLyricsSource(client: client, timeout: timeout),
              ),
          labelBuilder: (l10n) => l10n.lyricsSourceKuwo,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.itunes,
          defaultEnabled: true,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              ItunesMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceItunes,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.deezer,
          defaultEnabled: false,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              DeezerMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceDeezer,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.musicbrainz,
          defaultEnabled: true,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              MusicBrainzMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceMusicBrainz,
        ),
        MetadataSourceDescriptor(
          id: MetadataSourceId.gdstudio,
          defaultEnabled: false,
          create: ({client, timeout = AppConstants.metadataRequestTimeout}) =>
              GdStudioMetadataSource(client: client, timeout: timeout),
          labelBuilder: (l10n) => l10n.metadataSourceGdStudio,
        ),
      ]);

  static final Map<MetadataSourceId, MetadataSourceDescriptor> _byId = {
    for (final descriptor in descriptors) descriptor.id: descriptor,
  };

  static MetadataSourceDescriptor descriptorOf(MetadataSourceId id) =>
      _byId[id]!;

  static String labelOf(MetadataSourceId id, AppLocalizations l10n) =>
      descriptorOf(id).labelBuilder(l10n);

  static List<MetadataSource> createAll({
    http.Client? client,
    Duration timeout = AppConstants.metadataRequestTimeout,
  }) => [
    for (final descriptor in descriptors)
      descriptor.create(client: client, timeout: timeout),
  ];
}
