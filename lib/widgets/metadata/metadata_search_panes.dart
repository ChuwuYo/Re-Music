import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/audio_file.dart';
import '../../providers/audio_provider.dart';
import '../../services/cover_image_service.dart';
import '../../services/metadata/metadata_source.dart';
import '../../services/metadata/metadata_source_registry.dart';

enum MetadataCoverLoadState { loading, loaded, unavailable, failed }

class MetadataSearchSourceChips extends StatelessWidget {
  const MetadataSearchSourceChips({
    super.key,
    required this.enabledSources,
    required this.loadingSources,
    required this.isDisabled,
    required this.onToggleSource,
  });

  final Set<MetadataSourceId> enabledSources;
  final Set<MetadataSourceId> loadingSources;
  final bool isDisabled;
  final ValueChanged<MetadataSourceId> onToggleSource;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final descriptor in MetadataSourceRegistry.descriptors)
            _buildSourceChip(descriptor, l10n),
        ],
      ),
    );
  }

  Widget _buildSourceChip(
    MetadataSourceDescriptor descriptor,
    AppLocalizations l10n,
  ) {
    final isSelected = enabledSources.contains(descriptor.id);
    final isLastSource = isSelected && enabledSources.length == 1;
    final isChipLoading = loadingSources.contains(descriptor.id);
    final disabled = isDisabled || isChipLoading;
    final chip = FilterChip(
      avatar: isChipLoading
          ? const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            )
          : null,
      label: Text(descriptor.labelBuilder(l10n)),
      selected: isSelected,
      onSelected: disabled ? null : (_) => onToggleSource(descriptor.id),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    if (!isLastSource) return chip;
    return Tooltip(message: l10n.metadataSearchSourceKeepOne, child: chip);
  }
}

class MetadataSearchResultsPane extends StatelessWidget {
  const MetadataSearchResultsPane({
    super.key,
    required this.candidates,
    required this.selected,
    required this.isAnyLoading,
    required this.allFailed,
    required this.isSaving,
    required this.onSelect,
  });

  final List<MetadataMatchResult> candidates;
  final MetadataMatchResult? selected;
  final bool isAnyLoading;
  final bool allFailed;
  final bool isSaving;
  final ValueChanged<MetadataMatchResult> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (isAnyLoading && candidates.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (candidates.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingMedium),
          child: Text(
            allFailed && !isAnyLoading
                ? AppLocalizations.of(context)!.metadataSearchAllFailed
                : AppLocalizations.of(context)!.metadataSearchEmpty,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: candidates.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final match = candidates[index];
        final candidate = match.candidate;
        final isSelected = selected == match;
        final l10n = AppLocalizations.of(context)!;
        final provider = context.read<AudioProvider>();
        final durationMs = candidate.durationMs ?? 0;
        final duration = durationMs > 0
            ? '${(durationMs ~/ 60000).toString().padLeft(2, '0')}:${((durationMs % 60000) ~/ 1000).toString().padLeft(2, '0')}'
            : null;
        return ListTile(
          dense: true,
          selected: isSelected,
          selectedColor: scheme.primary,
          title: Text(
            candidate.title,
            style: isSelected
                ? const TextStyle(fontWeight: FontWeight.w600)
                : null,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              provider.formatCandidateTrackArtist(candidate.artists),
              if (candidate.album.trim().isNotEmpty) candidate.album,
              MetadataSourceRegistry.labelOf(candidate.sourceId, l10n),
              ?duration,
              '${(match.score * 100).round()}%',
            ].where((part) => part.isNotEmpty).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: isSaving ? null : () => onSelect(match),
        );
      },
    );
  }
}

class MetadataSearchPreviewPane extends StatelessWidget {
  const MetadataSearchPreviewPane({
    super.key,
    required this.file,
    required this.selected,
    required this.cover,
    required this.coverState,
    required this.coverSaveTarget,
    required this.isSaving,
    required this.userUncheckedCover,
    required this.effectiveApplyTitle,
    required this.effectiveApplyArtist,
    required this.effectiveApplyAlbum,
    required this.onRetryCover,
    required this.onToggleCover,
    required this.onCoverSaveTargetChanged,
    required this.onToggleTitle,
    required this.onToggleArtist,
    required this.onToggleAlbum,
  });

