import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/audio_provider.dart';
import '../../services/artist_name_service.dart';
import '../common/selectable_card.dart';
import '../common/setting_item_header.dart';

class RenameSettings extends StatelessWidget {
  const RenameSettings({super.key, this.delimiterDraftController});

  final TextEditingController? delimiterDraftController;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ArtistSplitDelimiterSelector(
          draftController: delimiterDraftController,
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        const _ArtistSeparatorSelector(),
        const SizedBox(height: AppConstants.spacingLarge),
        const _MaxArtistsSelector(),
        const SizedBox(height: AppConstants.spacingLarge),
        const _CoverCompressionSelector(),
      ],
    );
  }
}

class _ArtistSplitDelimiterSelector extends StatefulWidget {
  const _ArtistSplitDelimiterSelector({this.draftController});

  final TextEditingController? draftController;

  @override
  State<_ArtistSplitDelimiterSelector> createState() =>
      _ArtistSplitDelimiterSelectorState();
}

class _ArtistSplitDelimiterSelectorState
    extends State<_ArtistSplitDelimiterSelector> {
  TextEditingController? _ownedController;
  late TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.draftController ?? (_ownedController = TextEditingController());
  }

  @override
  void didUpdateWidget(covariant _ArtistSplitDelimiterSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draftController != widget.draftController) {
      if (widget.draftController != null) {
        _ownedController?.dispose();
        _ownedController = null;
        _controller = widget.draftController!;
      } else {
        _ownedController = TextEditingController();
        _controller = _ownedController!;
      }
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  void _handleAdd(AppLocalizations l10n) {
    final value = _controller.text;
    final provider = context.read<AudioProvider>();
    if (!AppConstants.isValidArtistSplitDelimiter(value)) {
      setState(() => _errorText = l10n.artistSplitDelimiterInvalid);
      return;
    }
    if (provider.artistSplitDelimiters.contains(value)) {
      setState(() => _errorText = l10n.artistSplitDelimiterDuplicate);
      return;
    }
    provider.addArtistSplitDelimiter(value);
    _controller.clear();
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  String _formatDelimiterLabel(String delimiter) {
    if (delimiter == delimiter.trim()) return delimiter;
    return delimiter.replaceAll(' ', '␣');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final delimiters = context.select<AudioProvider, List<String>>(
      (provider) => provider.artistSplitDelimiters,
    );
    final isDefault = context.select<AudioProvider, bool>(
      (provider) => provider.isDefaultArtistSplitDelimiters,
    );
    final audioProvider = context.read<AudioProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.artistSplitDelimiters,
          helpText: l10n.artistSplitDelimitersSubtitle,
          trailing: isDefault
              ? null
              : TextButton.icon(
                  onPressed: audioProvider.resetArtistSplitDelimiters,
                  icon: const Icon(
                    Icons.restart_alt,
                    size: AppConstants.iconSizeSmall,
                  ),
                  label: Text(l10n.artistSplitDelimiterReset),
                ),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        if (delimiters.isEmpty)
          Text(
            l10n.artistSplitDelimiterEmpty,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          )
        else
          Wrap(
            spacing: AppConstants.spacingSmall,
            runSpacing: AppConstants.spacingSmall,
            children: delimiters.map((delimiter) {
              return InputChip(
                label: Text(_formatDelimiterLabel(delimiter)),
                tooltip: delimiter,
                onDeleted: () =>
                    audioProvider.removeArtistSplitDelimiter(delimiter),
                deleteIcon: const Icon(
                  Icons.close,
                  size: AppConstants.iconSizeSmall,
                ),
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.artistSplitDelimiterHint,
                  errorText: _errorText,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      AppConstants.borderRadiusMedium,
                    ),
                  ),
                ),
                onChanged: (_) {
                  if (_errorText != null) {
                    setState(() => _errorText = null);
                  }
                },
                onSubmitted: (_) => _handleAdd(l10n),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            FilledButton.tonalIcon(
              onPressed: () => _handleAdd(l10n),
              icon: const Icon(Icons.add, size: AppConstants.iconSizeMedium),
              label: Text(l10n.artistSplitDelimiterAdd),
            ),
          ],
        ),
      ],
    );
  }
}

