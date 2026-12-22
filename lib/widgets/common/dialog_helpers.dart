import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// Defers initial dialog work until the route's opening transition finishes.
mixin DeferredDialogLoadMixin<T extends StatefulWidget> on State<T> {
  bool _initialLoadScheduled = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;

  void runDeferredInitialLoad();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialLoadScheduled) return;
    _initialLoadScheduled = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) runDeferredInitialLoad();
      });
      return;
    }
    _routeAnimation = animation;
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      _detachRouteListener();
      if (mounted) runDeferredInitialLoad();
    }

    _routeStatusListener = listener;
    animation.addStatusListener(listener);
  }

  void _detachRouteListener() {
    final listener = _routeStatusListener;
    if (listener != null) {
      _routeAnimation?.removeStatusListener(listener);
      _routeStatusListener = null;
      _routeAnimation = null;
    }
  }

  @override
  void dispose() {
    _detachRouteListener();
    super.dispose();
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String content,
  required String cancelLabel,
  required String confirmLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<bool> confirmDiscardLyricChanges(
  BuildContext context,
  AppLocalizations l10n,
) => showConfirmDialog(
  context,
  title: l10n.lyricsDiscardChangesTitle,
  content: l10n.lyricsDiscardChangesMessage,
  cancelLabel: l10n.lyricsKeepEditing,
  confirmLabel: l10n.lyricsDiscardAction,
);

Future<bool> confirmOverwriteSharedSidecar(
  BuildContext context,
  AppLocalizations l10n,
  String fileName,
) => showConfirmDialog(
  context,
  title: l10n.coverSidecarSharedConfirmTitle,
  content: l10n.coverSidecarSharedConfirmBody(fileName),
  cancelLabel: l10n.cancel,
  confirmLabel: l10n.confirm,
);
