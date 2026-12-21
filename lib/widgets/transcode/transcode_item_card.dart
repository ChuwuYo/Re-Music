import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/transcode_item.dart';
import '../../providers/transcode_provider.dart';
import '../../services/error_message_mapper.dart';

class TranscodeItemCard extends StatelessWidget {
  final TranscodeItem item;

  const TranscodeItemCard({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final outputDirectory = context.select<TranscodeProvider, String?>(
      (provider) => provider.outputDirectory,
    );
    final isBusy = context.select<TranscodeProvider, bool>((p) => p.isBusy);
    final statusLabel = _statusLabel(l10n, item.status);
    final statusColor = _statusColor(scheme, item.status);
    final message = _localizedMessage(l10n, item.message);
    final outputText =
        item.actualOutputPath ??
        item.plannedOutputPath ??
        outputDirectory ??
        l10n.transcodeTaskUnknownOutput;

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
          color: item.status == TranscodeItemStatus.error
              ? scheme.error.withValues(alpha: 0.55)
              : item.status == TranscodeItemStatus.success
              ? scheme.primary.withValues(alpha: 0.45)
              : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: item.fileName,
                        child: Text(
                          item.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: AppConstants.spacingExtraSmall),
                      Text(
                        item.probeInfo?.summary ??
                            l10n.transcodeTaskUnknownProbe,
                      ),
                      const SizedBox(height: AppConstants.spacingExtraSmall),
                      Text(
                        '${l10n.transcodeTaskTarget}: ${item.decision?.targetSummary ?? '—'}',
                      ),
                      if (item.status != TranscodeItemStatus.skipped) ...[
                        const SizedBox(height: AppConstants.spacingExtraSmall),
                        Tooltip(
                          message: outputText,
                          child: Text(
                            '${l10n.transcodeTaskOutput}: $outputText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppConstants.spacingMediumSmall),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.spacingSmall,
                        vertical: AppConstants.spacingExtraSmall,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          AppConstants.borderRadiusMedium,
                        ),
                      ),
                      child: item.status == TranscodeItemStatus.probing
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: statusColor,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  statusLabel,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    IconButton(
                      tooltip: l10n.removeItem,
                      icon: const Icon(
                        Icons.close,
                        size: AppConstants.iconSizeMedium,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: isBusy
                          ? null
                          : () => context.read<TranscodeProvider>().removeItem(
                              item.inputPath,
                            ),
                    ),
                  ],
                ),
              ],
            ),
            if (message != null) ...[
              const SizedBox(height: AppConstants.spacingSmall),
              Text(
                message,
                style: TextStyle(
                  color: item.status == TranscodeItemStatus.error
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (item.status == TranscodeItemStatus.running ||
                item.status == TranscodeItemStatus.queued) ...[
              const SizedBox(height: AppConstants.spacingSmall),
              LinearProgressIndicator(value: item.progress),
            ],
          ],
        ),
      ),
    );
  }

  String _statusLabel(AppLocalizations l10n, TranscodeItemStatus status) {
    return switch (status) {
      TranscodeItemStatus.probing => l10n.transcodeStatusProbing,
      TranscodeItemStatus.ready => l10n.transcodeStatusReady,
      TranscodeItemStatus.skipped => l10n.transcodeStatusSkipped,
      TranscodeItemStatus.queued => l10n.transcodeStatusQueued,
      TranscodeItemStatus.running => l10n.transcodeStatusRunning,
      TranscodeItemStatus.success => l10n.transcodeStatusSuccess,
      TranscodeItemStatus.error => l10n.transcodeStatusError,
      TranscodeItemStatus.pending => l10n.readingMetadata,
    };
  }

  Color _statusColor(ColorScheme scheme, TranscodeItemStatus status) {
    return switch (status) {
      TranscodeItemStatus.success => scheme.primary,
      TranscodeItemStatus.error => scheme.error,
      TranscodeItemStatus.skipped => scheme.outline,
      TranscodeItemStatus.running ||
      TranscodeItemStatus.queued => scheme.tertiary,
      _ => scheme.onSurfaceVariant,
    };
  }

  String? _localizedMessage(AppLocalizations l10n, String? message) {
    if (message == null || message.isEmpty) return null;
    return ErrorMessageMapper.formatMessage(
      message,
      l10n,
      fallback: item.status == TranscodeItemStatus.error
          ? l10n.errorAudioProcessFailed
          : null,
    );
  }
}
