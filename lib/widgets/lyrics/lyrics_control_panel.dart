import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/lyrics_provider.dart';
import '../common/app_dropdown_menu.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/control_panel_card.dart';
import '../common/file_import_buttons.dart';
import '../common/smart_menu_anchor.dart';
import '../common/sort_filter_buttons.dart';

class LyricsControlPanel extends StatelessWidget {
  const LyricsControlPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<LyricsProvider>();
    final readProvider = context.read<LyricsProvider>();
    final controlsLocked = provider.isBusy;

    Future<void> handleAddFiles() async {
      await readProvider.pickAndAddFiles();
    }

    Future<void> handleScanDirectory() async {
      final result = await readProvider.pickAndScanDirectory();
      if (!context.mounted) return;
      if (!result.cancelled && result.foundCount == 0) {
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.scanDirectoryEmpty,
          adaptiveHorizontalMargin: true,
        );
      }
    }

    Future<void> handleTransfer(LyricTransferDirection direction) async {
      final summary = await readProvider.batchTransferLyrics(direction);
      if (!context.mounted) return;
      final message = summary.cancelled
          ? l10n.lyricsTransferCancelled(
              summary.transferred,
              summary.skipped,
              summary.failed,
            )
          : l10n.lyricsTransferCompleted(
              summary.transferred,
              summary.skipped,
              summary.failed,
            );
      BragiMintSnackBar.showFloating(
        context,
        message: message,
        adaptiveHorizontalMargin: true,
      );
    }

    Future<void> handlePickSidecarDirectory() async {
      await readProvider.pickSidecarDirectory();
    }

    return ControlPanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FileImportButtonGroup(
                  enabled: !controlsLocked,
                  onAddFiles: handleAddFiles,
                  onScanDirectory: handleScanDirectory,
                ),
              ),
              FilterMenuButton<LyricItemFilter>(
                tooltip: l10n.filter,
                currentValue: provider.filter,
                defaultValue: LyricItemFilter.all,
                options: [
                  MenuOption(
                    value: LyricItemFilter.all,
                    label: l10n.lyricsFilterAll,
                  ),
                  MenuOption(
                    value: LyricItemFilter.missing,
                    label: l10n.lyricsFilterMissing,
                  ),
                  MenuOption(
                    value: LyricItemFilter.lineOnly,
                    label: l10n.lyricsFilterLineOnly,
                  ),
                  MenuOption(
                    value: LyricItemFilter.verbatim,
                    label: l10n.lyricsFilterVerbatim,
                  ),
                  MenuOption(
                    value: LyricItemFilter.saved,
                    label: l10n.lyricsFilterSaved,
                  ),
                  MenuOption(
                    value: LyricItemFilter.error,
                    label: l10n.lyricsFilterError,
                  ),
                ],
                onSelected: readProvider.setFilter,
              ),
              const SizedBox(width: AppConstants.spacingSmall),
              SortMenuButton(
                tooltip: l10n.sort,
                currentCriteria: provider.sortCriteria,
                options: [
                  MenuOption(value: 'name', label: l10n.lyricsSortByName),
                  MenuOption(value: 'title', label: l10n.lyricsSortByTitle),
                  MenuOption(value: 'artist', label: l10n.lyricsSortByArtist),
                  MenuOption(value: 'status', label: l10n.lyricsSortByStatus),
                ],
                onSelected: readProvider.setSortCriteria,
              ),
              const SizedBox(width: AppConstants.spacingSmall),
              SortOrderButton(
                ascending: provider.sortAscending,
                ascendingTooltip: l10n.sortAscending,
                descendingTooltip: l10n.sortDescending,
                onToggle: () =>
                    readProvider.setSortAscending(!provider.sortAscending),
              ),
              const SizedBox(width: AppConstants.spacingSmall),
              SmartMenuAnchor(
                tooltip: l10n.lyricsToolsTooltip,
                enabled: !controlsLocked && provider.totalFilesCount > 0,
                icon: const Icon(Icons.swap_horiz),
                widthEstimationLabels: [
                  l10n.lyricsExtractEmbeddedToSidecar,
                  l10n.lyricsImportSidecarToEmbedded,
                ],
                menuChildren: [
                  MenuItemButton(
                    leadingIcon: const Icon(
                      Icons.file_download_outlined,
                      size: AppConstants.iconSizeMedium,
                    ),
                    onPressed: () => handleTransfer(
                      LyricTransferDirection.embeddedToSidecar,
                    ),
                    child: Text(l10n.lyricsExtractEmbeddedToSidecar),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(
                      Icons.file_upload_outlined,
                      size: AppConstants.iconSizeMedium,
                    ),
                    onPressed: () => handleTransfer(
                      LyricTransferDirection.sidecarToEmbedded,
                    ),
                    child: Text(l10n.lyricsImportSidecarToEmbedded),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingMedium),
          Wrap(
            spacing: AppConstants.spacingMedium,
            runSpacing: AppConstants.spacingMedium,
            children: [
              AppDropdownMenu<LyricSaveTarget>(
                width: AppConstants.transcodeSettingFieldWidth,
                label: Text(l10n.lyricsSaveTarget),
                initialSelection: provider.saveTarget,
                enabled: !controlsLocked,
                entries: [
                  DropdownMenuEntry(
                    value: LyricSaveTarget.embedded,
                    label: l10n.lyricsSaveTargetEmbedded,
                  ),
                  DropdownMenuEntry(
                    value: LyricSaveTarget.sidecar,
                    label: l10n.lyricsSaveTargetSidecar,
                  ),
                  DropdownMenuEntry(
                    value: LyricSaveTarget.both,
                    label: l10n.lyricsSaveTargetBoth,
                  ),
                ],
                onSelected: (value) {
                  if (value != null) readProvider.setSaveTarget(value);
                },
              ),
              AppDropdownMenu<LyricOutputFormat>(
                width: AppConstants.transcodeSettingFieldWidth,
                label: Text(l10n.lyricsOutputFormat),
                initialSelection: provider.outputFormat,
                enabled: !controlsLocked,
                entries: [
                  DropdownMenuEntry(
                    value: LyricOutputFormat.verbatimLrc,
                    label: l10n.lyricsFormatVerbatimLrc,
                  ),
                  DropdownMenuEntry(
                    value: LyricOutputFormat.enhancedLrc,
                    label: l10n.lyricsFormatEnhancedLrc,
                  ),
                  DropdownMenuEntry(
                    value: LyricOutputFormat.lineLrc,
                    label: l10n.lyricsFormatLineLrc,
                  ),
                  DropdownMenuEntry(
                    value: LyricOutputFormat.ttml,
                    label: l10n.lyricsFormatTtml,
                  ),
                ],
                onSelected: (value) {
                  if (value != null) readProvider.setOutputFormat(value);
                },
              ),
              AppDropdownMenu<LyricTranslationLayout>(
                width: AppConstants.transcodeSettingFieldWidth,
                label: Text(l10n.lyricsTranslationLayout),
                initialSelection: provider.translationLayout,
                enabled: !controlsLocked,
                entries: [
                  DropdownMenuEntry(
                    value: LyricTranslationLayout.sameTimestamp,
                    label: l10n.lyricsTranslationSameTimestamp,
                  ),
                  DropdownMenuEntry(
                    value: LyricTranslationLayout.slashInline,
                    label: l10n.lyricsTranslationSlashInline,
                  ),
                  DropdownMenuEntry(
                    value: LyricTranslationLayout.none,
                    label: l10n.lyricsTranslationNone,
                  ),
                ],
                onSelected: (value) {
                  if (value != null) readProvider.setTranslationLayout(value);
                },
              ),
            ],
          ),
          if (provider.saveTarget != LyricSaveTarget.embedded ||
              provider.sidecarDirectory != null) ...[
            const SizedBox(height: AppConstants.spacingSmall),
            Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: AppConstants.iconSizeMedium,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppConstants.spacingExtraSmall),
                Expanded(
                  child: Tooltip(
                    message:
                        provider.sidecarDirectory ??
                        l10n.lyricsSidecarSameFolder,
                    child: Text(
                      '${l10n.lyricsSidecarDirectory}: '
                      '${provider.sidecarDirectory ?? l10n.lyricsSidecarSameFolder}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.lyricsSidecarChangeFolder,
                  icon: const Icon(
                    Icons.folder_open_outlined,
                    size: AppConstants.iconSizeMedium,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: controlsLocked ? null : handlePickSidecarDirectory,
                ),
                if (provider.sidecarDirectory != null)
                  IconButton(
                    tooltip: l10n.lyricsSidecarResetFolder,
                    icon: const Icon(
                      Icons.close,
                      size: AppConstants.iconSizeMedium,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: controlsLocked
                        ? null
                        : () => readProvider.setSidecarDirectory(null),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
