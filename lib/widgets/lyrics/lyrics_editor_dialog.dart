import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/lyric_task_item.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/error_message_mapper.dart';
import '../../services/lyrics/lyrics_io_service.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/dialog_helpers.dart';
import 'lyrics_editor_toolbar.dart';

/// 离线查看、编辑、偏移调整与导入保存本地歌词对话框。
class LyricsEditorDialog extends StatefulWidget {
  const LyricsEditorDialog({super.key, required this.item});

  final LyricTaskItem item;

  @override
  State<LyricsEditorDialog> createState() => _LyricsEditorDialogState();
}

class _LyricsEditorDialogState extends State<LyricsEditorDialog>
    with DeferredDialogLoadMixin {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _offsetController = TextEditingController();

  LocalLyricInspection? _inspection;
  LocalLyricSource _activeSource = LocalLyricSource.embedded;
  final Map<LocalLyricSource, String> _draftBySource = {};
  final Map<LocalLyricSource, String> _initialDraftBySource = {};
  final Map<LocalLyricSource, bool> _warningBySource = {};
  late LyricOutputFormat _outputFormat;
  bool _isLoading = true;
  String? _loadErrorMessage;
  bool _isSaving = false;
  bool _isImporting = false;
  bool _isConfirmingDiscard = false;
  bool _hasDecodingWarning = false;
  bool _lastDirty = false;
  String _lastText = '';
  bool _hasContent = false;
  LyricSyncType _syncType = LyricSyncType.none;

  bool get _isBusy => _isSaving || _isImporting;

  bool get _hasUnsavedChanges {
    if (_isLoading || _loadErrorMessage != null) return false;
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
      return _activeSource == LocalLyricSource.embedded
          ? LyricSaveTarget.embedded
          : LyricSaveTarget.sidecar;
    }
    return provider.saveTarget;
  }

  Timer? _classifyTimer;

  @override
  void runDeferredInitialLoad() => _loadLocalLyrics();

  @override
  void initState() {
    super.initState();
    final provider = context.read<LyricsProvider>();
    _outputFormat = provider.outputFormat;
    _textController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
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

      var initialSource = LocalLyricSource.embedded;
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
          initialSource = LocalLyricSource.sidecar;
          initialText = inspection.sidecarText!;
          initialWarning = inspection.hasDecodingWarning;
        } else {
          initialSource = LocalLyricSource.embedded;
          initialText = inspection.embeddedText!;
          initialWarning = false;
        }
      } else if (hasEmbedded) {
        initialSource = LocalLyricSource.embedded;
        initialText = inspection.embeddedText!;
      } else if (hasSidecar) {
        initialSource = LocalLyricSource.sidecar;
        initialText = inspection.sidecarText!;
        initialWarning = inspection.hasDecodingWarning;
      }

      _initialDraftBySource[LocalLyricSource.embedded] =
          inspection.embeddedText ?? '';
      _initialDraftBySource[LocalLyricSource.sidecar] =
          inspection.sidecarText ?? '';
      if (hasEmbedded) {
        _draftBySource[LocalLyricSource.embedded] = inspection.embeddedText!;
        _warningBySource[LocalLyricSource.embedded] = false;
      }
      if (hasSidecar) {
        _draftBySource[LocalLyricSource.sidecar] = inspection.sidecarText!;
        _warningBySource[LocalLyricSource.sidecar] =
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
        _loadErrorMessage = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      final message = ErrorMessageMapper.format(error, l10n);
      setState(() {
        _isLoading = false;
        _loadErrorMessage = message;
      });
      BragiMintSnackBar.showFloating(context, message: message);
    }
  }

  void _retryLoad() {
    if (_isLoading || _isBusy) return;
    setState(() {
      _isLoading = true;
      _loadErrorMessage = null;
    });
    _loadLocalLyrics();
  }

  void _switchSource(LocalLyricSource source) {
    final inspection = _inspection;
    if (inspection == null ||
        source == _activeSource ||
        _isBusy ||
        _loadErrorMessage != null) {
      return;
    }
    _draftBySource[_activeSource] = _textController.text;
    _warningBySource[_activeSource] = _hasDecodingWarning;

    final nextText =
        _draftBySource[source] ??
        (source == LocalLyricSource.embedded
            ? (inspection.embeddedText ?? '')
            : (inspection.sidecarText ?? ''));
    final nextWarning =
        _warningBySource[source] ??
        (source == LocalLyricSource.sidecar && inspection.hasDecodingWarning);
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
    if (_isBusy || _isLoading || _loadErrorMessage != null) return;
    setState(() => _isImporting = true);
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
      );
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
      }
    }
  }

  void _applyOffsetDelta(int deltaMs) {
    if (_isBusy || _isLoading || _loadErrorMessage != null || deltaMs == 0) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<LyricsProvider>();
    final raw = _textController.text;
    final syncType = provider.classifyLyricsText(raw);
    if (syncType == LyricSyncType.none || syncType == LyricSyncType.plain) {
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsEditorOffsetNoSynced,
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
      );
      return;
    }
    _applyOffsetDelta(parsed);
    _offsetController.clear();
  }

  void _formatLyrics() {
    if (_isBusy || _isLoading || _loadErrorMessage != null) return;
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
    if (_isBusy ||
        _isLoading ||
        _loadErrorMessage != null ||
        content.trim().isEmpty) {
      return;
    }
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
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.errorOperationFailed,
        );
        return;
      }
      final savedSource = _activeSource;
      _initialDraftBySource[savedSource] = content;
      _draftBySource[savedSource] = content;
      if (effectiveTarget == LyricSaveTarget.both) {
        for (final source in LocalLyricSource.values) {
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
          savedSidecarTab: savedSource == LocalLyricSource.sidecar,
          hasDecodingWarning: _hasDecodingWarning,
        );
      }
      final otherSource = savedSource == LocalLyricSource.embedded
          ? LocalLyricSource.sidecar
          : LocalLyricSource.embedded;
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
        );
        return;
      }
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.lyricsAppliedSuccess(widget.item.displayTitle),
        coversWindow: false,
      );
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      if (error is LyricPartialSaveException && error.embeddedSaved) {
        _initialDraftBySource[LocalLyricSource.embedded] = content;
        _draftBySource[LocalLyricSource.embedded] = content;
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
      );
    }
  }

  Future<void> _confirmClose() async {
    if (_isBusy || _isConfirmingDiscard) return;
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    _isConfirmingDiscard = true;
    try {
      final shouldDiscard = await confirmDiscardChanges(
        context,
        AppLocalizations.of(context)!,
      );
      if (shouldDiscard && mounted) Navigator.of(context).pop();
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
    final hasLoadError = _loadErrorMessage != null;
    final canEdit = !_isLoading && !_isBusy && !hasLoadError;
    final canSave = canEdit && _hasContent;

    final provider = context.watch<LyricsProvider>();
    final targetLabel = switch (_effectiveSaveTarget(provider)) {
      LyricSaveTarget.embedded => l10n.lyricsSaveTargetEmbedded,
      LyricSaveTarget.sidecar => l10n.lyricsSaveTargetSidecar,
      LyricSaveTarget.both => l10n.lyricsSaveTargetBoth,
    };

    return PopScope(
      canPop: !_isBusy && !_hasUnsavedChanges,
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
                      onPressed: _isBusy ? null : _confirmClose,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingMediumSmall),
                LyricsEditorToolbar(
                  hasDualSources: hasEmbedded && hasSidecar,
                  activeSource: _activeSource,
                  outputFormat: _outputFormat,
                  canEdit: canEdit,
                  canSave: canSave,
                  offsetController: _offsetController,
                  onSwitchSource: _switchSource,
                  onImportFile: _importFromFile,
                  onOutputFormatChanged: (value) =>
                      setState(() => _outputFormat = value),
                  onFormatLyrics: _formatLyrics,
                  onApplyOffsetDelta: _applyOffsetDelta,
                  onApplyCustomOffset: _applyCustomOffset,
                ),
                if (_hasDecodingWarning) ...[
                  const SizedBox(height: AppConstants.spacingSmall),
                  const LyricsEditorDecodingWarningBanner(),
                ],
                const SizedBox(height: AppConstants.spacingMediumSmall),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : hasLoadError
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: AppConstants.iconSizeDefault,
                                color: scheme.error,
                              ),
                              const SizedBox(height: AppConstants.spacingSmall),
                              Text(
                                _loadErrorMessage!,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(
                                height: AppConstants.spacingMediumSmall,
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _retryLoad,
                                icon: const Icon(Icons.refresh),
                                label: Text(l10n.retry),
                              ),
                            ],
                          ),
                        )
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
                      onPressed: _isBusy ? null : _confirmClose,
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
