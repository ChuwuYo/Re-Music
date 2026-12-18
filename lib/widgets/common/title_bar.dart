import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';

class BragiMintTitleBar extends StatefulWidget {
  const BragiMintTitleBar({super.key, required this.title});

  final String title;

  @override
  State<BragiMintTitleBar> createState() => _BragiMintTitleBarState();
}

class _BragiMintTitleBarState extends State<BragiMintTitleBar>
    with WindowListener {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    if (AppConstants.usesCustomWindowChrome) {
      windowManager.addListener(this);
      _syncWindowState();
    }
  }

  @override
  void dispose() {
    if (AppConstants.usesCustomWindowChrome) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  Future<void> _syncWindowState() async {
    if (!AppConstants.usesCustomWindowChrome) return;
    final maximized = await windowManager.isMaximized();
    if (!mounted) return;
    setState(() => _isMaximized = maximized);
  }

  @override
  void onWindowMaximize() {
    if (!mounted) return;
    setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (!mounted) return;
    setState(() => _isMaximized = false);
  }

  @override
  void onWindowRestore() {
    _syncWindowState();
  }

  Future<void> _toggleMaximize() async {
    if (!AppConstants.usesCustomWindowChrome) return;
    if (_isMaximized) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    await _syncWindowState();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.titleSmall;
    final canUseWindowControls = AppConstants.usesCustomWindowChrome;

    return Material(
      color: scheme.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
        ),
        child: SizedBox(
          height: AppConstants.titleBarHeight,
          child: Row(
            children: [
              Expanded(
                child: DragToMoveArea(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: canUseWindowControls ? _toggleMaximize : null,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: AppConstants.titleBarLeftPadding,
                        right: AppConstants.titleBarRightPadding,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/images/Logos/1024.png',
                              width: AppConstants.titleBarLogoWidth,
                              height: AppConstants.titleBarLogoHeight,
                              filterQuality: FilterQuality.medium,
                            ),
                            const SizedBox(
                              width: AppConstants.titleBarIconSpacing,
                            ),
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (canUseWindowControls) ...[
                IconButton(
                  tooltip: l10n?.windowMinimize,
                  onPressed: () => windowManager.minimize(),
                  icon: const Icon(
                    Icons.remove,
                    size: AppConstants.iconSizeMedium,
                  ),
                ),
                IconButton(
                  tooltip: _isMaximized
                      ? l10n?.windowRestore
                      : l10n?.windowMaximize,
                  onPressed: _toggleMaximize,
                  icon: Icon(
                    _isMaximized ? Icons.filter_none : Icons.crop_square,
                    size: AppConstants.iconSizeSmall,
                  ),
                ),
                IconButton(
                  tooltip: l10n?.close,
                  onPressed: () => windowManager.close(),
                  style: ButtonStyle(
                    shape: const WidgetStatePropertyAll(
                      RoundedRectangleBorder(),
                    ),
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) return null;
                      if (states.contains(WidgetState.pressed)) {
                        return AppConstants.titleBarClosePressedColor;
                      }
                      if (states.contains(WidgetState.hovered)) {
                        return AppConstants.titleBarCloseHoverColor;
                      }
                      return null;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) return null;
                      if (states.contains(WidgetState.hovered) ||
                          states.contains(WidgetState.pressed)) {
                        return Colors.white;
                      }
                      return null;
                    }),
                  ),
                  icon: const Icon(
                    Icons.close,
                    size: AppConstants.iconSizeMedium,
                  ),
                ),
                const SizedBox(width: AppConstants.titleBarRightMargin),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
