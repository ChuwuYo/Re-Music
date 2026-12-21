import 'package:flutter/material.dart';

import '../../constants.dart';
import 'floating_panel_surface.dart';

/// 悬浮进度面板：文案由调用方给，进度为 null 时显示 indeterminate。
class FloatingProgressPanel extends StatelessWidget {
  const FloatingProgressPanel({
    super.key,
    required this.label,
    required this.progress,
    this.onCancel,
    this.cancelTooltip,
  });

  final String label;
  final double? progress;
  final VoidCallback? onCancel;
  final String? cancelTooltip;

  @override
  Widget build(BuildContext context) {
    return FloatingPanelSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMedium,
          vertical: AppConstants.spacingMediumSmall,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppConstants.progressPanelMinWidth,
            maxWidth: AppConstants.progressPanelMaxWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onCancel != null) ...[
                    const SizedBox(width: AppConstants.spacingSmall),
                    IconButton(
                      tooltip: cancelTooltip,
                      onPressed: onCancel,
                      icon: const Icon(
                        Icons.close,
                        size: AppConstants.iconSizeSmall,
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppConstants.spacingSmall),
              LinearProgressIndicator(
                value: progress,
                borderRadius: BorderRadius.circular(
                  AppConstants.progressBorderRadius,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
