import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/audio_provider.dart';
import '../../services/artist_name_service.dart';
import '../common/selectable_card.dart';

class RenameSettings extends StatelessWidget {
  const RenameSettings({super.key, this.delimiterDraftController});

  final TextEditingController? delimiterDraftController;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FileAddModeSelector(),
        const SizedBox(height: AppConstants.spacingLarge),
        _ArtistSplitDelimiterSelector(
          draftController: delimiterDraftController,
        ),
        const SizedBox(height: AppConstants.spacingLarge),
        const _ArtistSeparatorSelector(),
        const SizedBox(height: AppConstants.spacingLarge),
        const _MaxArtistsSelector(),
      ],
    );
  }
}

class _FileAddModeSelector extends StatelessWidget {
  const _FileAddModeSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final singleFileAddMode = context.select<AudioProvider, FileAddMode>(
      (provider) => provider.singleFileAddMode,
    );
    final directoryAddMode = context.select<AudioProvider, FileAddMode>(
      (provider) => provider.directoryAddMode,
    );
    final setSingleFileAddMode = context
        .read<AudioProvider>()
        .setSingleFileAddMode;
    final setDirectoryAddMode = context
        .read<AudioProvider>()
        .setDirectoryAddMode;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow =
            constraints.maxWidth < AppConstants.renameSettingsNarrowWidth;

        return Wrap(
          spacing: AppConstants.spacingMedium,
          runSpacing: AppConstants.spacingMedium,
          alignment: WrapAlignment.start,
          children: [
            SizedBox(
              width: isNarrow
                  ? double.infinity
                  : (constraints.maxWidth - AppConstants.spacingMedium) / 2,
              child: _AddModeColumn(
                title: l10n.singleFileAddMode,
                currentMode: singleFileAddMode,
                onModeChanged: setSingleFileAddMode,
                l10n: l10n,
              ),
            ),
            SizedBox(
              width: isNarrow
                  ? double.infinity
                  : (constraints.maxWidth - AppConstants.spacingMedium) / 2,
              child: _AddModeColumn(
                title: l10n.directoryAddMode,
                currentMode: directoryAddMode,
                onModeChanged: setDirectoryAddMode,
                l10n: l10n,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AddModeColumn extends StatelessWidget {
  final String title;
  final FileAddMode currentMode;
  final void Function(FileAddMode) onModeChanged;
  final AppLocalizations l10n;

  const _AddModeColumn({
    required this.title,
    required this.currentMode,
    required this.onModeChanged,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = <MapEntry<FileAddMode, String>>[
      MapEntry(FileAddMode.append, l10n.addModeAppend),
      MapEntry(FileAddMode.replace, l10n.addModeReplace),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: options.map((option) {
            final mode = option.key;
            final label = option.value;
            final isSelected = currentMode == mode;

            return SelectableCard(
              isSelected: isSelected,
              onTap: () => onModeChanged(mode),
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
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.artistSplitDelimiters,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (!isDefault)
              TextButton.icon(
                onPressed: audioProvider.resetArtistSplitDelimiters,
                icon: const Icon(
                  Icons.restart_alt,
                  size: AppConstants.iconSizeSmall,
                ),
                label: Text(l10n.artistSplitDelimiterReset),
              ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Text(
          l10n.artistSplitDelimitersSubtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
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
        Text(
          l10n.artistSeparator,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Text(
          l10n.artistSeparatorSubtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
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
      const ['Artist A', 'Artist B', 'Artist C'],
      separator: activeSeparator,
      maxArtists: maxArtists,
      overflowSuffix: overflowSuffix,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.maxArtistsInFileName,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Text(
          l10n.maxArtistsInFileNameSubtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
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
