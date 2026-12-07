import 'package:flutter/material.dart';

import '../../constants.dart';

/// 设置项通用标题头：主标题 + 低对比度悬停提示图标 + 可选右侧操作槽位。
///
/// 将冗长的补充说明收口为悬停（及长按/语义朗读）气泡，保持设置页面简洁清爽。
class SettingItemHeader extends StatefulWidget {
  const SettingItemHeader({
    super.key,
    required this.title,
    this.helpText,
    this.trailing,
    this.titleStyle,
    this.helpMaxWidth = AppConstants.settingHelpTooltipMaxWidth,
  });

  final String title;
  final String? helpText;
  final Widget? trailing;
  final TextStyle? titleStyle;
  final double helpMaxWidth;

  @override
  State<SettingItemHeader> createState() => _SettingItemHeaderState();
}

class _SettingItemHeaderState extends State<SettingItemHeader> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isHighlighted = _isHovered || _isFocused;
    final resolvedTitleStyle =
        widget.titleStyle ??
        theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500);
    final help = widget.helpText?.trim();
    final hasHelp = help != null && help.isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  widget.title,
                  style: resolvedTitleStyle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasHelp) ...[
                const SizedBox(width: AppConstants.spacingExtraSmall + 2),
                Tooltip(
                  richMessage: WidgetSpan(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: widget.helpMaxWidth,
                      ),
                      child: Text(
                        help,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onInverseSurface,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                  triggerMode: TooltipTriggerMode.tap,
                  waitDuration: AppConstants.settingHelpTooltipWaitDuration,
                  preferBelow: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingMediumSmall,
                    vertical: AppConstants.spacingSmall,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.inverseSurface,
                    borderRadius: BorderRadius.circular(
                      AppConstants.borderRadiusMedium,
                    ),
                  ),
                  child: FocusableActionDetector(
                    mouseCursor: SystemMouseCursors.help,
                    onShowHoverHighlight: (hovered) =>
                        setState(() => _isHovered = hovered),
                    onShowFocusHighlight: (focused) =>
                        setState(() => _isFocused = focused),
                    child: Semantics(
                      label: help,
                      child: AnimatedOpacity(
                        duration: disableAnimations
                            ? Duration.zero
                            : AppConstants.fastAnimationDuration,
                        opacity: isHighlighted ? 1.0 : 0.65,
                        child: Icon(
                          Icons.info_outline,
                          size: AppConstants.iconSizeSmall,
                          color: isHighlighted
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (widget.trailing != null) ...[
          const SizedBox(width: AppConstants.spacingSmall),
          widget.trailing!,
        ],
      ],
    );
  }
}
