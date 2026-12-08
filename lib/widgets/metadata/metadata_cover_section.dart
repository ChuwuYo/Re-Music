import 'package:flutter/material.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../services/cover_image_service.dart';
import '../common/selectable_card.dart';

enum CoverDraftState { original, replaced, compressed, pendingRemoval }

/// Cover art preview and single-track actions (replace, compress, export, remove).
class MetadataCoverSection extends StatelessWidget {
  final CoverImageData? cover;
  final bool isLoading;
  final bool isBusy;
  final bool isCompressing;
  final bool hasPendingChanges;
  final CoverDraftState draftState;
  final CoverCompressionResult? lastCompressionResult;
  final int compressionQuality;
  final int compressionMaxDimension;
  final ValueChanged<int> onQualityChanged;
  final ValueChanged<int> onMaxDimensionChanged;
  final VoidCallback onReplace;
  final VoidCallback onExport;
  final VoidCallback onCompress;
  final VoidCallback onRemove;
  final VoidCallback onRestore;

  const MetadataCoverSection({
    super.key,
    required this.cover,
    required this.isLoading,
    required this.isBusy,
    required this.isCompressing,
    required this.hasPendingChanges,
    required this.draftState,
    required this.lastCompressionResult,
    required this.compressionQuality,
    required this.compressionMaxDimension,
    required this.onQualityChanged,
    required this.onMaxDimensionChanged,
    required this.onReplace,
    required this.onExport,
    required this.onCompress,
    required this.onRemove,
    required this.onRestore,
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
        key: const ValueKey('cover_empty'),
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
              l10n.coverEmptyTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppConstants.spacingExtraSmall),
            Text(
              l10n.coverEmptySubtitle,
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
        key: ValueKey('cover_image_${identityHashCode(cover!.bytes)}'),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Status pill + optional undo (Wrap avoids horizontal overflow on long labels)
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
        const SizedBox(height: AppConstants.spacingMediumSmall),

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

        // Four core actions: Replace, Compress, Export, Remove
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
            FilledButton.tonalIcon(
              onPressed: canActOnCover ? onCompress : null,
              icon: isCompressing
                  ? const SizedBox(
                      width: AppConstants.iconSizeSmall,
                      height: AppConstants.iconSizeSmall,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.compress,
                      size: AppConstants.iconSizeMedium,
                    ),
              label: Text(
                isCompressing
                    ? l10n.coverCompressing
                    : l10n.coverActionCompress,
              ),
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
          ],
        ),

        const SizedBox(height: AppConstants.spacingMedium),
        Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
        const SizedBox(height: AppConstants.spacingMediumSmall),

        // Quick compression options (initialized from persisted settings)
        IgnorePointer(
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
                      onTap: () => onQualityChanged(value),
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
                          onTap: () => onMaxDimensionChanged(dimension),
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
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final (String label, Color bg, Color fg) = switch (draftState) {
      CoverDraftState.original => (
        cover == null ? l10n.coverEmptyTitle : l10n.coverStatusOriginal,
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
