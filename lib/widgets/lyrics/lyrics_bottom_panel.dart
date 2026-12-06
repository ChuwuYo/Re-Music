import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/lyrics_provider.dart';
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
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsBatchCompleted(
          summary.saved,
          summary.skipped,
          summary.notFound,
          summary.failed,
        ),
        adaptiveHorizontalMargin: true,
      );
    } catch (error) {
      if (!context.mounted) return;
      BragiMintSnackBar.showFloating(
        context,
        message: '$error',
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
            label: l10n.lyricsProgress((provider.progress * 100).round()),
            progress: provider.progress <= 0 ? null : provider.progress,
          );
        }

        return FloatingPanelSurface(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMedium,
              vertical: AppConstants.spacingMediumSmall,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.lyricsTotalFiles(provider.totalFilesCount),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(width: AppConstants.spacingMedium),
                FilledButton.icon(
                  onPressed: provider.canStart
                      ? () => _handleBatchFetch(context, provider)
                      : null,
                  icon: const Icon(Icons.lyrics_outlined),
                  label: Text(l10n.lyricsStartMatch),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
