import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/audio_provider.dart';
import '../../providers/locale_provider.dart';
import '../common/selectable_card.dart';
import '../common/setting_item_header.dart';

class GeneralSettings extends StatelessWidget {
  const GeneralSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LanguageSelector(),
        SizedBox(height: AppConstants.spacingLarge),
        _FileAddModeSelector(),
      ],
    );
  }
}

class _LanguageSelector extends StatelessWidget {
  const _LanguageSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentLocale = context.select<LocaleController, Locale?>(
      (controller) => controller.locale,
    );
    final setLocale = context.read<LocaleController>().setLocale;
    final scheme = Theme.of(context).colorScheme;

    final options = <(Locale?, String)>[
      (null, l10n.followSystem),
      (const Locale('zh'), l10n.chinese),
      (const Locale('en'), l10n.english),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.language,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: options.map((option) {
            final (locale, label) = option;
            final isSelected = locale == null
                ? currentLocale == null
                : currentLocale?.languageCode == locale.languageCode;
            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
              onTap: () => setLocale(locale),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingItemHeader(
          title: l10n.fileAddModeSection,
          helpText: l10n.fileAddModeScopeHelp,
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        LayoutBuilder(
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
        ),
      ],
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
          ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        Wrap(
          spacing: AppConstants.spacingSmall,
          runSpacing: AppConstants.spacingSmall,
          children: options.map((option) {
            final mode = option.key;
            final label = option.value;
            final isSelected = currentMode == mode;

            return SelectableCard(
              isSelected: isSelected,
              isActive: isSelected,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMedium,
                vertical: AppConstants.spacingSmall,
              ),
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
