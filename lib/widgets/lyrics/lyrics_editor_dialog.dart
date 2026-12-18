import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/lyric_task_item.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/error_message_mapper.dart';
import '../../services/lyrics/lyrics_io_service.dart';
import '../common/app_menu_selector.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/sort_filter_buttons.dart';

enum _LocalLyricSource { embedded, sidecar }

/// Enforces signed integers within `±maxAbs` while remaining prefix-closed
/// during typing (empty, `+`, `-`, and any valid in-range integer prefix).
class _SignedBoundedIntFormatter extends TextInputFormatter {
  _SignedBoundedIntFormatter({required this.maxAbs})
    : _maxDigits = maxAbs.toString().length;

  final int maxAbs;
  final int _maxDigits;
  static final RegExp _pattern = RegExp(r'^[+-]?\d*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty || text == '+' || text == '-') return newValue;
    if (!_pattern.hasMatch(text)) return oldValue;
    final hasSign = text.startsWith('+') || text.startsWith('-');
    if (text.length - (hasSign ? 1 : 0) > _maxDigits) return oldValue;
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < -maxAbs || parsed > maxAbs) return oldValue;
    return newValue;
  }
}

/// 离线查看、编辑、偏移调整与导入保存本地歌词对话框。
class LyricsEditorDialog extends StatefulWidget {
  const LyricsEditorDialog({super.key, required this.item});

  final LyricTaskItem item;

  @override
  State<LyricsEditorDialog> createState() => _LyricsEditorDialogState();
}

