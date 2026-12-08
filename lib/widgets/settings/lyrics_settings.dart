import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/file_service.dart';
import '../../services/lyrics/lyric_source_registry.dart';
import '../../services/lyrics/lyrics_source.dart';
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
        const SizedBox(height: AppConstants.spacingLarge),
        _SidecarDirectorySelector(
          directory: provider.sidecarDirectory,
          onChanged: readProvider.setSidecarDirectory,
        ),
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
          sourceDiagnostics: provider.sourceDiagnostics,
          isCheckingSources: provider.isCheckingSources,
          onCheckSources: readProvider.checkSourcesHealth,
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
            if (isLocked) {
              return Tooltip(
                message: l10n.lyricsTrackOriginalLocked,
                child: SelectableCard(
                  isSelected: true,
                  isActive: false,
                  hint: l10n.lyricsTrackOriginalLocked,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingMedium,
                    vertical: AppConstants.spacingSmall,
                  ),
                  onTap: null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        entry.value,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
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
    required this.sourceDiagnostics,
    required this.isCheckingSources,
    required this.onCheckSources,
    required this.onToggle,
    required this.onMove,
  });

  final List<LyricSourceId> enabledSources;
  final Map<LyricSourceId, LyricSourceDiagnostic> sourceDiagnostics;
  final bool isCheckingSources;
  final Future<void> Function() onCheckSources;
  final ValueChanged<LyricSourceId> onToggle;
  final void Function(LyricSourceId source, int delta) onMove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disabledSources = AppConstants.availableLyricSources
        .where((s) => !enabledSources.contains(s))
        .toList();
    final isSingleEnabled = enabledSources.length <= 1;

    Widget buildSourceRow(LyricSourceId source, int? enabledIndex) {
      final isEnabled = enabledIndex != null;
      final isLocked = isEnabled && isSingleEnabled;
      final canMoveUp = isEnabled && enabledIndex > 0;
      final canMoveDown = isEnabled && enabledIndex < enabledSources.length - 1;
      final diagnostic = sourceDiagnostics[source];
      final health =
          diagnostic != null &&
              diagnostic.state != LyricSourceHealthState.unknown
          ? _sourceHealthPresentation(diagnostic, l10n, scheme)
          : null;

      return Padding(
        key: ValueKey(source),
        padding: const EdgeInsets.only(bottom: AppConstants.spacingSmall),
        child: AnimatedContainer(
          duration: AppConstants.fastAnimationDuration,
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
              SizedBox(
                width: 24,
                height: 24,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isEnabled
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(
                      AppConstants.borderRadiusSmall,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      isEnabled ? '${enabledIndex + 1}' : '–',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isEnabled
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppConstants.spacingSmall),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        LyricSourceRegistry.labelOf(source, l10n),
                        style: TextStyle(
                          color: isEnabled
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                          fontWeight: isEnabled
                              ? FontWeight.w500
                              : FontWeight.normal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (health != null) ...[
                      const SizedBox(width: AppConstants.spacingSmall),
                      Flexible(
                        flex: 0,
                        child: Tooltip(
                          message: health.detail,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppConstants.spacingSmall,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: health.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(
                                AppConstants.borderRadiusSmall,
                              ),
                              border: Border.all(
                                color: health.color.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              health.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: health.color,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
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
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.lyricsSources,
          helpText: l10n.lyricsSourcesHelp,
          trailing: TextButton.icon(
            onPressed: isCheckingSources ? null : onCheckSources,
            icon: isCheckingSources
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.health_and_safety_outlined, size: 18),
            label: Text(
              isCheckingSources
                  ? l10n.lyricsCheckingSources
                  : l10n.lyricsCheckSources,
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        for (var i = 0; i < enabledSources.length; i++)
          buildSourceRow(enabledSources[i], i),
        if (disabledSources.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(
              top: AppConstants.spacingExtraSmall,
              bottom: AppConstants.spacingSmall,
            ),
            child: Text(
              l10n.lyricsSourcesDisabled,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final source in disabledSources) buildSourceRow(source, null),
        ],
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

  _SourceHealthPresentation _sourceHealthPresentation(
    LyricSourceDiagnostic diagnostic,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    final (label, color) = switch (diagnostic.state) {
      LyricSourceHealthState.ok => (
        l10n.lyricsSourceHealthOk(diagnostic.latencyMs),
        scheme.primary,
      ),
      LyricSourceHealthState.empty => (
        l10n.lyricsSourceHealthEmpty(diagnostic.latencyMs),
        scheme.secondary,
      ),
      LyricSourceHealthState.httpError => (
        l10n.lyricsSourceHealthHttpError(diagnostic.statusCode ?? 0),
        scheme.error,
      ),
      LyricSourceHealthState.timeout => (
        l10n.lyricsSourceHealthTimeout,
        scheme.error,
      ),
      LyricSourceHealthState.networkError => (
        l10n.lyricsSourceHealthNetworkError,
        scheme.error,
      ),
      LyricSourceHealthState.parseError => (
        l10n.lyricsSourceHealthParseError,
        scheme.error,
      ),
      LyricSourceHealthState.unknown => ('', scheme.onSurfaceVariant),
    };
    final errorMessage = diagnostic.errorMessage?.trim();
    final labelHasLatency =
        diagnostic.state == LyricSourceHealthState.ok ||
        diagnostic.state == LyricSourceHealthState.empty;
    final labelHasStatus =
        diagnostic.state == LyricSourceHealthState.httpError &&
        diagnostic.statusCode != null;
    final parts = <String>[label];
    if (!labelHasLatency) {
      parts.add('${diagnostic.latencyMs} ms');
    }
    if (diagnostic.statusCode != null && !labelHasStatus) {
      parts.add('HTTP ${diagnostic.statusCode}');
    }
    if (errorMessage != null &&
        errorMessage.isNotEmpty &&
        errorMessage != label) {
      parts.add(errorMessage);
    }
    return _SourceHealthPresentation(
      label: label,
      detail: parts.join(' · '),
      color: color,
    );
  }
}

class _SourceHealthPresentation {
  const _SourceHealthPresentation({
    required this.label,
    required this.detail,
    required this.color,
  });

  final String label;
  final String detail;
  final Color color;
}
