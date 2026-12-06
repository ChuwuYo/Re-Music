import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../constants.dart';
import 'selectable_card.dart';

@immutable
class CategoryTabItem<T> {
  final T value;
  final IconData icon;
  final String label;

  const CategoryTabItem({
    required this.value,
    required this.icon,
    required this.label,
  });
}

/// 适用于桌面端的单行水平分类标签栏。
///
/// 当选项数量超出容器宽度时，自动提供左右滚动按钮、边缘渐隐提示、
/// 鼠标滚轮横向滚动以及选中项自动滚入视野，避免鼠标拖拽滚动的生硬体验。
class CategoryTabBar<T> extends StatefulWidget {
  final List<CategoryTabItem<T>> items;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final String? scrollLeftTooltip;
  final String? scrollRightTooltip;

  const CategoryTabBar({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onChanged,
    this.scrollLeftTooltip,
    this.scrollRightTooltip,
  });

  @override
  State<CategoryTabBar<T>> createState() => _CategoryTabBarState<T>();
}

class _CategoryTabBarState<T> extends State<CategoryTabBar<T>> {
  static const double _scrollEpsilon = 0.5;

  final ScrollController _scrollController = ScrollController();
  final Map<T, GlobalKey> _itemKeys = {};
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  @override
  void initState() {
    super.initState();
    _syncItemKeys();
    _scrollController.addListener(_updateScrollState);
    _schedulePostFrameUpdate(revealSelected: true);
  }

  @override
  void didUpdateWidget(covariant CategoryTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncItemKeys();
    _schedulePostFrameUpdate(
      revealSelected: oldWidget.selectedValue != widget.selectedValue,
    );
  }

  void _syncItemKeys() {
    final values = widget.items.map((item) => item.value).toSet();
    _itemKeys.removeWhere((value, _) => !values.contains(value));
    for (final item in widget.items) {
      _itemKeys.putIfAbsent(item.value, GlobalKey.new);
    }
  }

  void _schedulePostFrameUpdate({bool revealSelected = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateScrollState();
      if (revealSelected) {
        _revealSelectedItem();
      }
    });
  }

  void _revealSelectedItem() {
    final itemContext = _itemKeys[widget.selectedValue]?.currentContext;
    if (itemContext == null || !mounted) return;

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    Scrollable.ensureVisible(
      itemContext,
      duration: disableAnimations
          ? Duration.zero
          : AppConstants.settingsTabTransitionDuration,
      curve: Curves.easeOutCubic,
      alignment: 0.5,
    );
  }

  void _updateScrollState() {
    if (!_scrollController.hasClients || !mounted) return;
    final position = _scrollController.position;
    final canScrollLeft =
        position.pixels > position.minScrollExtent + _scrollEpsilon;
    final canScrollRight =
        position.pixels < position.maxScrollExtent - _scrollEpsilon;
    if (canScrollLeft == _canScrollLeft && canScrollRight == _canScrollRight) {
      return;
    }
    setState(() {
      _canScrollLeft = canScrollLeft;
      _canScrollRight = canScrollRight;
    });
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        !_scrollController.hasClients ||
        _scrollController.position.maxScrollExtent <= _scrollEpsilon) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (
      PointerSignalEvent resolvedEvent,
    ) {
      if (resolvedEvent is! PointerScrollEvent ||
          !_scrollController.hasClients) {
        return;
      }
      final delta = resolvedEvent.scrollDelta.dx != 0
          ? resolvedEvent.scrollDelta.dx
          : resolvedEvent.scrollDelta.dy;
      final position = _scrollController.position;
      final target = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() > _scrollEpsilon) {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _scrollBy(double offset) {
    if (!_scrollController.hasClients || !mounted) return;
    final position = _scrollController.position;
    final target = (position.pixels + offset).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() <= _scrollEpsilon) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _scrollController.jumpTo(target);
      return;
    }
    _scrollController.animateTo(
      target,
      duration: AppConstants.settingsTabTransitionDuration,
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildScrollButton({
    required IconData icon,
    required String? tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, size: AppConstants.iconSizeNotice),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
    );
  }

  Widget _buildScrollView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _schedulePostFrameUpdate();
        return false;
      },
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppConstants.spacingSmall),
                  _buildTabCard(widget.items[i], scheme),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabCard(CategoryTabItem<T> item, ColorScheme scheme) {
    final isSelected = item.value == widget.selectedValue;
    final iconColor = isSelected ? scheme.primary : scheme.onSurfaceVariant;

    return SelectableCard(
      key: _itemKeys[item.value],
      isSelected: isSelected,
      isActive: isSelected,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMedium,
        vertical: AppConstants.spacingSmall,
      ),
      onTap: () => widget.onChanged(item.value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(item.icon, size: AppConstants.iconSizeMedium, color: iconColor),
          const SizedBox(width: AppConstants.spacingSmall),
          Text(
            item.label,
            style: TextStyle(
              color: isSelected ? scheme.primary : scheme.onSurface,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _applyEdgeFade(Widget child) {
    if (!_canScrollLeft && !_canScrollRight) return child;

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        if (bounds.width <= 0) {
          return const LinearGradient(
            colors: [Colors.white, Colors.white],
          ).createShader(bounds);
        }
        final fadeStop = (AppConstants.categoryTabEdgeFadeWidth / bounds.width)
            .clamp(0.0, 0.25);
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            _canScrollLeft ? Colors.transparent : Colors.white,
            Colors.white,
            Colors.white,
            _canScrollRight ? Colors.transparent : Colors.white,
          ],
          stops: [
            0.0,
            _canScrollLeft ? fadeStop : 0.0,
            _canScrollRight ? 1.0 - fadeStop : 1.0,
            1.0,
          ],
        ).createShader(bounds);
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (_canScrollLeft) ...[
          _buildScrollButton(
            icon: Icons.chevron_left,
            tooltip: widget.scrollLeftTooltip,
            onPressed: () => _scrollBy(-AppConstants.categoryTabScrollStep),
          ),
          const SizedBox(width: AppConstants.spacingExtraSmall),
        ],
        Expanded(child: _applyEdgeFade(_buildScrollView(context))),
        if (_canScrollRight) ...[
          const SizedBox(width: AppConstants.spacingExtraSmall),
          _buildScrollButton(
            icon: Icons.chevron_right,
            tooltip: widget.scrollRightTooltip,
            onPressed: () => _scrollBy(AppConstants.categoryTabScrollStep),
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollState);
    _scrollController.dispose();
    super.dispose();
  }
}
