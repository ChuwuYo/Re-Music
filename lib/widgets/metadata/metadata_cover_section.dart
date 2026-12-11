import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../services/cover_image_service.dart';
import '../common/selectable_card.dart';

enum CoverCarrier { embedded, sidecar }

enum CoverDraftState { original, replaced, compressed, pendingRemoval }

/// Cover art preview and single-track actions (replace, progressive compress,
/// export, remove, and cross-carrier sync) for both embedded and sidecar covers.
class MetadataCoverSection extends StatelessWidget {
  final CoverCarrier activeCarrier;
  final ValueChanged<CoverCarrier> onCarrierChanged;
  final bool embeddedHasCover;
  final bool sidecarHasCover;
  final String? sidecarFileName;
  final String sidecarTargetFileName;
  final bool isSidecarFolderShared;
  final CoverImageData? cover;
  final bool isLoading;
  final bool isBusy;
  final bool isCompressing;
  final bool isCompressionExpanded;
  final bool hasPendingChanges;
  final CoverDraftState draftState;
  final CoverCompressionResult? lastCompressionResult;
  final int compressionQuality;
  final int compressionMaxDimension;
  final ValueChanged<int> onQualityChanged;
  final ValueChanged<int> onMaxDimensionChanged;
  final VoidCallback onToggleCompression;
  final VoidCallback onReplace;
  final VoidCallback onExport;
  final VoidCallback onCompress;
  final VoidCallback onRemove;
  final VoidCallback onRestore;
  final VoidCallback? onCopyFromOtherCarrier;

