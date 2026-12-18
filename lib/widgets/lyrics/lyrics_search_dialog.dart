import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/lyric_document.dart';
import '../../models/lyric_task_item.dart';
import '../../providers/lyrics_provider.dart';
import '../../services/error_message_mapper.dart';
import '../../services/lyrics/lyric_source_registry.dart';
import '../../services/lyrics/lyrics_source.dart';
import '../common/bragimint_snack_bar.dart';

typedef SaveLyricTextFileCallback =
    Future<String?> Function({
      required String fileName,
      required String content,
      String? dialogTitle,
      String? initialDirectory,
      List<String>? allowedExtensions,
    });

/// 单曲手动搜词、候选切换、预览应用与另存下载对话框。
class LyricsSearchDialog extends StatefulWidget {
  const LyricsSearchDialog({super.key, required this.item, this.saveTextFile});

  final LyricTaskItem item;
  final SaveLyricTextFileCallback? saveTextFile;

  @override
  State<LyricsSearchDialog> createState() => _LyricsSearchDialogState();
}

class _LyricsSearchDialogState extends State<LyricsSearchDialog> {
  late final TextEditingController _keywordController;
  late final String _initialKeyword;
  List<LyricMatchResult> _candidates = const [];
  bool _isSearching = true;
  LyricMatchResult? _selected;
  LyricDocument? _previewDocument;
  bool _isLoadingPreview = false;
  bool _isSaving = false;
  bool _isConfirmingDiscard = false;
  int _searchSeq = 0;
  int _previewSeq = 0;
  bool _hasUserModifiedSelection = false;
  bool _lastDirty = false;
  bool _isKeywordEmpty = false;
  bool _showEmptyKeywordError = false;

  bool get _hasUnsavedChanges =>
      !_isSaving &&
      (_keywordController.text.trim() != _initialKeyword ||
          _hasUserModifiedSelection);

  bool _initialSearchScheduled = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;

  LyricTaskItem? _cachedPreviewItem;
  LyricDocument? _cachedPreviewDoc;
  LyricSourceId? _cachedPreviewSourceId;
  LyricFormatOptions? _cachedPreviewOptions;
  String? _cachedPreviewText;

  @override
  void initState() {
    super.initState();
    _initialKeyword = [
      widget.item.displayTitle.trim(),
      ...widget.item.artists.map((a) => a.trim()).take(2),
    ].where((s) => s.isNotEmpty).join(' ');
    _keywordController = TextEditingController(text: _initialKeyword)
      ..addListener(_onKeywordChanged);
    _isKeywordEmpty = _initialKeyword.isEmpty;
  }

