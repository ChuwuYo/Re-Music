import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/audio_provider.dart';
import '../common/floating_panel_surface.dart';
import '../common/floating_progress_panel.dart';
import '../common/bragimint_snack_bar.dart';

class BottomRightPanel extends StatelessWidget {
  const BottomRightPanel({super.key});

  Future<void> _handleRename(
    BuildContext context,
    AudioProvider provider,
  ) async {
    final result = await provider.renameAll();
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;

    BragiMintSnackBar.showFloating(
      context,
      message: result.failed == 0
          ? l10n.renameCompleted(result.renamed)
          : l10n.renamePartial(result.renamed, result.failed),
      adaptiveHorizontalMargin: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<AudioProvider>(
      builder: (context, provider, child) {
        if (provider.isProcessing) {
          return FloatingProgressPanel(
            label: l10n.processingProgress((provider.progress * 100).round()),
            progress: provider.progress,
          );
        }

        return FloatingActionPanel(
          countLabel: l10n.totalFiles(provider.totalFilesCount),
          actionIcon: Icons.drive_file_rename_outline,
          actionLabel: l10n.startRename,
          onPressed:
              provider.totalFilesCount == 0 ||
                  provider.isProcessing ||
                  !provider.hasRenameCandidates
              ? null
              : () => _handleRename(context, provider),
        );
      },
    );
  }
}