  const MetadataCoverSection({
    super.key,
    required this.activeCarrier,
    required this.onCarrierChanged,
    required this.embeddedHasCover,
    required this.sidecarHasCover,
    required this.sidecarFileName,
    required this.sidecarTargetFileName,
    required this.isSidecarFolderShared,
    required this.cover,
    required this.isLoading,
    required this.isBusy,
    required this.isCompressing,
    required this.isCompressionExpanded,
    required this.hasPendingChanges,
    required this.draftState,
    required this.lastCompressionResult,
    required this.compressionQuality,
    required this.compressionMaxDimension,
    required this.onQualityChanged,
    required this.onMaxDimensionChanged,
    required this.onToggleCompression,
    required this.onReplace,
    required this.onExport,
    required this.onCompress,
    required this.onRemove,
    required this.onRestore,
    this.onCopyFromOtherCarrier,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPreviewBox(context),
              const SizedBox(width: AppConstants.spacingLarge),
              Expanded(child: _buildDetailsColumn(context)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: _buildPreviewBox(context)),
            const SizedBox(height: AppConstants.spacingMedium),
            _buildDetailsColumn(context),
          ],
        );
      },
    );
  }

  Widget _buildPreviewBox(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isSidecar = activeCarrier == CoverCarrier.sidecar;

    Widget content;
    if (isLoading) {
      content = Column(
        key: const ValueKey('cover_loading'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: AppConstants.spacingMediumSmall),
          Text(
            l10n.coverLoading,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    } else if (cover == null) {
      content = Padding(
        key: ValueKey('cover_empty_${activeCarrier.name}'),
        padding: const EdgeInsets.all(AppConstants.spacingMedium),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 44,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(height: AppConstants.spacingSmall),
            Text(
              isSidecar ? l10n.coverSidecarEmptyTitle : l10n.coverEmptyTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppConstants.spacingExtraSmall),
            Text(
              isSidecar
                  ? l10n.coverSidecarEmptySubtitle(sidecarTargetFileName)
                  : l10n.coverEmptySubtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    } else {
      content = ClipRRect(
        key: ValueKey(
          'cover_image_${activeCarrier.name}_${identityHashCode(cover!.bytes)}',
        ),
        borderRadius: BorderRadius.circular(
          AppConstants.borderRadiusMedium - 1,
        ),
        child: Image.memory(
          cover!.bytes,
          width: AppConstants.coverPreviewSize,
          height: AppConstants.coverPreviewSize,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: scheme.error,
            ),
          ),
        ),
      );
    }

    return Container(
      width: AppConstants.coverPreviewSize,
      height: AppConstants.coverPreviewSize,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : AppConstants.settingsTabTransitionDuration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: content,
      ),
    );
  }

  Widget _buildDetailsColumn(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canActOnCover = !isBusy && !isLoading && cover != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final showCompressionPanel = isCompressionExpanded && cover != null;
    final isSidecar = activeCarrier == CoverCarrier.sidecar;
    final displaySidecarName = sidecarFileName ?? sidecarTargetFileName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Carrier switcher: Embedded Cover | External Cover
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingExtraSmall,
          children: [
            _buildCarrierOption(
              context,
              carrier: CoverCarrier.embedded,
              icon: Icons.album_outlined,
              title: l10n.coverCarrierEmbedded,
              subtitle: embeddedHasCover
                  ? l10n.coverCarrierStatusPresent
                  : l10n.coverCarrierStatusMissing,
            ),
            _buildCarrierOption(
              context,
              carrier: CoverCarrier.sidecar,
              icon: Icons.folder_outlined,
              title: l10n.coverCarrierSidecar,
              subtitle: sidecarHasCover
                  ? (sidecarFileName ?? sidecarTargetFileName)
                  : l10n.coverCarrierStatusMissing,
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),

        // Status pill + optional undo
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: AppConstants.spacingSmall,
            runSpacing: AppConstants.spacingExtraSmall,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildStatusBadge(context),
              if (hasPendingChanges)
                TextButton.icon(
                  onPressed: isBusy ? null : onRestore,
                  icon: const Icon(
                    Icons.undo,
                    size: AppConstants.iconSizeSmall,
                  ),
                  label: Text(l10n.coverActionRestore),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppConstants.spacingSmall),

        // Folder-shared sidecar warning notice
        if (isSidecar && isSidecarFolderShared) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMediumSmall,
              vertical: AppConstants.spacingSmall,
            ),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
              border: Border.all(
                color: scheme.tertiary.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: AppConstants.iconSizeSmall,
                  color: scheme.tertiary,
                ),
                const SizedBox(width: AppConstants.spacingSmall),
                Expanded(
                  child: Text(
                    l10n.coverSidecarSharedWarning(displaySidecarName),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spacingSmall),
        ],

        // Cover technical info card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppConstants.spacingMediumSmall),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(
              AppConstants.borderRadiusMedium,
            ),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Wrap(
            spacing: AppConstants.spacingLarge,
            runSpacing: AppConstants.spacingSmall,
            children: [
              _InfoMetric(
                label: l10n.coverInfoFormat,
                value: cover?.formatLabel ?? '—',
              ),
              _InfoMetric(
                label: l10n.coverInfoDimensions,
                value: cover == null
                    ? '—'
                    : (cover!.dimensionsLabel != null
                          ? '${cover!.dimensionsLabel} px'
                          : l10n.coverDimensionsUnknown),
              ),
              _InfoMetric(
                label: l10n.coverInfoSize,
                value: cover == null
                    ? '—'
                    : CoverImageService.formatByteSize(cover!.sizeBytes),
              ),
            ],
          ),
        ),

        // Compression comparison banner
        if (lastCompressionResult != null &&
            draftState == CoverDraftState.compressed &&
            cover != null) ...[
          const SizedBox(height: AppConstants.spacingSmall),
          _buildCompressionBanner(context, lastCompressionResult!, cover!),
        ],

        const SizedBox(height: AppConstants.spacingMedium),

        // Core actions: Replace, Compress (toggles options), Export, Remove,
        // plus contextual cross-carrier sync.
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: [
            FilledButton.tonalIcon(
              onPressed: (!isBusy && !isLoading) ? onReplace : null,
              icon: const Icon(
                Icons.image_outlined,
                size: AppConstants.iconSizeMedium,
              ),
              label: Text(l10n.coverActionReplace),
            ),
            if (showCompressionPanel)
              FilledButton.tonalIcon(
                onPressed: canActOnCover ? onToggleCompression : null,
                icon: const Icon(
                  Icons.compress,
                  size: AppConstants.iconSizeMedium,
                ),
                label: Text(l10n.coverActionCompress),
              )
            else
              OutlinedButton.icon(
                onPressed: canActOnCover ? onToggleCompression : null,
                icon: const Icon(
                  Icons.compress,
                  size: AppConstants.iconSizeMedium,
                ),
                label: Text(l10n.coverActionCompress),
              ),
            OutlinedButton.icon(
              onPressed: canActOnCover ? onExport : null,
              icon: const Icon(
                Icons.download_outlined,
                size: AppConstants.iconSizeMedium,
              ),
              label: Text(l10n.coverActionExport),
            ),
            OutlinedButton.icon(
              onPressed: canActOnCover ? onRemove : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: canActOnCover
                    ? BorderSide(color: scheme.error.withValues(alpha: 0.5))
                    : null,
              ),
              icon: const Icon(
                Icons.delete_outline,
                size: AppConstants.iconSizeMedium,
              ),
              label: Text(l10n.coverActionRemove),
            ),
            if (onCopyFromOtherCarrier != null && !isLoading)
              OutlinedButton.icon(
                onPressed: isBusy ? null : onCopyFromOtherCarrier,
                icon: Icon(
                  isSidecar ? Icons.file_copy_outlined : Icons.move_to_inbox,
                  size: AppConstants.iconSizeMedium,
                ),
                label: Text(
                  isSidecar
                      ? l10n.coverActionSyncToSidecar
                      : l10n.coverActionEmbedFromSidecar,
                ),
              ),
          ],
        ),

        // Progressive compression panel: only expanded when user taps Compress.
        AnimatedSize(
          duration: disableAnimations
              ? Duration.zero
              : AppConstants.settingsTabTransitionDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showCompressionPanel
              ? _buildCompressionPanel(context)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildCarrierOption(
    BuildContext context, {
    required CoverCarrier carrier,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSelected = activeCarrier == carrier;
    return SelectableCard(
      isSelected: isSelected,
      isActive: isSelected,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMediumSmall,
        vertical: AppConstants.spacingSmall,
      ),
      onTap: isBusy ? null : () => onCarrierChanged(carrier),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.coverCarrierOptionMaxWidth,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: AppConstants.iconSizeSmall,
              color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: isSelected ? scheme.primary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingExtraSmall),
            Flexible(
              child: Text(
                '· $subtitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isSelected
                      ? scheme.primary.withValues(alpha: 0.85)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompressionPanel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingMedium),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppConstants.spacingMediumSmall),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: IgnorePointer(
          ignoring: isBusy,
          child: AnimatedOpacity(
            opacity: isBusy ? 0.55 : 1.0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppConstants.fastAnimationDuration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.coverCompressionQuality,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: AppConstants.spacingExtraSmall),
                Wrap(
                  spacing: AppConstants.spacingSmall,
                  runSpacing: AppConstants.spacingExtraSmall,
                  children: AppConstants.coverCompressionQualityOptions.map((
                    value,
                  ) {
                    final isSelected = compressionQuality == value;
                    return SelectableCard(
                      isSelected: isSelected,
                      isActive: isSelected,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.spacingMediumSmall,
                        vertical: AppConstants.spacingExtraSmall,
                      ),
                      onTap: isBusy ? null : () => onQualityChanged(value),
                      child: Text(
                        '$value%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isSelected ? scheme.primary : scheme.onSurface,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppConstants.spacingSmall),
                Text(
                  l10n.coverCompressionMaxDimension,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: AppConstants.spacingExtraSmall),
                Wrap(
                  spacing: AppConstants.spacingSmall,
                  runSpacing: AppConstants.spacingExtraSmall,
                  children: AppConstants.coverCompressionMaxDimensionOptions
                      .map((dimension) {
                        final isSelected = compressionMaxDimension == dimension;
                        final label = dimension == 0
                            ? l10n.coverCompressionUnlimited
                            : '${dimension}px';
                        return SelectableCard(
                          isSelected: isSelected,
                          isActive: isSelected,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppConstants.spacingMediumSmall,
                            vertical: AppConstants.spacingExtraSmall,
                          ),
                          onTap: isBusy
                              ? null
                              : () => onMaxDimensionChanged(dimension),
                          child: Text(
                            label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isSelected
                                  ? scheme.primary
                                  : scheme.onSurface,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        );
                      })
                      .toList(),
                ),
                const SizedBox(height: AppConstants.spacingMediumSmall),
                Wrap(
                  spacing: AppConstants.spacingSmall,
                  runSpacing: AppConstants.spacingExtraSmall,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: isBusy ? null : onCompress,
                      icon: isCompressing
                          ? const SizedBox(
                              width: AppConstants.iconSizeSmall,
                              height: AppConstants.iconSizeSmall,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.check,
                              size: AppConstants.iconSizeMedium,
                            ),
                      label: Text(
                        isCompressing
                            ? l10n.coverCompressing
                            : l10n.coverActionRunCompress,
                      ),
                    ),
                    TextButton(
                      onPressed: isBusy ? null : onToggleCompression,
                      child: Text(l10n.coverActionCollapse),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isSidecar = activeCarrier == CoverCarrier.sidecar;
    final (String label, Color bg, Color fg) = switch (draftState) {
      CoverDraftState.original => (
        cover == null
            ? (isSidecar ? l10n.coverSidecarEmptyTitle : l10n.coverEmptyTitle)
            : (isSidecar
                  ? l10n.coverSidecarCurrentBadge(
                      sidecarFileName ?? sidecarTargetFileName,
                    )
                  : l10n.coverStatusOriginal),
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      CoverDraftState.replaced => (
        l10n.coverStatusReplaced,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      CoverDraftState.compressed => (
        l10n.coverStatusCompressed,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      CoverDraftState.pendingRemoval => (
        l10n.coverStatusPendingRemoval,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSmall,
        vertical: AppConstants.spacingExtraSmall,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusSmall),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildCompressionBanner(
    BuildContext context,
    CoverCompressionResult result,
    CoverImageData currentCover,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final before = CoverImageService.formatByteSize(result.originalBytes);
    final after = CoverImageService.formatByteSize(result.compressedBytes);
    final String summary;
    if (result.wasReduced && result.originalBytes > 0) {
      final percent =
          ((1 - result.compressedBytes / result.originalBytes) * 100)
              .round()
              .clamp(1, 99);
      summary = l10n.coverCompressedSummary(before, after, percent);
    } else {
      summary = l10n.coverCompressedResizedOnly(
        currentCover.dimensionsLabel ?? l10n.coverDimensionsUnknown,
        after,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMediumSmall,
        vertical: AppConstants.spacingSmall,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline,
            size: AppConstants.iconSizeSmall,
            color: scheme.primary,
          ),
          const SizedBox(width: AppConstants.spacingSmall),
          Expanded(
            child: Text(
              summary,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoMetric extends StatelessWidget {
  final String label;
  final String value;

  const _InfoMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppConstants.spacingTiny),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
