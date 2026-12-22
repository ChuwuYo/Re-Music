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

/// Renders a wrapping group of single-select [SelectableCard] chips.
class SelectableOptionChips<T> extends StatelessWidget {
  const SelectableOptionChips({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
    this.runSpacing = AppConstants.spacingSmall,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppConstants.spacingMedium,
      vertical: AppConstants.spacingSmall,
    ),
    this.textStyle,
    this.selectedFontWeight = FontWeight.w500,
    this.enabled = true,
  });

  final Iterable<T> values;
  final T? selected;
  final String Function(T value) labelBuilder;
  final ValueChanged<T> onSelected;
  final double runSpacing;
  final EdgeInsetsGeometry padding;
  final TextStyle? textStyle;
  final FontWeight selectedFontWeight;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseStyle = textStyle ?? const TextStyle();
    return Wrap(
      spacing: AppConstants.spacingSmall,
      runSpacing: runSpacing,
      children: [
        for (final value in values)
          Builder(
            builder: (_) {
              final isSelected = value == selected;
              return SelectableCard(
                isSelected: isSelected,
                isActive: isSelected,
                padding: padding,
                onTap: enabled ? () => onSelected(value) : null,
                child: Text(
                  labelBuilder(value),
                  style: baseStyle.copyWith(
                    color: isSelected ? scheme.primary : scheme.onSurface,
                    fontWeight: isSelected
                        ? selectedFontWeight
                        : FontWeight.normal,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