class _ArtistSeparatorSelector extends StatelessWidget {
  const _ArtistSeparatorSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final allowedSeparators = context.select<AudioProvider, List<String>>(
      (provider) => provider.allowedArtistSeparators,
    );
    final activeSeparator = context.select<AudioProvider, String>(
      (provider) => provider.artistSeparator,
    );
    final toggleArtistSeparator = context
        .read<AudioProvider>()
        .toggleArtistSeparator;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLastOne = allowedSeparators.length == 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.artistSeparator,
          helpText: l10n.artistSeparatorSubtitle,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: AppConstants.artistSeparatorOptions.map((sep) {
            final isSelected = allowedSeparators.contains(sep);
            final isActive = isSelected && sep == activeSeparator;
            final isLocked = isLastOne && isSelected;
            final card = SelectableCard(
              isSelected: isSelected,
              isActive: isActive,
              hint: isLocked ? l10n.artistSeparatorKeepOne : null,
              onTap: () => toggleArtistSeparator(sep),
              child: Center(
                child: Text(
                  sep,
                  style: TextStyle(
                    color: isSelected ? scheme.primary : scheme.onSurface,
                    fontWeight: isSelected
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              ),
            );
            return SizedBox(
              width: AppConstants.artistSeparatorOptionWidth,
              child: isLocked
                  ? Tooltip(message: l10n.artistSeparatorKeepOne, child: card)
                  : card,
            );
          }).toList(),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Text(
          l10n.artistSeparatorActive(activeSeparator),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _CoverCompressionSelector extends StatelessWidget {
  const _CoverCompressionSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    final quality = context.select<AudioProvider, int>(
      (provider) => provider.coverCompressionQuality,
    );
    final maxDimension = context.select<AudioProvider, int>(
      (provider) => provider.coverCompressionMaxDimension,
    );
    final sidecarNaming = context.select<AudioProvider, CoverSidecarNaming>(
      (provider) => provider.coverSidecarNaming,
    );
    final coverSaveTarget = context.select<AudioProvider, CoverSaveTarget>(
      (provider) => provider.coverSaveTarget,
    );
    final scheme = Theme.of(context).colorScheme;

    Widget options({
      required Iterable<int> values,
      required int selected,
      required String Function(int) label,
      required ValueChanged<int> onChanged,
    }) {
      return Wrap(
        spacing: AppConstants.spacingSmall,
        runSpacing: AppConstants.spacingSmall,
        children: values.map((value) {
          final isSelected = value == selected;
          return SelectableCard(
            isSelected: isSelected,
            isActive: isSelected,
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMedium,
              vertical: AppConstants.spacingSmall,
            ),
            onTap: () => onChanged(value),
            child: Text(
              label(value),
              style: TextStyle(
                color: isSelected ? scheme.primary : scheme.onSurface,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
              ),
            ),
          );
        }).toList(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.coverCompressionSettingsTitle,
          helpText: l10n.coverCompressionSettingsHelp,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Text(
          l10n.coverCompressionQuality,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        options(
          values: AppConstants.coverCompressionQualityOptions,
          selected: quality,
          label: (value) => '$value%',
          onChanged: provider.setCoverCompressionQuality,
        ),
        const SizedBox(height: AppConstants.spacingMedium),
        Text(
          l10n.coverCompressionMaxDimension,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        options(
          values: AppConstants.coverCompressionMaxDimensionOptions,
          selected: maxDimension,
          label: (value) =>
              value == 0 ? l10n.coverCompressionUnlimited : '${value}px',
          onChanged: provider.setCoverCompressionMaxDimension,
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        SettingItemHeader(
          title: l10n.coverSidecarNamingTitle,
          helpText: l10n.coverSidecarNamingHelp,
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: CoverSidecarNaming.values.map((value) {
            final isSelected = sidecarNaming == value;
            final label = switch (value) {
              CoverSidecarNaming.cover => l10n.coverSidecarNamingCover,
              CoverSidecarNaming.folder => l10n.coverSidecarNamingFolder,
              CoverSidecarNaming.trackName => l10n.coverSidecarNamingTrackName,
            };
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => provider.setCoverSidecarNaming(value),
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? scheme.primary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        SettingItemHeader(
          title: l10n.coverSaveTargetTitle,
          helpText: l10n.coverSaveTargetHelp,
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: CoverSaveTarget.values.map((value) {
            final isSelected = coverSaveTarget == value;
            final label = switch (value) {
              CoverSaveTarget.embedded => l10n.coverSaveTargetEmbedded,
              CoverSaveTarget.sidecar => l10n.coverSaveTargetSidecar,
              CoverSaveTarget.both => l10n.coverSaveTargetBoth,
            };
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => provider.setCoverSaveTarget(value),
              child: Text(
                label,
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

class _MaxArtistsSelector extends StatelessWidget {
  const _MaxArtistsSelector();

  String _formatLimitLabel(int count, AppLocalizations l10n) {
    return count == 0 ? l10n.maxArtistsUnlimited : '$count';
  }

  String _formatSuffixLabel(String suffix, AppLocalizations l10n) {
    return suffix.isEmpty ? l10n.artistOverflowSuffixNone : suffix;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final maxArtists = context.select<AudioProvider, int>(
      (provider) => provider.maxArtistsInFileName,
    );
    final overflowSuffix = context.select<AudioProvider, String>(
      (provider) => provider.artistOverflowSuffix,
    );
    final activeSeparator = context.select<AudioProvider, String>(
      (provider) => provider.artistSeparator,
    );
    final audioProvider = context.read<AudioProvider>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final preview = ArtistNameService.formatArtistsForFileName(
      [l10n.artistSampleA, l10n.artistSampleB, l10n.artistSampleC],
      separator: activeSeparator,
      maxArtists: maxArtists,
      overflowSuffix: overflowSuffix,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.maxArtistsInFileName,
          helpText: l10n.maxArtistsInFileNameSubtitle,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: AppConstants.maxArtistsInFileNameOptions.map((count) {
            final isSelected = maxArtists == count;
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => audioProvider.setMaxArtistsInFileName(count),
              child: Text(
                _formatLimitLabel(count, l10n),
                style: TextStyle(
                  color: isSelected ? scheme.primary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
        if (maxArtists > 0) ...[
          const SizedBox(height: AppConstants.spacingMedium),
          Text(
            l10n.artistOverflowSuffix,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSmall),
          Wrap(
            spacing: AppConstants.spacingSmall,
            runSpacing: AppConstants.spacingSmall,
            children: AppConstants.artistOverflowSuffixOptions.map((suffix) {
              final isSelected = overflowSuffix == suffix;
              return SelectableCard(
                isSelected: isSelected,
                isActive: isSelected,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.spacingMedium,
                  vertical: AppConstants.spacingSmall,
                ),
                onTap: () => audioProvider.setArtistOverflowSuffix(suffix),
                child: Text(
                  _formatSuffixLabel(suffix, l10n),
                  style: TextStyle(
                    color: isSelected ? scheme.primary : scheme.onSurface,
                    fontWeight: isSelected
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: AppConstants.spacingSmall),
        Text(
          l10n.maxArtistsPreview(preview),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
