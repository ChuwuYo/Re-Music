import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/audio_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/lyrics_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transcode_provider.dart';
import 'menu_check_icon.dart';

/// 左侧竖向工具栏：支持展开（图标+文字）和收起（仅图标）两种状态。
/// 窗口宽度小于 [AppConstants.sidebarAutoCollapseWidth] 时自动收起。
class LeftSidebar extends StatefulWidget {
  const LeftSidebar({super.key});

  @override
  State<LeftSidebar> createState() => _LeftSidebarState();
}

class _LeftSidebarState extends State<LeftSidebar> {
  static const double _collapsedWidth = 56.0;
  static const double _expandedWidth = 220.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final localeController = context.watch<LocaleController>();
    final themeController = context.watch<ThemeController>();
    final navController = context.watch<NavigationController>();
    final currentPage = navController.currentPage;
    final userWantsExpanded = navController.sidebarExpanded;

    // 响应式：订阅窗口宽度变化，宽度不足时自动收起
    final windowWidth = MediaQuery.sizeOf(context).width;
    final expanded =
        userWantsExpanded &&
        windowWidth >= AppConstants.sidebarAutoCollapseWidth;
    // 用户想展开但窗口太窄：需要给出视觉提示
    final forcedCollapsed = userWantsExpanded && !expanded;

    void toggleSidebar() {
      context.read<NavigationController>().setSidebarExpanded(
        !userWantsExpanded,
      );
    }

