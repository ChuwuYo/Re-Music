import 'package:flutter/material.dart';
import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../common/section_header.dart';
import 'overflow_text_field.dart';

/// Left-column primary metadata form section.
class MetadataPrimarySection extends StatelessWidget {
  final TextEditingController trackArtistController;
  final TextEditingController albumArtistController;
  final TextEditingController albumController;
  final TextEditingController trackNumberController;
  final TextEditingController trackTotalController;
  final TextEditingController yearController;
  final TextEditingController genreController;
  final bool enabled;

  const MetadataPrimarySection({
    super.key,
    required this.trackArtistController,
    required this.albumArtistController,
    required this.albumController,
    required this.trackNumberController,
    required this.trackTotalController,
    required this.yearController,
    required this.genreController,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.album_outlined,
          color: Theme.of(context).colorScheme.primary,
          title: l10n.metadataPrimaryTitle,
          subtitle: l10n.metadataPrimarySubtitle,
        ),
        OverflowTextField(
          enabled: enabled,
          controller: trackArtistController,
          label: l10n.metadataTrackArtist,
          maxLines: 2,
          enablePopout: true,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        OverflowTextField(
          enabled: enabled,
          controller: albumArtistController,
          label: l10n.metadataAlbumArtist,
          maxLines: 2,
          enablePopout: true,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        OverflowTextField(
          enabled: enabled,
          controller: albumController,
          label: l10n.metadataAlbum,
          maxLines: 2,
          enablePopout: true,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Row(
          children: [
            Expanded(
              child: OverflowTextField(
                enabled: enabled,
                controller: trackNumberController,
                label: l10n.metadataTrackNumber,
                keyboardType: TextInputType.number,
                isNumeric: true,
                maxLength: 4,
              ),
            ),
            const SizedBox(width: AppConstants.spacingMediumSmall),
            Expanded(
              child: OverflowTextField(
                enabled: enabled,
                controller: trackTotalController,
                label: l10n.metadataTrackTotal,
                keyboardType: TextInputType.number,
                isNumeric: true,
                maxLength: 4,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Row(
          children: [
            Expanded(
              child: OverflowTextField(
                enabled: enabled,
                controller: yearController,
                label: l10n.metadataYear,
                keyboardType: TextInputType.number,
                isNumeric: true,
                maxLength: 4,
              ),
            ),
            const SizedBox(width: AppConstants.spacingMediumSmall),
            Expanded(
              child: OverflowTextField(
                enabled: enabled,
                controller: genreController,
                label: l10n.metadataGenre,
                enablePopout: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