  void _onKeywordChanged() {
    if (!mounted) return;
    final nextDirty = _hasUnsavedChanges;
    final nextEmpty = _keywordController.text.trim().isEmpty;
    final clearError = !nextEmpty && _showEmptyKeywordError;
    if (nextDirty != _lastDirty || nextEmpty != _isKeywordEmpty || clearError) {
      setState(() {
        _lastDirty = nextDirty;
        _isKeywordEmpty = nextEmpty;
        if (clearError) {
          _showEmptyKeywordError = false;
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialSearchScheduled) return;
    _initialSearchScheduled = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runSearch(useStructuredMetadata: true);
      });
      return;
    }
    // Wait for the dialog open transition to complete before kicking off
    // multi-source search so the opening animation stays frame-stable.
    _routeAnimation = animation;
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      _detachRouteListener();
      if (mounted) _runSearch(useStructuredMetadata: true);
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
    _keywordController.removeListener(_onKeywordChanged);
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _runSearch({bool useStructuredMetadata = false}) async {
    if (_isSaving) return;
    final trimmed = _keywordController.text.trim();
    if (!useStructuredMetadata && trimmed.isEmpty) {
      setState(() => _showEmptyKeywordError = true);
      return;
    }
    final requestSeq = ++_searchSeq;
    _previewSeq++;
    setState(() {
      _showEmptyKeywordError = false;
      _isSearching = true;
      _selected = null;
      _previewDocument = null;
      _isLoadingPreview = false;
    });
    final provider = context.read<LyricsProvider>();
    final customKeyword = useStructuredMetadata || trimmed == _initialKeyword
        ? null
        : trimmed;
    if (customKeyword != null) _hasUserModifiedSelection = true;
    try {
      final results = await provider.searchCandidatesForItem(
        widget.item,
        customKeyword: customKeyword,
      );
      if (!mounted || requestSeq != _searchSeq) return;
      setState(() {
        _candidates = results;
        _isSearching = false;
      });
      if (results.isNotEmpty) {
        await _selectCandidate(results.first);
      }
    } catch (error) {
      if (!mounted || requestSeq != _searchSeq) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _candidates = const [];
        _isSearching = false;
      });
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  Future<void> _selectCandidate(LyricMatchResult match) async {
    if (_isSaving) return;
    final requestSeq = ++_previewSeq;
    setState(() {
      _selected = match;
      _previewDocument = null;
      _isLoadingPreview = true;
    });
    final provider = context.read<LyricsProvider>();
    LyricDocument? doc;
    try {
      doc = await provider.fetchCandidateDocument(match.candidate);
    } catch (_) {
      doc = null;
    }
    if (!mounted || requestSeq != _previewSeq) return;
    setState(() {
      _previewDocument = doc;
      _isLoadingPreview = false;
    });
  }

  Future<void> _downloadSelected() async {
    final doc = _previewDocument;
    final selected = _selected;
    if (doc == null || doc.isEmpty || selected == null || _isSaving) return;
    setState(() => _isSaving = true);
    final provider = context.read<LyricsProvider>();
    final l10n = AppLocalizations.of(context)!;
    try {
      final savedPath = await provider.exportPreviewLyrics(
        doc,
        item: widget.item,
        sourceId: selected.candidate.sourceId,
        dialogTitle: l10n.lyricsDownloadDialogTitle,
        saveTextFile: widget.saveTextFile,
      );
      if (!mounted) return;
      setState(() => _isSaving = false);
      if (savedPath != null && savedPath.isNotEmpty) {
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.lyricsDownloadSuccess(p.basename(savedPath)),
          adaptiveHorizontalMargin: true,
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
        adaptiveHorizontalMargin: true,
      );
    }
  }

  Future<void> _applySelected() async {
    final doc = _previewDocument;
    final selected = _selected;
    if (doc == null || selected == null || _isSaving) return;
    setState(() => _isSaving = true);
    final provider = context.read<LyricsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    try {
      final applied = await provider.applyDocumentToItem(
        widget.item.filePath,
        doc,
        sourceId: selected.candidate.sourceId,
        score: selected.score,
      );
      if (!mounted) return;
      if (!applied) {
        setState(() => _isSaving = false);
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
      debugPrint('Error applying lyrics for ${widget.item.filePath}: $error');
      if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final formatOptions = context.select<LyricsProvider, LyricFormatOptions>(
      (p) => p.formatOptions,
    );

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
                      child: Text(
                        l10n.lyricsSearchDialogTitle,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _keywordController,
                        enabled: !_isSaving,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l10n.lyricsSearchKeywordHint,
                          errorText: _showEmptyKeywordError
                              ? l10n.lyricsSearchKeywordRequired
                              : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppConstants.borderRadiusMedium,
                            ),
                          ),
                        ),
                        onSubmitted: (_) {
                          if (!_isSearching && !_isSaving) {
                            _runSearch();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    FilledButton.tonalIcon(
                      onPressed: (_isSearching || _isSaving || _isKeywordEmpty)
                          ? null
                          : () => _runSearch(),
                      icon: const Icon(Icons.search),
                      label: Text(l10n.lyricsSearchAction),
                    ),
                  ],
                ),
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
                            side: BorderSide(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: _isSearching
                              ? const Center(child: CircularProgressIndicator())
                              : _candidates.isEmpty
                              ? Center(
                                  child: Text(
                                    l10n.lyricsSearchEmpty,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: _candidates.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, index) {
                                    final match = _candidates[index];
                                    final candidate = match.candidate;
                                    final isSelected = _selected == match;
                                    final detail = _candidateDetail(candidate);
                                    return ListTile(
                                      dense: true,
                                      isThreeLine: detail.isNotEmpty,
                                      selected: isSelected,
                                      selectedColor: scheme.primary,
                                      title: Text(
                                        candidate.title,
                                        style: isSelected
                                            ? const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              )
                                            : null,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            [
                                              if (candidate.artists.isNotEmpty)
                                                candidate.artists.join(' / '),
                                              LyricSourceRegistry.labelOf(
                                                candidate.sourceId,
                                                l10n,
                                              ),
                                              '${(match.score * 100).round()}%',
                                            ].join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (detail.isNotEmpty)
                                            Text(
                                              detail,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        ],
                                      ),
                                      onTap: _isSaving
                                          ? null
                                          : () {
                                              if (_selected != match) {
                                                _hasUserModifiedSelection =
                                                    true;
                                              }
                                              _selectCandidate(match);
                                            },
                                    );
                                  },
                                ),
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
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: _buildPreviewPane(
                            context,
                            l10n,
                            formatOptions,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppConstants.spacingMedium),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed:
                          _previewDocument != null &&
                              _previewDocument!.isNotEmpty &&
                              !_isSaving
                          ? _downloadSelected
                          : null,
                      icon: const Icon(Icons.download_outlined),
                      label: Text(l10n.lyricsDownloadFile),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _isSaving ? null : _confirmClose,
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    FilledButton.icon(
                      onPressed:
                          _previewDocument != null &&
                              _previewDocument!.isNotEmpty &&
                              !_isSaving
                          ? _applySelected
                          : null,
                      icon: const Icon(Icons.check),
                      label: Text(l10n.lyricsApplyAndSave),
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

  String _resolvePreviewText(
    LyricsProvider provider,
    LyricDocument document,
    LyricSourceId? sourceId,
    LyricFormatOptions formatOptions,
  ) {
    if (_cachedPreviewItem == widget.item &&
        identical(_cachedPreviewDoc, document) &&
        _cachedPreviewSourceId == sourceId &&
        _cachedPreviewOptions == formatOptions &&
        _cachedPreviewText != null) {
      return _cachedPreviewText!;
    }
    final formatted = provider.formatPreview(
      document,
      item: widget.item,
      sourceId: sourceId,
    );
    _cachedPreviewItem = widget.item;
    _cachedPreviewDoc = document;
    _cachedPreviewSourceId = sourceId;
    _cachedPreviewOptions = formatOptions;
    _cachedPreviewText = formatted;
    return formatted;
  }

  Widget _buildPreviewPane(
    BuildContext context,
    AppLocalizations l10n,
    LyricFormatOptions formatOptions,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_isLoadingPreview) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: AppConstants.spacingSmall),
            Text(l10n.lyricsPreviewLoading),
          ],
        ),
      );
    }
    if (_selected == null) {
      return Center(
        child: Text(
          l10n.lyricsPreviewPlaceholder,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      );
    }
    if (_previewDocument == null || _previewDocument!.isEmpty) {
      return Center(
        child: Text(
          l10n.lyricsPreviewUnavailable,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      );
    }

    final formatted = _resolvePreviewText(
      context.read<LyricsProvider>(),
      _previewDocument!,
      _selected?.candidate.sourceId,
      formatOptions,
    );
    return SingleChildScrollView(
      child: SelectableText(
        formatted,
        style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
      ),
    );
  }
}

/// Secondary line (album and duration) that tells same-titled candidates apart.
String _candidateDetail(LyricCandidate candidate) {
  final ms = candidate.durationMs;
  final seconds = ms == null ? null : ms ~/ 1000;
  return [
    if (candidate.album.isNotEmpty) candidate.album,
    if (seconds != null)
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
  ].join(' · ');
}