  final AudioFile file;
  final MetadataMatchResult? selected;
  final CoverImageData? cover;
  final MetadataCoverLoadState coverState;
  final CoverSaveTarget coverSaveTarget;
  final bool isSaving;
  final bool userUncheckedCover;
  final bool effectiveApplyTitle;
  final bool effectiveApplyArtist;
  final bool effectiveApplyAlbum;
  final VoidCallback onRetryCover;
  final ValueChanged<bool?> onToggleCover;
  final ValueChanged<CoverSaveTarget> onCoverSaveTargetChanged;
  final ValueChanged<bool> onToggleTitle;
  final ValueChanged<bool> onToggleArtist;
  final ValueChanged<bool> onToggleAlbum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (selected == null) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.metadataSearchPreviewPlaceholder,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCoverCard(context),
          const SizedBox(height: AppConstants.spacingMedium),
          _buildFieldDiff(context),
          const SizedBox(height: AppConstants.spacingSmall),
          Text(
            AppLocalizations.of(context)!.metadataSearchPreservedNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverCard(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final currentCover = cover;
    final canSelectCover =
        coverState == MetadataCoverLoadState.loading || currentCover != null;
    final isCoverChecked = canSelectCover && !userUncheckedCover;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingSmall),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
              child: Container(
                width: 96,
                height: 96,
                color: scheme.surfaceContainerHighest,
                child: currentCover != null
                    ? Image.memory(
                        currentCover.bytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _coverPlaceholder(context),
                      )
                    : coverState == MetadataCoverLoadState.loading
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _coverPlaceholder(context),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (coverState == MetadataCoverLoadState.loading)
                    Text(l10n.metadataSearchCoverLoading)
                  else if (currentCover != null)
                    Text(
                      '${currentCover.formatLabel} · ${currentCover.dimensionsLabel ?? l10n.coverDimensionsUnknown} · ${CoverImageService.formatByteSize(currentCover.sizeBytes)}',
                      style: theme.textTheme.bodySmall,
                    )
                  else ...[
                    Text(
                      coverState == MetadataCoverLoadState.failed
                          ? l10n.metadataSearchCoverLoadFailed
                          : l10n.metadataSearchCoverUnavailable,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (coverState == MetadataCoverLoadState.failed)
                      TextButton(
                        onPressed: isSaving ? null : onRetryCover,
                        child: Text(l10n.metadataSearchCoverRetry),
                      ),
                  ],
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value: isCoverChecked,
                    onChanged: !canSelectCover || isSaving
                        ? null
                        : onToggleCover,
                    title: Text(l10n.metadataSearchApplyCover),
                  ),
                  if (isCoverChecked) ...[
                    const SizedBox(height: AppConstants.spacingExtraSmall),
                    Wrap(
                      spacing: AppConstants.spacingExtraSmall,
                      runSpacing: AppConstants.spacingExtraSmall,
                      children: [
                        for (final target in CoverSaveTarget.values)
                          ChoiceChip(
                            label: Text(_coverSaveTargetLabel(target, l10n)),
                            selected: coverSaveTarget == target,
                            onSelected: isSaving
                                ? null
                                : (_) => onCoverSaveTargetChanged(target),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                      ],
                    ),
                    if (coverSaveTarget != CoverSaveTarget.embedded)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppConstants.spacingTiny,
                        ),
                        child: Text(
                          l10n.coverSidecarEmptySubtitle(
                            context
                                .read<AudioProvider>()
                                .previewSidecarCoverTarget(
                                  file,
                                  cover: currentCover,
                                )
                                .fileName,
                          ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _coverSaveTargetLabel(CoverSaveTarget target, AppLocalizations l10n) {
    return switch (target) {
      CoverSaveTarget.embedded => l10n.coverSaveTargetEmbedded,
      CoverSaveTarget.sidecar => l10n.coverSaveTargetSidecar,
      CoverSaveTarget.both => l10n.coverSaveTargetBoth,
    };
  }

  Widget _coverPlaceholder(BuildContext context) {
    return Icon(
      coverState == MetadataCoverLoadState.failed
          ? Icons.broken_image_outlined
          : Icons.music_note_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }

  Widget _buildFieldDiff(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    final candidate = selected!.candidate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.metadataSearchFieldsTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        _buildFieldRow(
          context,
          label: l10n.metadataTitle,
          currentValue: file.title,
          candidateValue: candidate.title,
          value: effectiveApplyTitle,
          onChanged: onToggleTitle,
        ),
        _buildFieldRow(
          context,
          label: l10n.metadataTrackArtist,
          currentValue: provider.formatCandidateTrackArtist(
            file.trackArtistParts,
          ),
          candidateValue: provider.formatCandidateTrackArtist(
            candidate.artists,
          ),
          value: effectiveApplyArtist,
          onChanged: onToggleArtist,
        ),
        _buildFieldRow(
          context,
          label: l10n.metadataAlbum,
          currentValue: file.album,
          candidateValue: candidate.album,
          value: effectiveApplyAlbum,
          onChanged: onToggleAlbum,
        ),
      ],
    );
  }

  Widget _buildFieldRow(
    BuildContext context, {
    required String label,
    required String currentValue,
    required String candidateValue,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hasCandidate = candidateValue.trim().isNotEmpty;
    return InkWell(
      onTap: hasCandidate && !isSaving ? () => onChanged(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: hasCandidate && value,
              onChanged: hasCandidate && !isSaving
                  ? (checked) => onChanged(checked ?? false)
                  : null,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  Text(
                    '${currentValue.trim().isEmpty ? l10n.metadataSearchFieldEmpty : currentValue} → ${hasCandidate ? candidateValue : l10n.metadataSearchFieldEmpty}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
