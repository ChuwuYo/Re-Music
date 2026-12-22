import 'package:flutter/material.dart';

import '../../constants.dart';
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

/// Shared frame, header, keyword search bar, and 5:6 split-pane layout for
/// online metadata and lyrics search dialogs.
class SearchSplitDialogShell extends StatelessWidget {
  const SearchSplitDialogShell({
    super.key,
    required this.title,
    required this.closeTooltip,
    required this.onClose,
    required this.keywordController,
    required this.keywordHint,
    this.keywordErrorText,
    required this.searchActionLabel,
    required this.isBusy,
    required this.isSearching,
    required this.isKeywordEmpty,
    required this.onSearch,
    this.headerActions = const [],
    this.subHeader,
    required this.resultsPane,
    required this.previewPane,
    required this.footer,
  });

  final String title;
  final String closeTooltip;
  final VoidCallback? onClose;
  final TextEditingController keywordController;
  final String keywordHint;
  final String? keywordErrorText;
  final String searchActionLabel;
  final bool isBusy;
  final bool isSearching;
  final bool isKeywordEmpty;
  final VoidCallback onSearch;
  final List<Widget> headerActions;
  final Widget? subHeader;
  final Widget resultsPane;
  final Widget previewPane;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final paneBorder = BorderSide(
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppConstants.dialogHorizontalPadding),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.metadataDialogMaxWidth,
          maxHeight: AppConstants.metadataDialogMaxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.dialogPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ...headerActions,
                  IconButton(
                    tooltip: closeTooltip,
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: AppConstants.spacingMediumSmall),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: keywordController,
                      enabled: !isBusy,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: keywordHint,
                        errorText: keywordErrorText,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppConstants.borderRadiusMedium,
                          ),
                        ),
                      ),
                      onSubmitted: (_) {
                        if (!isSearching && !isBusy) onSearch();
                      },
                    ),
                  ),
                  const SizedBox(width: AppConstants.spacingSmall),
                  FilledButton.tonalIcon(
                    onPressed: isSearching || isBusy || isKeywordEmpty
                        ? null
                        : onSearch,
                    icon: const Icon(Icons.search),
                    label: Text(searchActionLabel),
                  ),
                ],
              ),
              ?subHeader,
              const SizedBox(height: AppConstants.spacingMedium),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Material(
                        color: scheme.surfaceContainerLow,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppConstants.borderRadiusMedium,
                          ),
                          side: paneBorder,
                        ),
                        child: resultsPane,
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingMedium),
                    Expanded(
                      flex: 6,
                      child: Container(
                        padding: const EdgeInsets.all(
                          AppConstants.spacingMediumSmall,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(
                            AppConstants.borderRadiusMedium,
                          ),
                          border: Border.fromBorderSide(paneBorder),
                        ),
                        child: previewPane,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppConstants.spacingMedium),
              footer,
            ],
          ),
        ),
      ),
    );
  }
}
