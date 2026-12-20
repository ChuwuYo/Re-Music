import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../providers/navigation_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/common/category_tab_bar.dart';
import '../widgets/common/selectable_card.dart';
import '../widgets/settings/font_family_selector.dart';
import '../widgets/settings/general_settings.dart';
import '../widgets/settings/lyrics_settings.dart';
import '../widgets/settings/theme_color_selector.dart';
import '../widgets/settings/rename_settings.dart';
import '../widgets/settings/transcode_settings.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsCategory _selectedCategory = SettingsCategory.general;
  int _transitionDirection = 1;
  final TextEditingController _delimiterDraftController =
      TextEditingController();
  final ScrollController _scrollController = ScrollController();
  NavigationController? _navigationController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.read<NavigationController>();
    if (_navigationController != controller) {
      _navigationController?.removeListener(_handleNavigationChange);
      _navigationController = controller;
      _navigationController!.addListener(_handleNavigationChange);
    }
    _applyRequestedCategory(notify: false);
  }

  void _handleNavigationChange() {
    if (!mounted) return;
    _applyRequestedCategory(notify: true);
  }

  void _applyRequestedCategory({required bool notify}) {
    final requested = _navigationController?.consumeRequestedSettingsCategory();
    if (requested == null || requested == _selectedCategory) return;
    if (notify) {
      _selectCategory(requested);
    } else {
      _selectedCategory = requested;
    }
  }

  @override
  void dispose() {
    _navigationController?.removeListener(_handleNavigationChange);
    _delimiterDraftController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _selectCategory(SettingsCategory category) {
    if (_selectedCategory == category) return;
    final nextDirection = category.index > _selectedCategory.index ? 1 : -1;
    setState(() {
      _transitionDirection = nextDirection;
      _selectedCategory = category;
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final categoryItems = <CategoryTabItem<SettingsCategory>>[
      CategoryTabItem(
        value: SettingsCategory.general,
        icon: Icons.tune,
        label: l10n.generalSettings,
      ),
      CategoryTabItem(
        value: SettingsCategory.appearance,
        icon: Icons.palette_outlined,
        label: l10n.appearance,
      ),
      CategoryTabItem(
        value: SettingsCategory.rename,
        icon: Icons.drive_file_rename_outline,
        label: l10n.renameSettings,
      ),
      CategoryTabItem(
        value: SettingsCategory.transcode,
        icon: Icons.transform,
        label: l10n.transcodeSettings,
      ),
      CategoryTabItem(
        value: SettingsCategory.lyrics,
        icon: Icons.lyrics_outlined,
        label: l10n.lyricsSettings,
      ),
    ];

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLarge,
              AppConstants.spacingLarge,
              AppConstants.spacingLarge,
              AppConstants.spacingMedium,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.dialogMaxWidth,
                ),
                child: CategoryTabBar<SettingsCategory>(
                  items: categoryItems,
                  selectedValue: _selectedCategory,
                  onChanged: _selectCategory,
                  scrollLeftTooltip: l10n.scrollTabsLeft,
                  scrollRightTooltip: l10n.scrollTabsRight,
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spacingLarge,
                AppConstants.spacingSmall,
                AppConstants.spacingLarge,
                AppConstants.spacingLarge,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppConstants.dialogMaxWidth,
                  ),
                  child: ClipRect(
                    child: AnimatedSwitcher(
                      duration: disableAnimations
                          ? Duration.zero
                          : AppConstants.settingsTabTransitionDuration,
                      reverseDuration: disableAnimations
                          ? Duration.zero
                          : AppConstants.settingsTabReverseTransitionDuration,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) {
                        return Stack(
                          alignment: Alignment.topCenter,
                          children: [...previousChildren, ?currentChild],
                        );
                      },
                      transitionBuilder: (child, animation) {
                        if (disableAnimations) return child;
                        final isIncoming =
                            child.key == ValueKey(_selectedCategory);
                        final horizontalOffset = isIncoming
                            ? _transitionDirection *
                                  AppConstants.pageTransitionSlideOffset
                            : -_transitionDirection *
                                  AppConstants.pageTransitionSlideOffset;
                        final slide = Tween<Offset>(
                          begin: Offset(horizontalOffset, 0),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(position: slide, child: child),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(_selectedCategory),
                        child: _buildCategoryContent(l10n),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryContent(AppLocalizations l10n) {
    return switch (_selectedCategory) {
      SettingsCategory.general => _SettingsCard(
        title: l10n.generalSettings,
        children: const [GeneralSettings()],
      ),
      SettingsCategory.appearance => _SettingsCard(
        title: l10n.appearance,
        children: const [
          _ThemeModeSelector(),
          SizedBox(height: AppConstants.spacingLarge),
          ThemeColorSelector(),
          SizedBox(height: AppConstants.spacingLarge),
          FontFamilySelector(),
        ],
      ),
      SettingsCategory.rename => _SettingsCard(
        title: l10n.renameSettings,
        children: [
          RenameSettings(delimiterDraftController: _delimiterDraftController),
        ],
      ),
      SettingsCategory.transcode => _SettingsCard(
        title: l10n.transcodeSettings,
        children: const [TranscodeSettings()],
      ),
      SettingsCategory.lyrics => _SettingsCard(
        title: l10n.lyricsSettings,
        children: const [LyricsSettings()],
      ),
    };
  }
}

class _SettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMedium),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppConstants.spacingMedium),
          ...children,
        ],
      ),
    );
  }
}

class _ThemeModeSelector extends StatelessWidget {
  const _ThemeModeSelector();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final themeController = context.watch<ThemeController>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.themeMode,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: AppConstants.spacingMediumSmall),
        Row(
          children: [
            Expanded(
              child: _ThemeModeOption(
                icon: Icons.light_mode,
                label: l10n.switchToLight,
                isSelected: themeController.themeMode == ThemeMode.light,
                onTap: () => context.read<ThemeController>().setThemeMode(
                  ThemeMode.light,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: _ThemeModeOption(
                icon: Icons.dark_mode,
                label: l10n.switchToDark,
                isSelected: themeController.themeMode == ThemeMode.dark,
                onTap: () => context.read<ThemeController>().setThemeMode(
                  ThemeMode.dark,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: _ThemeModeOption(
                icon: Icons.brightness_auto,
                label: l10n.followSystem,
                isSelected: themeController.themeMode == ThemeMode.system,
                onTap: () => context.read<ThemeController>().setThemeMode(
                  ThemeMode.system,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ThemeModeOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeModeOption({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SelectableCard(
      isSelected: isSelected,
      isActive: isSelected,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppConstants.spacingMedium,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppConstants.spacingSmall),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? scheme.primary : scheme.onSurface,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