    return ClipRect(
      child: AnimatedContainer(
        duration: AppConstants.defaultAnimationDuration,
        curve: Curves.easeInOut,
        width: expanded ? _expandedWidth : _collapsedWidth,
        child: SizedBox(
          width: _expandedWidth,
          child: Material(
            color: scheme.surfaceContainerLow,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 折叠/展开按钮 ──────────────────────────────────
                  forcedCollapsed
                      ? Tooltip(
                          message: l10n.sidebarTooNarrow,
                          child: _SidebarItem(
                            icon: expanded ? Icons.menu_open : Icons.menu,
                            label: expanded
                                ? l10n.sidebarCollapse
                                : l10n.sidebarExpand,
                            expanded: expanded,
                            showLabel: false,
                            showBadge: forcedCollapsed,
                            onPressed: toggleSidebar,
                          ),
                        )
                      : _SidebarItem(
                          icon: expanded ? Icons.menu_open : Icons.menu,
                          label: expanded
                              ? l10n.sidebarCollapse
                              : l10n.sidebarExpand,
                          expanded: expanded,
                          showLabel: false,
                          showBadge: forcedCollapsed,
                          onPressed: toggleSidebar,
                        ),

                  const Divider(height: 1, indent: 8, endIndent: 8),

                  // ── 主页按钮 ───────────────────────────────────
                  _SidebarItem(
                    icon: currentPage == AppPage.home
                        ? Icons.home
                        : Icons.home_outlined,
                    label: l10n.navHome,
                    expanded: expanded,
                    isActive: currentPage == AppPage.home,
                    onPressed: () => context
                        .read<NavigationController>()
                        .navigateTo(AppPage.home),
                  ),

                  _SidebarItem(
                    icon: Icons.graphic_eq,
                    label: l10n.navTranscode,
                    expanded: expanded,
                    isActive: currentPage == AppPage.transcode,
                    onPressed: () => context
                        .read<NavigationController>()
                        .navigateTo(AppPage.transcode),
                  ),

                  _SidebarItem(
                    icon: currentPage == AppPage.lyrics
                        ? Icons.lyrics
                        : Icons.lyrics_outlined,
                    label: l10n.navLyrics,
                    expanded: expanded,
                    isActive: currentPage == AppPage.lyrics,
                    onPressed: () => context
                        .read<NavigationController>()
                        .navigateTo(AppPage.lyrics),
                  ),

                  const Spacer(),

                  const Divider(height: 1, indent: 8, endIndent: 8),

                  // ── 设置按钮 ───────────────────────────────────
                  _SidebarItem(
                    icon: currentPage == AppPage.settings
                        ? Icons.settings
                        : Icons.settings_outlined,
                    label: l10n.navSettings,
                    expanded: expanded,
                    isActive: currentPage == AppPage.settings,
                    onPressed: () => context
                        .read<NavigationController>()
                        .navigateTo(AppPage.settings),
                  ),

                  // ── 语言菜单 ───────────────────────────────────────
                  _SidebarMenuAnchor(
                    icon: Icons.language,
                    label: l10n.language,
                    expanded: expanded,
                    menuAnchorAlignment: AlignmentDirectional.topEnd,
                    menuChildren: [
                      MenuItemButton(
                        onPressed: () =>
                            context.read<LocaleController>().setLocale(null),
                        leadingIcon: MenuCheckIcon(
                          selected: localeController.locale == null,
                        ),
                        child: Text(l10n.followSystem),
                      ),
                      MenuItemButton(
                        onPressed: () => context
                            .read<LocaleController>()
                            .setLocale(const Locale('zh')),
                        leadingIcon: MenuCheckIcon(
                          selected:
                              localeController.locale?.languageCode == 'zh',
                        ),
                        child: Text(l10n.chinese),
                      ),
                      MenuItemButton(
                        onPressed: () => context
                            .read<LocaleController>()
                            .setLocale(const Locale('en')),
                        leadingIcon: MenuCheckIcon(
                          selected:
                              localeController.locale?.languageCode == 'en',
                        ),
                        child: Text(l10n.english),
                      ),
                    ],
                  ),

                  // ── 主题模式切换 ───────────────────────────────────
                  _SidebarItem(
                    icon: switch (themeController.themeMode) {
                      ThemeMode.light => Icons.light_mode,
                      ThemeMode.dark => Icons.dark_mode,
                      ThemeMode.system => Icons.brightness_auto,
                    },
                    label: switch (themeController.themeMode) {
                      ThemeMode.light => l10n.switchToLight,
                      ThemeMode.dark => l10n.switchToDark,
                      ThemeMode.system => l10n.followSystem,
                    },
                    expanded: expanded,
                    onPressed: () =>
                        context.read<ThemeController>().toggleThemeMode(),
                  ),

                  // ── 清空列表 ───────────────────────────────────────
                  Consumer3<AudioProvider, TranscodeProvider, LyricsProvider>(
                    builder:
                        (
                          context,
                          audioProvider,
                          transcodeProvider,
                          lyricsProvider,
                          child,
                        ) {
                          final canClear = switch (currentPage) {
                            AppPage.transcode =>
                              transcodeProvider.totalFilesCount > 0 &&
                                  !transcodeProvider.isBusy,
                            AppPage.lyrics =>
                              lyricsProvider.totalFilesCount > 0 &&
                                  !lyricsProvider.isBusy,
                            AppPage.home =>
                              audioProvider.totalFilesCount > 0 &&
                                  !audioProvider.isProcessing,
                            AppPage.settings => false,
                          };
                          return _SidebarItem(
                            icon: Icons.delete_sweep_outlined,
                            label: l10n.clearList,
                            expanded: expanded,
                            onPressed: !canClear
                                ? null
                                : () async {
                                    switch (currentPage) {
                                      case AppPage.transcode:
                                        await transcodeProvider.clearItems();
                                      case AppPage.lyrics:
                                        lyricsProvider.clearItems();
                                      case AppPage.home:
                                        await audioProvider.clearFiles();
                                      case AppPage.settings:
                                        break;
                                    }
                                  },
                          );
                        },
                  ),

                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 私有辅助 Widget
// ---------------------------------------------------------------------------

/// 普通可点击侧边栏项，支持可选 Badge 点标记。
class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool expanded;
  final bool showLabel;
  final bool showBadge;
  final bool isActive;
  final VoidCallback? onPressed;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.expanded,
    required this.onPressed,
    this.showLabel = true,
    this.showBadge = false,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showText = expanded && showLabel;
    final activeBg = isActive ? scheme.secondaryContainer : null;
    final activeFg = isActive ? scheme.onSecondaryContainer : null;

    Widget iconWidget = Icon(icon);
    if (showBadge) {
      iconWidget = Badge(
        smallSize: 6,
        backgroundColor: scheme.primary,
        child: iconWidget,
      );
    }

    if (!showText) {
      return SizedBox(
        height: 48,
        width: double.infinity,
        child: IconButton(
          icon: iconWidget,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            shape: const RoundedRectangleBorder(),
            backgroundColor: activeBg,
            foregroundColor: activeFg,
          ),
        ),
      );
    }

    return SizedBox(
      height: 48,
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(),
          backgroundColor: activeBg,
          foregroundColor: activeFg,
        ),
        child: Row(
          children: [
            iconWidget,
            const SizedBox(width: 14),
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// 带弹出菜单的侧边栏项
class _SidebarMenuAnchor extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool expanded;
  final AlignmentGeometry menuAnchorAlignment;
  final List<Widget> menuChildren;

  const _SidebarMenuAnchor({
    required this.icon,
    required this.label,
    required this.expanded,
    required this.menuChildren,
    this.menuAnchorAlignment = AlignmentDirectional.topEnd,
  });

  @override
  State<_SidebarMenuAnchor> createState() => _SidebarMenuAnchorState();
}

class _SidebarMenuAnchorState extends State<_SidebarMenuAnchor> {
  final MenuController _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    void onTap() {
      if (_menuController.isOpen) {
        _menuController.close();
      } else {
        _menuController.open();
      }
    }

    return MenuAnchor(
      controller: _menuController,
      menuChildren: widget.menuChildren,
      style: MenuStyle(alignment: widget.menuAnchorAlignment),
      builder: (context, controller, child) {
        if (!widget.expanded) {
          return SizedBox(
            height: 48,
            width: double.infinity,
            child: IconButton(
              icon: Icon(widget.icon),
              onPressed: onTap,
              style: IconButton.styleFrom(
                shape: const RoundedRectangleBorder(),
              ),
            ),
          );
        }

        return SizedBox(
          height: 48,
          width: double.infinity,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: const RoundedRectangleBorder(),
            ),
            child: Row(
              children: [
                Icon(widget.icon),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(widget.label, overflow: TextOverflow.ellipsis),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}
