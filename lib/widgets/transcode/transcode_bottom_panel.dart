import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/transcode_provider.dart';
import '../../services/error_message_mapper.dart';
import '../common/floating_panel_surface.dart';
import '../common/floating_progress_panel.dart';
import '../common/bragimint_snack_bar.dart';

class TranscodeBottomPanel extends StatelessWidget {
  const TranscodeBottomPanel({super.key});

  Future<void> _handleTranscode(
    BuildContext context,
    TranscodeProvider provider,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final summary = await provider.startTranscoding();
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      final message = summary.outputDirectoryMissing
          ? l10n.transcodeOutputDirectoryMissing
          : summary.cancelled
          ? l10n.transcodeCancelled(summary.succeeded, summary.failed)
          : summary.failed > 0
          ? l10n.transcodeCompletedWithFailures(
              summary.succeeded,
              summary.failed,
            )
          : l10n.transcodeCompleted(summary.succeeded);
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
    return Consumer<TranscodeProvider>(
      builder: (context, provider, child) {
        if (provider.isBusy) {
          return FloatingProgressPanel(
            label: provider.isCancelling
                ? l10n.transcodeCancelling
                : l10n.transcodeProgress((provider.progress * 100).round()),
            progress: provider.progress <= 0 ? null : provider.progress,
            onCancel: provider.canCancel ? provider.cancelTranscode : null,
            cancelTooltip: l10n.cancel,
          );
        }

        return FloatingActionPanel(
          countLabel: l10n.transcodeTotalFiles(provider.totalFilesCount),
          actionIcon: Icons.play_arrow,
          actionLabel: l10n.transcodeStart,
          onPressed: provider.canStart
              ? () => _handleTranscode(context, provider)
              : null,
        );
      },
    );
  }
}
