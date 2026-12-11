import 'package:flutter/material.dart';

import '../../constants.dart';
import 'menu_check_icon.dart';
import 'sort_filter_buttons.dart';

/// Compact Material 3 selector backed by [MenuAnchor].
///
/// Opens a clean anchored menu directly below the trigger button instead of
/// the legacy Material 2 covering `DropdownButton` popup.
class AppMenuSelector<T> extends StatefulWidget {
  const AppMenuSelector({
    super.key,
    required this.value,
    required this.options,
    required this.onSelected,
    this.enabled = true,
    this.leadingIcon,
    this.tooltip,
  });

  final T value;
  final List<MenuOption<T>> options;
  final ValueChanged<T> onSelected;
  final bool enabled;
  final Widget? leadingIcon;
  final String? tooltip;

  @override
  State<AppMenuSelector<T>> createState() => _AppMenuSelectorState<T>();
}

class _AppMenuSelectorState<T> extends State<AppMenuSelector<T>> {
  final MenuController _controller = MenuController();

  @override
  void didUpdateWidget(covariant AppMenuSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _controller.isOpen) {
      _controller.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLabel = widget.options
        .cast<MenuOption<T>?>()
        .firstWhere((o) => o?.value == widget.value, orElse: () => null)
        ?.label;

    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 4),
      menuChildren: widget.options
          .map(
            (option) => MenuItemButton(
              onPressed: widget.enabled
                  ? () => widget.onSelected(option.value)
                  : null,
              leadingIcon: MenuCheckIcon(
                selected: option.value == widget.value,
              ),
              child: Text(option.label),
            ),
          )
          .toList(),
      builder: (context, controller, child) {
        final button = OutlinedButton(
          onPressed: widget.enabled
              ? () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                }
              : null,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMediumSmall,
              vertical: AppConstants.spacingSmall,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.leadingIcon != null) ...[
                widget.leadingIcon!,
                const SizedBox(width: AppConstants.spacingExtraSmall),
              ],
              Flexible(
                child: Text(
                  currentLabel ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppConstants.spacingExtraSmall),
              const Icon(
                Icons.keyboard_arrow_down,
                size: AppConstants.iconSizeMedium,
              ),
            ],
          ),
        );

        if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
          return Tooltip(message: widget.tooltip!, child: button);
        }
        return button;
      },
    );
  }
}
