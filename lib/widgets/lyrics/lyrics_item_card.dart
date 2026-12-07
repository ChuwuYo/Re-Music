import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/lyric_task_item.dart';
import '../../providers/lyrics_provider.dart';
import 'lyrics_editor_dialog.dart';
import 'lyrics_search_dialog.dart';

class LyricsItemCard extends StatelessWidget {
  const LyricsItemCard({super.key, required this.item});

  final LyricTaskItem item;

  String _syncLabel(AppLocalizations l10n, LyricSyncType type) {
    return switch (type) {
      LyricSyncType.none => l10n.lyricsSyncNone,
      LyricSyncType.plain => l10n.lyricsSyncPlain,
      LyricSyncType.line => l10n.lyricsSyncLine,
      LyricSyncType.verbatim => l10n.lyricsSyncVerbatim,
    };
  }

  Color _syncColor(ColorScheme scheme, LyricSyncType type) {
    return switch (type) {
      LyricSyncType.none => scheme.outline,
      LyricSyncType.plain => scheme.tertiary,
      LyricSyncType.line => scheme.secondary,
      LyricSyncType.verbatim => scheme.primary,
    };
  }

  String? _statusLabel(AppLocalizations l10n) {
    return switch (item.status) {
      LyricItemStatus.idle => null,
      LyricItemStatus.scanning => l10n.lyricsStatusScanning,
      LyricItemStatus.searching => l10n.lyricsStatusSearching,
      LyricItemStatus.saved => l10n.lyricsStatusSaved,
      LyricItemStatus.skipped => l10n.lyricsStatusSkipped,
      LyricItemStatus.notFound => l10n.lyricsStatusNotFound,
      LyricItemStatus.error => l10n.lyricsStatusError,
    };
  }

  String _sourceLabel(AppLocalizations l10n, LyricSourceId source) {
    return switch (source) {
      LyricSourceId.netease => l10n.lyricsSourceNetease,
      LyricSourceId.qq => l10n.lyricsSourceQq,
      LyricSourceId.lrclib => l10n.lyricsSourceLrclib,
      LyricSourceId.kugou => l10n.lyricsSourceKugou,
      LyricSourceId.amll => l10n.lyricsSourceAmll,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBusy = context.select<LyricsProvider, bool>((p) => p.isBusy);

    final syncType = item.effectiveSyncType;
    final syncColor = _syncColor(scheme, syncType);
    final statusLabel = _statusLabel(l10n);
    final resolvedError =
        item.errorMessage == AppConstants.errorLyricDecodingWarning
        ? l10n.lyricsSidecarDecodingError
        : item.errorMessage;
    final isError =
        item.status == LyricItemStatus.error ||
        item.status == LyricItemStatus.notFound;

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMedium,
        vertical: AppConstants.spacingExtraSmall,
      ),
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        side: BorderSide(
          color: item.status == LyricItemStatus.saved
              ? scheme.primary.withValues(alpha: 0.45)
              : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMedium,
          vertical: AppConstants.spacingMediumSmall,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.displayTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppConstants.spacingSmall),
                      _StatusBadge(
                        label: _syncLabel(l10n, syncType),
                        color: syncColor,
                      ),
                      if (item.hasEmbeddedLyric) ...[
                        const SizedBox(width: AppConstants.spacingExtraSmall),
                        _StatusBadge(
                          label: l10n.lyricsTagEmbedded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                      if (item.sidecarPath != null) ...[
                        const SizedBox(width: AppConstants.spacingExtraSmall),
                        _StatusBadge(
                          label: l10n.lyricsTagSidecar,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                      if (statusLabel != null) ...[
                        const SizedBox(width: AppConstants.spacingExtraSmall),
                        _StatusBadge(
                          label: statusLabel,
                          color: isError ? scheme.error : scheme.primary,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppConstants.spacingExtraSmall),
                  Text(
                    [
                      if (item.displayArtist.isNotEmpty) item.displayArtist,
                      if (item.album.isNotEmpty) item.album,
                      if (item.matchedSource != null)
                        _sourceLabel(l10n, item.matchedSource!),
                      if (item.matchedScore != null)
                        '${(item.matchedScore! * 100).round()}%',
                    ].join(' · ').ifEmpty(item.fileName),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (resolvedError != null && resolvedError.isNotEmpty) ...[
                    const SizedBox(height: AppConstants.spacingTiny),
                    Tooltip(
                      message: resolvedError,
                      child: Text(
                        resolvedError,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            if (item.status == LyricItemStatus.scanning ||
                item.status == LyricItemStatus.searching)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else ...[
              IconButton(
                tooltip: l10n.lyricsEditLocal,
                icon: const Icon(Icons.edit_note),
                onPressed: isBusy
                    ? null
                    : () => showDialog<void>(
                        context: context,
                        builder: (_) => LyricsEditorDialog(item: item),
                      ),
              ),
              IconButton(
                tooltip: l10n.lyricsManualSearch,
                icon: const Icon(Icons.search),
                onPressed: isBusy
                    ? null
                    : () => showDialog<void>(
                        context: context,
                        builder: (_) => LyricsSearchDialog(item: item),
                      ),
              ),
              IconButton(
                tooltip: l10n.lyricsRemoveItem,
                icon: const Icon(Icons.close),
                onPressed: isBusy
                    ? null
                    : () => context.read<LyricsProvider>().removeItem(
                        item.filePath,
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
