import 'package:flutter/material.dart';

import '../../constants.dart';

class SelectableCard extends StatelessWidget {
  final bool isSelected;
  final bool isActive;
  final String? hint;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Widget child;

  const SelectableCard({
    super.key,
    required this.isSelected,
    this.isActive = false,
    this.hint,
    this.padding = const EdgeInsets.all(AppConstants.spacingMediumSmall),
    this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLockedSelected = onTap == null && isSelected;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        child: Semantics(
          selected: isSelected,
          button: onTap != null,
          enabled: onTap != null,
          hint: hint,
          // 描边走 foreground：视觉上加宽，但不参与尺寸计算，避免选中态挤动布局。
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
              border: Border.all(
                color: isLockedSelected
                    ? scheme.outlineVariant
                    : isSelected
                    ? scheme.primary
                    : scheme.outlineVariant,
                width: isLockedSelected
                    ? 1
                    : isActive
                    ? 2
                    : 1,
              ),
            ),
            child: Ink(
              padding: padding,
              decoration: BoxDecoration(
                color: isLockedSelected
                    ? scheme.surfaceContainerHighest.withValues(alpha: 0.45)
                    : isSelected
                    ? scheme.primary.withValues(alpha: isActive ? 0.22 : 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  AppConstants.borderRadiusMedium,
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
