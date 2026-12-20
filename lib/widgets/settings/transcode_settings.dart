import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/transcode_provider.dart';
import '../../services/ffmpeg_binary_service.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/setting_item_header.dart';

class TranscodeSettings extends StatelessWidget {
  const TranscodeSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<TranscodeProvider>();
    final readProvider = context.read<TranscodeProvider>();
    final theme = Theme.of(context);
    final bodyStyle = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.w500,
    );
    final controlsLocked = provider.isBusy || provider.isValidatingBinary;

    Future<void> showPickResult(CustomBinaryPickResult result) async {
      if (!context.mounted || result == CustomBinaryPickResult.cancelled) {
        return;
      }
      final message = switch (result) {
        CustomBinaryPickResult.applied => l10n.transcodeCustomBinaryApplied,
        CustomBinaryPickResult.invalidBinary =>
          l10n.transcodeCustomBinaryInvalid,
        CustomBinaryPickResult.notFoundInFolder =>
          l10n.transcodeCustomBinaryNotFoundInFolder,
        CustomBinaryPickResult.incompleteFolder =>
          l10n.transcodeCustomBinaryIncompleteFolder,
        CustomBinaryPickResult.cancelled => '',
      };
      BragiMintSnackBar.showFloating(
        context,
        message: message,
        adaptiveHorizontalMargin: true,
      );
    }

    void handleRefresh() {
      readProvider.refreshBinaryStatus();
      final error = readProvider.binaryError;
      final message = switch (error) {
        null => l10n.transcodeRefreshBinarySuccess,
        AppConstants.transcodeCustomFfmpegInvalid =>
          l10n.transcodeCustomFfmpegInvalid,
        AppConstants.transcodeCustomFfprobeInvalid =>
          l10n.transcodeCustomFfprobeInvalid,
        _ => l10n.transcodeRefreshBinaryStillMissing,
      };
      BragiMintSnackBar.showFloating(
        context,
        message: message,
        adaptiveHorizontalMargin: true,
      );
    }

    final ffmpegStatus = provider.ffmpegStatus;
    final ffprobeStatus = provider.ffprobeStatus;

    String sourceLabel(FfmpegBinarySource source) => switch (source) {
      FfmpegBinarySource.custom => l10n.transcodeBinarySourceCustom,
      FfmpegBinarySource.bundled => l10n.transcodeBinarySourceBundled,
      FfmpegBinarySource.systemPath => l10n.transcodeBinarySourceSystemPath,
    };

    String statusLabelFor(FfmpegToolStatus status) {
      if (status.isInvalid) return l10n.transcodeBinarySourceInvalid;
      if (status.isFound) return sourceLabel(status.source!);
      return l10n.transcodeBinarySourceMissing;
    }

    Widget buildBinaryRow({
      required String toolLabel,
      required String? effectivePath,
      required String statusLabel,
      required bool isError,
    }) {
      return Padding(
        padding: const EdgeInsets.only(top: AppConstants.spacingSmall),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: AppConstants.binaryToolLabelWidth,
              child: Text(
                toolLabel,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: Tooltip(
                message: effectivePath ?? statusLabel,
                child: Text(
                  effectivePath ?? statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isError
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Text(
              statusLabel,
              style: theme.textTheme.labelMedium?.copyWith(
                color: isError
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingItemHeader(
          title: l10n.transcodeAllowFormatOnly,
          helpText: l10n.transcodeAllowFormatOnlySubtitle,
          titleStyle: bodyStyle,
          trailing: Switch.adaptive(
            value: provider.allowFormatOnlyConversion,
            onChanged: readProvider.setAllowFormatOnlyConversion,
          ),
        ),
        const SizedBox(height: AppConstants.spacingMedium),
        SettingItemHeader(
          title: l10n.transcodeEnableDither,
          helpText: l10n.transcodeEnableDitherSubtitle,
          titleStyle: bodyStyle,
          trailing: Switch.adaptive(
            value: provider.enableDither,
            onChanged: readProvider.setEnableDither,
          ),
        ),
        const SizedBox(height: AppConstants.spacingMedium),
        const Divider(),
        const SizedBox(height: AppConstants.spacingMedium),
        SettingItemHeader(
          title: l10n.transcodeBinaryPathsTitle,
          helpText: l10n.transcodeBinaryPathsHelp,
          titleStyle: bodyStyle,
          trailing: provider.isValidatingBinary
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
        ),
        buildBinaryRow(
          toolLabel: AppConstants.ffmpegBaseName,
          effectivePath: ffmpegStatus.path,
          statusLabel: statusLabelFor(ffmpegStatus),
          isError: !ffmpegStatus.isFound,
        ),
        buildBinaryRow(
          toolLabel: AppConstants.ffprobeBaseName,
          effectivePath: ffprobeStatus.path,
          statusLabel: statusLabelFor(ffprobeStatus),
          isError: !ffprobeStatus.isFound,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: [
            OutlinedButton.icon(
              onPressed: controlsLocked
                  ? null
                  : () async => showPickResult(
                      await readProvider.pickAndSetCustomBinaryFolder(),
                    ),
              icon: const Icon(Icons.folder_open),
              label: Text(l10n.transcodePickBinaryFolder),
            ),
            OutlinedButton.icon(
              onPressed: controlsLocked
                  ? null
                  : () async => showPickResult(
                      await readProvider.pickAndSetCustomFfmpeg(),
                    ),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(l10n.transcodePickFfmpeg),
            ),
            OutlinedButton.icon(
              onPressed: controlsLocked
                  ? null
                  : () async => showPickResult(
                      await readProvider.pickAndSetCustomFfprobe(),
                    ),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(l10n.transcodePickFfprobe),
            ),
            OutlinedButton.icon(
              onPressed: controlsLocked ? null : handleRefresh,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.transcodeRefreshBinary),
            ),
            if (provider.hasCustomBinaryPath)
              TextButton.icon(
                onPressed: controlsLocked
                    ? null
                    : readProvider.resetCustomBinaryPaths,
                icon: const Icon(Icons.restart_alt),
                label: Text(l10n.transcodeResetBinaryPaths),
              ),
          ],
        ),
      ],
    );
  }
}
