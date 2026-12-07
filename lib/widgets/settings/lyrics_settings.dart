import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/file_service.dart';
import '../common/selectable_card.dart';
import '../common/setting_item_header.dart';

/// 设置页中的「歌词设置」分类面板（纯 UI，状态写入 [LyricsProvider]）。
class LyricsSettings extends StatelessWidget {
  const LyricsSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<LyricsProvider>();
    final readProvider = context.read<LyricsProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _OptionGroup<LyricSaveTarget>(
          title: l10n.lyricsSaveTarget,
          helpText: l10n.lyricsSaveTargetHelp,
          selectedValue: provider.saveTarget,
          onChanged: readProvider.setSaveTarget,
          options: [
            MapEntry(LyricSaveTarget.embedded, l10n.lyricsSaveTargetEmbedded),
            MapEntry(LyricSaveTarget.sidecar, l10n.lyricsSaveTargetSidecar),
            MapEntry(LyricSaveTarget.both, l10n.lyricsSaveTargetBoth),
          ],
        ),
        if (provider.saveTarget != LyricSaveTarget.embedded) ...[
          const SizedBox(height: AppConstants.spacingLarge),
          _SidecarDirectorySelector(
            directory: provider.sidecarDirectory,
            onChanged: readProvider.setSidecarDirectory,
          ),
        ],
        const SizedBox(height: AppConstants.spacingLarge),
        _OptionGroup<LyricOutputFormat>(
          title: l10n.lyricsOutputFormat,
          helpText: l10n.lyricsOutputFormatHelp,
          selectedValue: provider.outputFormat,
          onChanged: readProvider.setOutputFormat,
          options: [
            MapEntry(
              LyricOutputFormat.verbatimLrc,
              l10n.lyricsFormatVerbatimLrc,
            ),
            MapEntry(
              LyricOutputFormat.enhancedLrc,
              l10n.lyricsFormatEnhancedLrc,
            ),
            MapEntry(LyricOutputFormat.lineLrc, l10n.lyricsFormatLineLrc),
            MapEntry(LyricOutputFormat.ttml, l10n.lyricsFormatTtml),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        _OptionGroup<LyricTranslationLayout>(
          title: l10n.lyricsTranslationLayout,
          helpText: l10n.lyricsTranslationLayoutHelp,
          selectedValue: provider.translationLayout,
          onChanged: readProvider.setTranslationLayout,
          options: [
            MapEntry(
              LyricTranslationLayout.sameTimestamp,
              l10n.lyricsTranslationSameTimestamp,
            ),
            MapEntry(
              LyricTranslationLayout.slashInline,
              l10n.lyricsTranslationSlashInline,
            ),
            MapEntry(LyricTranslationLayout.none, l10n.lyricsTranslationNone),
          ],
        ),
        if (provider.translationLayout != LyricTranslationLayout.none) ...[
          const SizedBox(height: AppConstants.spacingLarge),
          _TrackOrderSelector(
            trackOrder: provider.trackOrder,
            onToggle: readProvider.toggleTrack,
          ),
        ],
        const SizedBox(height: AppConstants.spacingLarge),
        _OptionGroup<LyricConflictPolicy>(
          title: l10n.lyricsConflictPolicy,
          helpText: l10n.lyricsConflictPolicyHelp,
          selectedValue: provider.conflictPolicy,
          onChanged: readProvider.setConflictPolicy,
          options: [
            MapEntry(
              LyricConflictPolicy.skipVerbatim,
              l10n.lyricsConflictSkipVerbatim,
            ),
            MapEntry(
              LyricConflictPolicy.skipExisting,
              l10n.lyricsConflictSkipExisting,
            ),
            MapEntry(
              LyricConflictPolicy.overwrite,
              l10n.lyricsConflictOverwrite,
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        _MetadataHeadersToggle(
          enabled: provider.includeMetadataHeaders,
          onChanged: readProvider.setIncludeMetadataHeaders,
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        _SkipInstrumentalToggle(
          enabled: provider.skipInstrumental,
          onChanged: readProvider.setSkipInstrumental,
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        _OnlineSourceSelector(
          enabledSources: provider.enabledSources,
          onToggle: readProvider.toggleSource,
          onMove: readProvider.moveSource,
        ),
      ],
    );
  }
}

class _SidecarDirectorySelector extends StatelessWidget {
  const _SidecarDirectorySelector({
    required this.directory,
    required this.onChanged,
  });

  final String? directory;
  final ValueChanged<String?> onChanged;

  Future<void> _pickDirectory() async {
    final picked = await FileService.pickDirectory();
    if (picked != null && picked.trim().isNotEmpty) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCustom = directory != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.lyricsSidecarDirectory,
          helpText: l10n.lyricsSidecarDirectoryHelp,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: [
            SelectableCard(
              isSelected: !isCustom,
              isActive: !isCustom,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => onChanged(null),
              child: Text(
                l10n.lyricsSidecarSameFolder,
                style: TextStyle(
                  color: !isCustom ? scheme.primary : scheme.onSurface,
                  fontWeight: !isCustom ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ),
            SelectableCard(
              isSelected: isCustom,
              isActive: isCustom,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: _pickDirectory,
              child: Text(
                l10n.lyricsSidecarCustomFolder,
                style: TextStyle(
                  color: isCustom ? scheme.primary : scheme.onSurface,
                  fontWeight: isCustom ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
        if (isCustom) ...[
          const SizedBox(height: AppConstants.spacingSmall),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMediumSmall,
              vertical: AppConstants.spacingExtraSmall,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: AppConstants.iconSizeMedium,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppConstants.spacingSmall),
                Expanded(
                  child: Tooltip(
                    message: directory!,
                    child: Text(
                      directory!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSmall),
                TextButton.icon(
                  onPressed: _pickDirectory,
                  icon: const Icon(
                    Icons.folder_open_outlined,
                    size: AppConstants.iconSizeMedium,
                  ),
                  label: Text(l10n.lyricsSidecarChangeFolder),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OptionGroup<T> extends StatelessWidget {
  const _OptionGroup({
    required this.title,
    required this.helpText,
    required this.selectedValue,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String helpText;
  final T selectedValue;
  final List<MapEntry<T, String>> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(title: title, helpText: helpText),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: options.map((entry) {
            final isSelected = entry.key == selectedValue;
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => onChanged(entry.key),
              child: Text(
                entry.value,
                style: TextStyle(
                  color: isSelected ? scheme.primary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _TrackOrderSelector extends StatelessWidget {
  const _TrackOrderSelector({required this.trackOrder, required this.onToggle});

  final List<LyricTrackType> trackOrder;
  final ValueChanged<LyricTrackType> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final options = <MapEntry<LyricTrackType, String>>[
      MapEntry(LyricTrackType.original, l10n.lyricsTrackOriginal),
      MapEntry(LyricTrackType.translation, l10n.lyricsTrackTranslation),
      MapEntry(LyricTrackType.romanization, l10n.lyricsTrackRomanization),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.lyricsTracks,
          helpText: l10n.lyricsTracksHelp,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: options.map((entry) {
            final isSelected = trackOrder.contains(entry.key);
            final isLocked = entry.key == LyricTrackType.original;
            return SelectableCard(
              isSelected: isSelected,
              isActive: isLocked,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => onToggle(entry.key),
              child: Text(
                entry.value,
                style: TextStyle(
                  color: isSelected ? scheme.primary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _MetadataHeadersToggle extends StatelessWidget {
  const _MetadataHeadersToggle({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SettingItemHeader(
      title: l10n.lyricsIncludeMetadataHeaders,
      helpText: l10n.lyricsIncludeMetadataHeadersHelp,
      trailing: Switch.adaptive(value: enabled, onChanged: onChanged),
    );
  }
}

class _SkipInstrumentalToggle extends StatelessWidget {
  const _SkipInstrumentalToggle({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SettingItemHeader(
      title: l10n.lyricsSkipInstrumental,
      helpText: l10n.lyricsSkipInstrumentalHelp,
      trailing: Switch.adaptive(value: enabled, onChanged: onChanged),
    );
  }
}

class _OnlineSourceSelector extends StatelessWidget {
  const _OnlineSourceSelector({
    required this.enabledSources,
    required this.onToggle,
    required this.onMove,
  });

  final List<LyricSourceId> enabledSources;
  final ValueChanged<LyricSourceId> onToggle;
  final void Function(LyricSourceId source, int delta) onMove;

  String _sourceLabel(LyricSourceId id, AppLocalizations l10n) {
    return switch (id) {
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
    final disabledSources = AppConstants.availableLyricSources
        .where((s) => !enabledSources.contains(s))
        .toList();
    final orderedAll = [...enabledSources, ...disabledSources];
    final isSingleEnabled = enabledSources.length <= 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.lyricsSources,
          helpText: l10n.lyricsSourcesHelp,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        ...orderedAll.map((source) {
          final enabledIndex = enabledSources.indexOf(source);
          final isEnabled = enabledIndex >= 0;
          final isLocked = isEnabled && isSingleEnabled;
          final canMoveUp = isEnabled && enabledIndex > 0;
          final canMoveDown =
              isEnabled && enabledIndex < enabledSources.length - 1;

          return Padding(
            key: ValueKey(source),
            padding: const EdgeInsets.only(bottom: AppConstants.spacingSmall),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMediumSmall,
                vertical: AppConstants.spacingExtraSmall,
              ),
              decoration: BoxDecoration(
                color: isEnabled
                    ? scheme.surfaceContainer
                    : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(
                  AppConstants.borderRadiusMedium,
                ),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _sourceLabel(source, l10n),
                      style: TextStyle(
                        color: isEnabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                        fontWeight: isEnabled
                            ? FontWeight.w500
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (isEnabled) ...[
                    IconButton(
                      tooltip: l10n.lyricsSourceMoveUp,
                      icon: const Icon(
                        Icons.arrow_upward,
                        size: AppConstants.iconSizeMedium,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: canMoveUp ? () => onMove(source, -1) : null,
                    ),
                    IconButton(
                      tooltip: l10n.lyricsSourceMoveDown,
                      icon: const Icon(
                        Icons.arrow_downward,
                        size: AppConstants.iconSizeMedium,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: canMoveDown ? () => onMove(source, 1) : null,
                    ),
                  ],
                  Tooltip(
                    message: isLocked ? l10n.lyricsSourceKeepOne : '',
                    child: Switch.adaptive(
                      value: isEnabled,
                      onChanged: isLocked ? null : (_) => onToggle(source),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: AppConstants.spacingSmall),
        SettingItemHeader(
          title: l10n.lyricsSourceDisclaimerTitle,
          helpText: l10n.lyricsSourceDisclaimerBody,
          helpMaxWidth: AppConstants.settingDisclaimerTooltipMaxWidth,
          titleStyle: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
