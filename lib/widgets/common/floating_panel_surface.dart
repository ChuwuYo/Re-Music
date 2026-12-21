import 'package:flutter/material.dart';

import '../../constants.dart';

/// 悬浮面板的统一材质、圆角、描边和阴影。
class FloatingPanelSurface extends StatelessWidget {
  const FloatingPanelSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final radius = BorderRadius.circular(AppConstants.borderRadiusLarge);
    final shadow = scheme.shadow.withValues(
      alpha: brightness == Brightness.dark
          ? AppConstants.floatingPanelShadowDarkAlpha
          : AppConstants.floatingPanelShadowLightAlpha,
    );
    final highlight = Colors.white.withValues(
      alpha: AppConstants.floatingPanelHighlightAlpha,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: shadow,
            blurRadius: AppConstants.shadowBlurRadius,
            offset: Offset(0, AppConstants.shadowOffsetY),
          ),
          if (brightness != Brightness.dark)
            BoxShadow(
              color: highlight,
              blurRadius: AppConstants.highlightBlurRadius,
              offset: Offset(0, AppConstants.highlightOffsetY),
            ),
        ],
      ),
      child: Material(
        type: MaterialType.card,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: scheme.outlineVariant.withValues(
              alpha: AppConstants.floatingPanelBorderAlpha,
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// 悬浮操作栏的统一布局：左侧计数文案 + 右侧主操作按钮。
class FloatingActionPanel extends StatelessWidget {
  const FloatingActionPanel({
    super.key,
    required this.countLabel,
    required this.actionIcon,
    required this.actionLabel,
    required this.onPressed,
  });

  final String countLabel;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FloatingPanelSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMedium,
          vertical: AppConstants.spacingMediumSmall,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                countLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: AppConstants.spacingMedium),
            FilledButton.icon(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.spacingLarge,
                  vertical: AppConstants.spacingMediumSmall,
                ),
              ),
              icon: Icon(actionIcon),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
