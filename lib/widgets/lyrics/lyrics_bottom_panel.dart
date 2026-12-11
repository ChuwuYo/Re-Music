import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/error_message_mapper.dart';
import '../common/floating_panel_surface.dart';
import '../common/floating_progress_panel.dart';
import '../common/bragimint_snack_bar.dart';

class LyricsBottomPanel extends StatelessWidget {
  const LyricsBottomPanel({super.key});

  Future<void> _handleBatchFetch(
    BuildContext context,
    LyricsProvider provider,
  ) async {
    try {
      final summary = await provider.startBatchFetch();
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      final message = summary.cancelled
          ? l10n.lyricsBatchCancelled(
              summary.saved,
              summary.skipped,
              summary.notFound,
              summary.failed,
            )
          : l10n.lyricsBatchCompleted(
              summary.saved,
              summary.skipped,
              summary.notFound,
              summary.failed,
            );
      BragiMintSnackBar.showFloating(
        context,
        message: message,
        adaptiveHorizontalMargin: true,
      );
    } catch (error) {
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<LyricsProvider>(
      builder: (context, provider, child) {
        if (provider.isBusy) {
          return FloatingProgressPanel(
            label: provider.isCancelling
                ? l10n.lyricsCancelling
                : l10n.lyricsProgress((provider.progress * 100).round()),
            progress: provider.progress <= 0 ? null : provider.progress,
            onCancel: provider.canCancel
                ? context.read<LyricsProvider>().cancelBatch
                : null,
            cancelTooltip: l10n.cancel,
          );
        }

        final countLabel = provider.filter == LyricItemFilter.all
            ? l10n.lyricsTotalFiles(provider.totalFilesCount)
            : l10n.lyricsFilteredFilesSummary(
                provider.displayItems.length,
                provider.totalFilesCount,
              );
        return FloatingActionPanel(
          countLabel: countLabel,
          actionIcon: Icons.lyrics_outlined,
          actionLabel: l10n.lyricsStartMatch,
          onPressed: provider.canStart
              ? () => _handleBatchFetch(context, provider)
              : null,
        );
      },
    );
  }
}
