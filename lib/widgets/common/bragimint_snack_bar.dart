import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../providers/navigation_provider.dart';

class _ToastHandle {
  _ToastHandle(this.entry);

  final OverlayEntry entry;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    entry.remove();
    entry.dispose();
  }
}

class BragiMintSnackBar {
  BragiMintSnackBar._();

  static _ToastHandle? _activeHandle;

  @visibleForTesting
  static void dismissCurrent() {
    final handle = _activeHandle;
    _activeHandle = null;
    handle?.dispose();
  }

  static void showFloating(
    BuildContext context, {
    required String message,
    Duration duration = AppConstants.snackBarDefaultDuration,
    bool showCloseIcon = true,
    bool clearPrevious = true,
    bool adaptiveHorizontalMargin = false,
    double horizontalMargin = AppConstants.snackBarDefaultHorizontalMargin,
    double bottomMargin = AppConstants.snackBarDefaultBottomMargin,
    bool? coversWindow,
  }) {
    if (clearPrevious) dismissCurrent();

    final overlay = Overlay.of(context, rootOverlay: true);
    NavigationController? navigation;
    try {
      navigation = context.read<NavigationController>();
    } on ProviderNotFoundException {
      navigation = null;
    }
    final effectiveCoversWindow =
        coversWindow ?? ModalRoute.of(context) is PopupRoute;
    late final _ToastHandle handle;
    final entry = OverlayEntry(
      builder: (context) => _BragiMintToastOverlay(
        message: message,
        duration: duration,
        showCloseIcon: showCloseIcon,
        adaptiveHorizontalMargin: adaptiveHorizontalMargin,
        horizontalMargin: horizontalMargin,
        bottomMargin: bottomMargin,
        navigation: navigation,
        coversWindow: effectiveCoversWindow,
        handle: handle,
        onDismiss: () {
          if (identical(_activeHandle, handle)) {
            _activeHandle = null;
          }
          handle.dispose();
        },
      ),
    );
    handle = _ToastHandle(entry);
    _activeHandle = handle;
    overlay.insert(entry);
  }
}

class _BragiMintToastOverlay extends StatefulWidget {
  final String message;
  final Duration duration;
  final bool showCloseIcon;
  final bool adaptiveHorizontalMargin;
  final double horizontalMargin;
  final double bottomMargin;
  final NavigationController? navigation;
  final bool coversWindow;
  final VoidCallback onDismiss;
  final _ToastHandle handle;

  const _BragiMintToastOverlay({
    required this.handle,
    required this.message,
    required this.duration,
    required this.showCloseIcon,
    required this.adaptiveHorizontalMargin,
    required this.horizontalMargin,
    required this.bottomMargin,
    required this.navigation,
    required this.coversWindow,
    required this.onDismiss,
  });

  @override
  State<_BragiMintToastOverlay> createState() => _BragiMintToastOverlayState();
}

class _BragiMintToastOverlayState extends State<_BragiMintToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );
  late final Animation<Offset> _offset = Tween<Offset>(
    begin: const Offset(0, 0.2),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  Timer? _timer;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_dismissing || !mounted || widget.handle.isDisposed) return;
    _dismissing = true;
    _timer?.cancel();
    await _controller.reverse();
    if (mounted && !widget.handle.isDisposed) {
      widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    if (identical(BragiMintSnackBar._activeHandle, widget.handle)) {
      BragiMintSnackBar._activeHandle = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final snackTheme = theme.snackBarTheme;
    final mediaSize = MediaQuery.sizeOf(context);
    final navigation = widget.navigation;
    final leftInset = !widget.coversWindow && navigation != null
        ? (mediaSize.width < AppConstants.sidebarAutoCollapseWidth
              ? AppConstants.sidebarCollapsedWidth
              : (navigation.sidebarExpanded
                    ? AppConstants.sidebarExpandedWidth
                    : AppConstants.sidebarCollapsedWidth))
        : 0.0;
    final availableWidth = (mediaSize.width - leftInset).clamp(
      0.0,
      mediaSize.width,
    );
    final safeMargin = widget.horizontalMargin.clamp(0.0, availableWidth / 2);
    final maxAllowedWidth = (availableWidth - safeMargin * 2).clamp(
      0.0,
      availableWidth,
    );
    final maxWidth = widget.adaptiveHorizontalMargin
        ? maxAllowedWidth.clamp(0.0, AppConstants.snackBarAdaptiveMaxWidth)
        : maxAllowedWidth;
    final minWidth = widget.adaptiveHorizontalMargin
        ? AppConstants.snackBarAdaptiveMinWidth.clamp(0.0, maxWidth)
        : 0.0;
    final effectiveBottomMargin =
        !widget.coversWindow &&
            availableWidth < AppConstants.snackBarNarrowAvoidanceWidth
        ? widget.bottomMargin + AppConstants.snackBarBottomActionClearance
        : widget.bottomMargin;
    final backgroundColor = snackTheme.backgroundColor ?? scheme.inverseSurface;
    final foregroundColor =
        snackTheme.contentTextStyle?.color ?? scheme.onInverseSurface;
    final textStyle =
        (snackTheme.contentTextStyle ?? theme.textTheme.bodyMedium)?.copyWith(
          color: foregroundColor,
        );

    return Positioned(
      left: leftInset,
      right: 0,
      bottom: effectiveBottomMargin,
      child: IgnorePointer(
        ignoring: _dismissing,
        child: FadeTransition(
          opacity: _opacity,
          child: SlideTransition(
            position: _offset,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: safeMargin),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: minWidth,
                    maxWidth: maxWidth,
                  ),
                  child: Material(
                    color: backgroundColor,
                    elevation: 6,
                    borderRadius: BorderRadius.circular(
                      AppConstants.borderRadiusMedium,
                    ),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: AppConstants.spacingMedium,
                        end: widget.showCloseIcon
                            ? AppConstants.spacingExtraSmall
                            : AppConstants.spacingMedium,
                        top: AppConstants.spacingMediumSmall,
                        bottom: AppConstants.spacingMediumSmall,
                      ),
                      child: Row(
                        mainAxisSize: widget.adaptiveHorizontalMargin
                            ? MainAxisSize.min
                            : MainAxisSize.max,
                        children: [
                          Flexible(
                            child: Text(widget.message, style: textStyle),
                          ),
                          if (widget.showCloseIcon) ...[
                            const SizedBox(width: AppConstants.spacingSmall),
                            IconButton(
                              onPressed: _dismiss,
                              icon: Icon(
                                Icons.close,
                                size: AppConstants.iconSizeMedium,
                                color:
                                    snackTheme.closeIconColor ??
                                    foregroundColor,
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