class _LyricsEditorDialogState extends State<LyricsEditorDialog> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _offsetController = TextEditingController();
  late final TextInputFormatter _offsetFormatter = _SignedBoundedIntFormatter(
    maxAbs: AppConstants.lyricOffsetMaxAbsMs,
  );

  LocalLyricInspection? _inspection;
  _LocalLyricSource _activeSource = _LocalLyricSource.embedded;
  final Map<_LocalLyricSource, String> _draftBySource = {};
  final Map<_LocalLyricSource, String> _initialDraftBySource = {};
  final Map<_LocalLyricSource, bool> _warningBySource = {};
  late LyricOutputFormat _outputFormat;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isConfirmingDiscard = false;
  bool _hasDecodingWarning = false;
  bool _lastDirty = false;
  String _lastText = '';
  bool _hasContent = false;
  LyricSyncType _syncType = LyricSyncType.none;
  bool get _hasUnsavedChanges {
    if (_isLoading) return false;
    if (_textController.text != (_initialDraftBySource[_activeSource] ?? '')) {
      return true;
    }
    return _draftBySource.entries.any(
      (entry) =>
          entry.key != _activeSource &&
          entry.value != (_initialDraftBySource[entry.key] ?? ''),
    );
  }

  LyricSaveTarget _effectiveSaveTarget(LyricsProvider provider) {
    final inspection = _inspection;
    final hasEmbedded = inspection?.embeddedText?.trim().isNotEmpty ?? false;
    final hasSidecar = inspection?.sidecarText?.trim().isNotEmpty ?? false;
    if (hasEmbedded && hasSidecar) {
      return _activeSource == _LocalLyricSource.embedded
          ? LyricSaveTarget.embedded
          : LyricSaveTarget.sidecar;
    }
    return provider.saveTarget;
  }

  Timer? _classifyTimer;
  bool _initialLoadScheduled = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LyricsProvider>();
    _outputFormat = provider.outputFormat;
    _textController.addListener(_onTextChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialLoadScheduled) return;
    _initialLoadScheduled = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadLocalLyrics();
      });
      return;
    }
    _routeAnimation = animation;
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      _detachRouteListener();
      if (mounted) _loadLocalLyrics();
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
    _classifyTimer?.cancel();
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _offsetController.dispose();
    super.dispose();
  }

  void _setEditorText(String text) {
    _classifyTimer?.cancel();
    _lastText = text;
    _hasContent = text.trim().isNotEmpty;
    _syncType = context.read<LyricsProvider>().classifyLyricsText(text);
    _textController.text = text;
    _lastDirty = _hasUnsavedChanges;
  }

  void _onTextChanged() {
    if (!mounted) return;
    final text = _textController.text;
    // Ignore cursor/selection-only updates to avoid redundant full parses.
    if (text == _lastText) return;
    _lastText = text;
    final hasContent = text.trim().isNotEmpty;
    final nextDirty = _hasUnsavedChanges;
    final dirtyChanged = nextDirty != _lastDirty;

    if (!hasContent) {
      _classifyTimer?.cancel();
      if (_hasContent || _syncType != LyricSyncType.none || dirtyChanged) {
        setState(() {
          _hasContent = false;
          _syncType = LyricSyncType.none;
          _lastDirty = nextDirty;
        });
      }
      return;
    }

    if (text.length <=
        AppConstants.lyricsEditorClassifyDebounceThresholdChars) {
      _classifyTimer?.cancel();
      final nextSync = context.read<LyricsProvider>().classifyLyricsText(text);
      if (hasContent != _hasContent || nextSync != _syncType || dirtyChanged) {
        setState(() {
          _hasContent = hasContent;
          _syncType = nextSync;
          _lastDirty = nextDirty;
        });
      }
      return;
    }

    if (hasContent != _hasContent || dirtyChanged) {
      setState(() {
        _hasContent = hasContent;
        _lastDirty = nextDirty;
      });
    }
    _classifyTimer?.cancel();
    _classifyTimer = Timer(
      AppConstants.lyricsEditorClassifyDebounceDuration,
      () {
        if (!mounted) return;
        final current = _textController.text;
        final nextSync = context.read<LyricsProvider>().classifyLyricsText(
          current,
        );
        if (nextSync != _syncType) {
          setState(() => _syncType = nextSync);
        }
      },
    );
  }

  Future<void> _loadLocalLyrics() async {
    final provider = context.read<LyricsProvider>();
    try {
      final inspection = await provider.inspectItemLyrics(widget.item.filePath);
      if (!mounted) return;
      final hasEmbedded =
          inspection.embeddedText != null &&
          inspection.embeddedText!.trim().isNotEmpty;
      final hasSidecar =
          inspection.sidecarText != null &&
          inspection.sidecarText!.trim().isNotEmpty;

      var initialSource = _LocalLyricSource.embedded;
      var initialText = '';
      var initialWarning = false;

      if (hasEmbedded && hasSidecar) {
        final embeddedSync = provider.classifyLyricsText(
          inspection.embeddedText!,
        );
        final sidecarSync = provider.classifyLyricsText(
          inspection.sidecarText!,
        );
        if (sidecarSync.index > embeddedSync.index) {
          initialSource = _LocalLyricSource.sidecar;
          initialText = inspection.sidecarText!;
          initialWarning = inspection.hasDecodingWarning;
        } else {
          initialSource = _LocalLyricSource.embedded;
          initialText = inspection.embeddedText!;
          initialWarning = false;
        }
      } else if (hasEmbedded) {
        initialSource = _LocalLyricSource.embedded;
        initialText = inspection.embeddedText!;
      } else if (hasSidecar) {
        initialSource = _LocalLyricSource.sidecar;
        initialText = inspection.sidecarText!;
        initialWarning = inspection.hasDecodingWarning;
      }

      _initialDraftBySource[_LocalLyricSource.embedded] =
          inspection.embeddedText ?? '';
      _initialDraftBySource[_LocalLyricSource.sidecar] =
          inspection.sidecarText ?? '';
      if (hasEmbedded) {
        _draftBySource[_LocalLyricSource.embedded] = inspection.embeddedText!;
        _warningBySource[_LocalLyricSource.embedded] = false;
      }
      if (hasSidecar) {
        _draftBySource[_LocalLyricSource.sidecar] = inspection.sidecarText!;
        _warningBySource[_LocalLyricSource.sidecar] =
            inspection.hasDecodingWarning;
      }

      _setEditorText(initialText);
      setState(() {
        _inspection = inspection;
        _activeSource = initialSource;
        if (initialText.trim().isNotEmpty) {
          _outputFormat = provider.detectPreferredOutputFormat(initialText);
        }
        _hasDecodingWarning = initialWarning;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() => _isLoading = false);
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  void _switchSource(_LocalLyricSource source) {
    final inspection = _inspection;
    if (inspection == null || source == _activeSource || _isSaving) return;
    _draftBySource[_activeSource] = _textController.text;
    _warningBySource[_activeSource] = _hasDecodingWarning;

    final nextText =
        _draftBySource[source] ??
        (source == _LocalLyricSource.embedded
            ? (inspection.embeddedText ?? '')
            : (inspection.sidecarText ?? ''));
    final nextWarning =
        _warningBySource[source] ??
        (source == _LocalLyricSource.sidecar && inspection.hasDecodingWarning);
    final provider = context.read<LyricsProvider>();
    _setEditorText(nextText);
    setState(() {
      _activeSource = source;
      _hasDecodingWarning = nextWarning;
      if (nextText.trim().isNotEmpty) {
        _outputFormat = provider.detectPreferredOutputFormat(nextText);
      }
    });
  }

  Future<void> _importFromFile() async {
    if (_isSaving || _isLoading) return;
    final provider = context.read<LyricsProvider>();
    try {
      final loaded = await provider.pickAndReadExternalLyricFile();
      if (!mounted || loaded == null) return;
      _setEditorText(loaded.text);
      _draftBySource[_activeSource] = loaded.text;
      _warningBySource[_activeSource] = loaded.hasDecodingWarning;
      setState(() {
        _hasDecodingWarning = loaded.hasDecodingWarning;
        if (loaded.text.trim().isNotEmpty) {
          _outputFormat = provider.detectPreferredOutputFormat(loaded.text);
        }
      });
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  void _applyOffsetDelta(int deltaMs) {
    if (_isSaving || _isLoading || deltaMs == 0) return;
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<LyricsProvider>();
    final raw = _textController.text;
    final syncType = provider.classifyLyricsText(raw);
    if (syncType == LyricSyncType.none || syncType == LyricSyncType.plain) {
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsEditorOffsetNoSynced,
        adaptiveHorizontalMargin: true,
      );
      return;
    }
    final shifted = provider.shiftRawLyricsText(
      raw,
      deltaMs,
      item: widget.item,
    );
    _setEditorText(shifted);
    setState(() {});
    BragiMintSnackBar.showFloating(
      context,
      message: l10n.lyricsEditorOffsetApplied(deltaMs),
      adaptiveHorizontalMargin: true,
    );
  }

  void _applyCustomOffset() {
    final l10n = AppLocalizations.of(context)!;
    final parsed = int.tryParse(_offsetController.text.trim());
    if (parsed == null ||
        parsed == 0 ||
        parsed < -AppConstants.lyricOffsetMaxAbsMs ||
        parsed > AppConstants.lyricOffsetMaxAbsMs) {
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsEditorOffsetInvalid(
          AppConstants.lyricOffsetMaxAbsMs,
        ),
        adaptiveHorizontalMargin: true,
      );
      return;
    }
    _applyOffsetDelta(parsed);
    _offsetController.clear();
  }

  void _formatLyrics() {
    if (_isSaving || _isLoading) return;
    final provider = context.read<LyricsProvider>();
    final formatted = provider.formatRawLyricsText(
      _textController.text,
      item: widget.item,
      outputFormat: _outputFormat,
    );
    _setEditorText(formatted);
    setState(() {});
  }

  Future<void> _save() async {
    final content = _textController.text;
    if (_isSaving || _isLoading || content.trim().isEmpty) return;
    setState(() => _isSaving = true);
    final provider = context.read<LyricsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final effectiveTarget = _effectiveSaveTarget(provider);
    try {
      final saved = await provider.saveRawLyricsToItem(
        widget.item.filePath,
        content,
        saveTarget: effectiveTarget,
        outputFormat: _outputFormat,
      );
      if (!mounted) return;
      if (!saved) {
        setState(() => _isSaving = false);
        return;
      }
      final savedSource = _activeSource;
      _initialDraftBySource[savedSource] = content;
      _draftBySource[savedSource] = content;
      if (effectiveTarget == LyricSaveTarget.both) {
        for (final source in _LocalLyricSource.values) {
          _initialDraftBySource[source] = content;
          _draftBySource[source] = content;
        }
      }
      final currentInspection = _inspection;
      final hadDualCarriers =
          (currentInspection?.embeddedText?.trim().isNotEmpty ?? false) &&
          (currentInspection?.sidecarText?.trim().isNotEmpty ?? false);
      if (currentInspection != null) {
        _inspection = provider.buildInspectionAfterSave(
          currentInspection: currentInspection,
          filePath: widget.item.filePath,
          content: content,
          effectiveTarget: effectiveTarget,
          outputFormat: _outputFormat,
          syncType: _syncType,
          savedSidecarTab: savedSource == _LocalLyricSource.sidecar,
          hasDecodingWarning: _hasDecodingWarning,
        );
      }
      final otherSource = savedSource == _LocalLyricSource.embedded
          ? _LocalLyricSource.sidecar
          : _LocalLyricSource.embedded;
      final hasOtherUnsaved =
          hadDualCarriers &&
          effectiveTarget != LyricSaveTarget.both &&
          _draftBySource.containsKey(otherSource) &&
          _draftBySource[otherSource] !=
              (_initialDraftBySource[otherSource] ?? '');
      if (hasOtherUnsaved) {
        _isSaving = false;
        _switchSource(otherSource);
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.lyricsAppliedSuccess(widget.item.displayTitle),
          adaptiveHorizontalMargin: true,
        );
        return;
      }
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsAppliedSuccess(widget.item.displayTitle),
        adaptiveHorizontalMargin: true,
        coversWindow: false,
      );
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      if (error is LyricPartialSaveException && error.embeddedSaved) {
        _initialDraftBySource[_LocalLyricSource.embedded] = content;
        _draftBySource[_LocalLyricSource.embedded] = content;
        final currentInspection = _inspection;
        if (currentInspection != null) {
          _inspection = provider.buildInspectionAfterSave(
            currentInspection: currentInspection,
            filePath: widget.item.filePath,
            content: content,
            effectiveTarget: LyricSaveTarget.embedded,
            outputFormat: _outputFormat,
            syncType: _syncType,
            savedSidecarTab: false,
            hasDecodingWarning: _hasDecodingWarning,
          );
        }
      }
      setState(() => _isSaving = false);
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  Future<void> _confirmClose() async {
    if (_isSaving || _isConfirmingDiscard) return;
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    _isConfirmingDiscard = true;
    try {
      final l10n = AppLocalizations.of(context)!;
      final shouldDiscard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.lyricsDiscardChangesTitle),
          content: Text(l10n.lyricsDiscardChangesMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.lyricsKeepEditing),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.lyricsDiscardAction),
            ),
          ],
        ),
      );
      if (shouldDiscard == true && mounted) Navigator.of(context).pop();
    } finally {
      _isConfirmingDiscard = false;
    }
  }

  String _syncLabel(AppLocalizations l10n, LyricSyncType type) {
    return switch (type) {
      LyricSyncType.none => l10n.lyricsSyncNone,
      LyricSyncType.plain => l10n.lyricsSyncPlain,
      LyricSyncType.line => l10n.lyricsSyncLine,
      LyricSyncType.verbatim => l10n.lyricsSyncVerbatim,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasEmbedded =
        _inspection?.embeddedText != null &&
        _inspection!.embeddedText!.trim().isNotEmpty;
    final hasSidecar =
        _inspection?.sidecarText != null &&
        _inspection!.sidecarText!.trim().isNotEmpty;
    final syncType = _syncType;
    final canEdit = !_isLoading && !_isSaving;
    final canSave = canEdit && _hasContent;

    final provider = context.watch<LyricsProvider>();
    final targetLabel = switch (_effectiveSaveTarget(provider)) {
      LyricSaveTarget.embedded => l10n.lyricsSaveTargetEmbedded,
      LyricSaveTarget.sidecar => l10n.lyricsSaveTargetSidecar,
      LyricSaveTarget.both => l10n.lyricsSaveTargetBoth,
    };

    return PopScope(
      canPop: !_isSaving && !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmClose();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(
          AppConstants.dialogHorizontalPadding,
        ),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.lyricsEditorTitle,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: AppConstants.spacingTiny),
                          Text(
                            widget.item.displayTitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.close,
                      onPressed: _isSaving ? null : _confirmClose,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingMediumSmall),
                Wrap(
                  spacing: AppConstants.spacingSmall,
                  runSpacing: AppConstants.spacingSmall,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (hasEmbedded && hasSidecar)
                      SegmentedButton<_LocalLyricSource>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: _LocalLyricSource.embedded,
                            label: Text(l10n.lyricsEditorSourceEmbedded),
                          ),
                          ButtonSegment(
                            value: _LocalLyricSource.sidecar,
                            label: Text(l10n.lyricsEditorSourceSidecar),
                          ),
                        ],
                        selected: {_activeSource},
                        onSelectionChanged: canEdit
                            ? (selection) {
                                if (selection.isNotEmpty) {
                                  _switchSource(selection.first);
                                }
                              }
                            : null,
                      ),
                    OutlinedButton.icon(
                      onPressed: canEdit ? _importFromFile : null,
                      icon: const Icon(
                        Icons.file_open_outlined,
                        size: AppConstants.iconSizeMedium,
                      ),
                      label: Text(l10n.lyricsEditorImportFile),
                    ),
                    AppMenuSelector<LyricOutputFormat>(
                      value: _outputFormat,
                      enabled: canEdit,
                      tooltip: l10n.lyricsOutputFormat,
                      options: [
                        MenuOption(
                          value: LyricOutputFormat.verbatimLrc,
                          label: l10n.lyricsFormatVerbatimLrc,
                        ),
                        MenuOption(
                          value: LyricOutputFormat.enhancedLrc,
                          label: l10n.lyricsFormatEnhancedLrc,
                        ),
                        MenuOption(
                          value: LyricOutputFormat.lineLrc,
                          label: l10n.lyricsFormatLineLrc,
                        ),
                        MenuOption(
                          value: LyricOutputFormat.ttml,
                          label: l10n.lyricsFormatTtml,
                        ),
                      ],
                      onSelected: (value) =>
                          setState(() => _outputFormat = value),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: canSave ? _formatLyrics : null,
                      icon: const Icon(
                        Icons.auto_fix_high_outlined,
                        size: AppConstants.iconSizeMedium,
                      ),
                      label: Text(l10n.lyricsEditorFormatAction),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingSmall),
                Wrap(
                  spacing: AppConstants.spacingSmall,
                  runSpacing: AppConstants.spacingSmall,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final step in AppConstants.lyricQuickOffsetStepsMs)
                      ActionChip(
                        label: Text(step > 0 ? '+$step ms' : '$step ms'),
                        onPressed: canSave
                            ? () => _applyOffsetDelta(step)
                            : null,
                      ),
                    SizedBox(
                      width: 148,
                      child: TextField(
                        controller: _offsetController,
                        enabled: canEdit,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        inputFormatters: [_offsetFormatter],
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l10n.lyricsEditorOffsetLabel,
                          suffixText: 'ms',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppConstants.spacingSmall,
                            vertical: AppConstants.spacingSmall,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppConstants.borderRadiusMedium,
                            ),
                          ),
                        ),
                        onSubmitted: (_) {
                          if (canSave) _applyCustomOffset();
                        },
                      ),
                    ),
                    OutlinedButton(
                      onPressed: canSave ? _applyCustomOffset : null,
                      child: Text(l10n.lyricsEditorApplyOffset),
                    ),
                  ],
                ),
                if (_hasDecodingWarning) ...[
                  const SizedBox(height: AppConstants.spacingSmall),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppConstants.spacingMediumSmall,
                      vertical: AppConstants.spacingSmall,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(
                        AppConstants.borderRadiusMedium,
                      ),
                      border: Border.all(
                        color: scheme.error.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: AppConstants.iconSizeNotice,
                          color: scheme.error,
                        ),
                        const SizedBox(width: AppConstants.spacingSmall),
                        Expanded(
                          child: Text(
                            l10n.lyricsEditorDecodingWarning,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppConstants.spacingMediumSmall),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : TextField(
                          controller: _textController,
                          enabled: canEdit,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.5,
                          ),
                          decoration: InputDecoration(
                            hintText: l10n.lyricsEditorEmptyHint,
                            filled: true,
                            fillColor: scheme.surfaceContainerLowest,
                            contentPadding: const EdgeInsets.all(
                              AppConstants.spacingMediumSmall,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppConstants.borderRadiusMedium,
                              ),
                              borderSide: BorderSide(
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: AppConstants.spacingMedium),
                Row(
                  children: [
                    Chip(
                      label: Text(_syncLabel(l10n, syncType)),
                      visualDensity: VisualDensity.compact,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _isSaving ? null : _confirmClose,
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    FilledButton.icon(
                      onPressed: canSave ? _save : null,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(l10n.lyricsEditorSaveToTarget(targetLabel)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
