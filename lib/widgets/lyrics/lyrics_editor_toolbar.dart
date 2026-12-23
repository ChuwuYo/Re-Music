import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../common/app_menu_selector.dart';
import '../common/sort_filter_buttons.dart';

enum LocalLyricSource { embedded, sidecar }

/// Enforces signed integers within `±maxAbs` while remaining prefix-closed
/// during typing (empty, `+`, `-`, and any valid in-range integer prefix).
class _SignedBoundedIntFormatter extends TextInputFormatter {
  _SignedBoundedIntFormatter({required this.maxAbs})
    : _maxDigits = maxAbs.toString().length;

  final int maxAbs;
  final int _maxDigits;
  static final RegExp _pattern = RegExp(r'^[+-]?\d*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty || text == '+' || text == '-') return newValue;
    if (!_pattern.hasMatch(text)) return oldValue;
    final hasSign = text.startsWith('+') || text.startsWith('-');
    if (text.length - (hasSign ? 1 : 0) > _maxDigits) return oldValue;
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < -maxAbs || parsed > maxAbs) return oldValue;
    return newValue;
  }
}

class LyricsEditorToolbar extends StatelessWidget {
  const LyricsEditorToolbar({
    super.key,
    required this.hasDualSources,
    required this.activeSource,
    required this.outputFormat,
    required this.canEdit,
    required this.canSave,
    required this.offsetController,
    required this.onSwitchSource,
    required this.onImportFile,
    required this.onOutputFormatChanged,
    required this.onFormatLyrics,
    required this.onApplyOffsetDelta,
    required this.onApplyCustomOffset,
  });

  static final TextInputFormatter _offsetFormatter = _SignedBoundedIntFormatter(
    maxAbs: AppConstants.lyricOffsetMaxAbsMs,
  );

  final bool hasDualSources;
  final LocalLyricSource activeSource;
  final LyricOutputFormat outputFormat;
  final bool canEdit;
  final bool canSave;
  final TextEditingController offsetController;
  final ValueChanged<LocalLyricSource> onSwitchSource;
  final VoidCallback onImportFile;
  final ValueChanged<LyricOutputFormat> onOutputFormatChanged;
  final VoidCallback onFormatLyrics;
  final ValueChanged<int> onApplyOffsetDelta;
  final VoidCallback onApplyCustomOffset;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (hasDualSources)
              SegmentedButton<LocalLyricSource>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: LocalLyricSource.embedded,
                    label: Text(l10n.lyricsEditorSourceEmbedded),
                  ),
                  ButtonSegment(
                    value: LocalLyricSource.sidecar,
                    label: Text(l10n.lyricsEditorSourceSidecar),
                  ),
                ],
                selected: {activeSource},
                onSelectionChanged: canEdit
                    ? (selection) {
                        if (selection.isNotEmpty) {
                          onSwitchSource(selection.first);
                        }
                      }
                    : null,
              ),
            OutlinedButton.icon(
              onPressed: canEdit ? onImportFile : null,
              icon: const Icon(
                Icons.file_open_outlined,
                size: AppConstants.iconSizeMedium,
              ),
              label: Text(l10n.lyricsEditorImportFile),
            ),
            AppMenuSelector<LyricOutputFormat>(
              value: outputFormat,
              enabled: canEdit,
              tooltip: l10n.lyricsOutputFormat,
              options: [
                MenuOption(
                  value: LyricOutputFormat.verbatimLrc,
                  label: l10n.lyricsFormatVerbatimLrc,
                ),
                MenuOption(
                  value: LyricOutputFormat.enhancedLrc,
                  label: l10n.lyricsFormatEnhancedLrc,
                ),
                MenuOption(
                  value: LyricOutputFormat.lineLrc,
                  label: l10n.lyricsFormatLineLrc,
                ),
                MenuOption(
                  value: LyricOutputFormat.ttml,
                  label: l10n.lyricsFormatTtml,
                ),
              ],
              onSelected: onOutputFormatChanged,
            ),
            FilledButton.tonalIcon(
              onPressed: canSave ? onFormatLyrics : null,
              icon: const Icon(
                Icons.auto_fix_high_outlined,
                size: AppConstants.iconSizeMedium,
              ),
              label: Text(l10n.lyricsEditorFormatAction),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final step in AppConstants.lyricQuickOffsetStepsMs)
              ActionChip(
                label: Text(step > 0 ? '+$step ms' : '$step ms'),
                onPressed: canSave ? () => onApplyOffsetDelta(step) : null,
              ),
            SizedBox(
              width: 148,
              child: TextField(
                controller: offsetController,
                enabled: canEdit,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                inputFormatters: [_offsetFormatter],
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.lyricsEditorOffsetLabel,
                  suffixText: 'ms',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingSmall,
                    vertical: AppConstants.spacingSmall,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      AppConstants.borderRadiusMedium,
                    ),
                  ),
                ),
                onSubmitted: (_) {
                  if (canSave) onApplyCustomOffset();
                },
              ),
            ),
            OutlinedButton(
              onPressed: canSave ? onApplyCustomOffset : null,
              child: Text(l10n.lyricsEditorApplyOffset),
            ),
          ],
        ),
      ],
    );
  }
}

class LyricsEditorDecodingWarningBanner extends StatelessWidget {
  const LyricsEditorDecodingWarningBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMediumSmall,
        vertical: AppConstants.spacingSmall,
      ),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        border: Border.all(color: scheme.error.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: AppConstants.iconSizeNotice,
            color: scheme.error,
          ),
          const SizedBox(width: AppConstants.spacingSmall),
          Expanded(
            child: Text(
              l10n.lyricsEditorDecodingWarning,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
