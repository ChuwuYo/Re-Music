import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/audio_file.dart';
import '../../providers/audio_provider.dart';
import '../../services/cover_image_service.dart';
import '../../services/error_message_mapper.dart';
import '../../services/metadata/metadata_source.dart';
import '../../services/metadata/metadata_source_registry.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/dialog_helpers.dart';
import '../common/search_split_dialog_shell.dart';
import 'metadata_search_panes.dart';

/// Single-track online metadata search, preview, and selective-apply dialog.
///
/// All network, cover, and tag operations are delegated to [AudioProvider].
class MetadataSearchDialog extends StatefulWidget {
  const MetadataSearchDialog({super.key, required this.file});

  final AudioFile file;

  @override
  State<MetadataSearchDialog> createState() => _MetadataSearchDialogState();
}

class _MetadataSearchDialogState extends State<MetadataSearchDialog>
    with DeferredDialogLoadMixin {
  late final TextEditingController _keywordController;
  late final Set<MetadataSourceId> _enabledSources;
  late final String _initialKeyword;
  String? _activeCustomKeyword;

  final Map<MetadataSourceId, List<MetadataMatchResult>> _resultsBySource = {};
  final Set<MetadataSourceId> _fetchedSources = {};
  final Set<MetadataSourceId> _failedSources = {};
  final Set<MetadataSourceId> _loadingSources = {};

  MetadataMatchResult? _selected;
  CoverImageData? _cover;
  MetadataCoverLoadState _coverState = MetadataCoverLoadState.loading;
  bool _coverRequested = false;
  bool _isSearching = false;
  bool _isSaving = false;
  bool _isKeywordEmpty = false;
  bool _showEmptyKeywordError = false;
  bool _hasLocalCover = false;
  bool _userToggledCover = false;
  bool _userUncheckedCover = false;
  bool _userUncheckedTitle = false;
  bool _userUncheckedArtist = false;
  bool _userUncheckedAlbum = false;
  bool _userHasManuallySelected = false;
  late CoverSaveTarget _coverSaveTarget;

  int _searchSeq = 0;
  int _coverSeq = 0;

  List<MetadataMatchResult> get _visibleCandidates {
    final results = [
      for (final id in _enabledSources) ...?_resultsBySource[id],
    ];
    results.sort(AudioProvider.compareOnlineMatchResults);
    return results;
  }

  bool get _effectiveApplyTitle =>
      !_userUncheckedTitle &&
      _selected != null &&
      _selected!.candidate.title.trim().isNotEmpty;

  bool get _effectiveApplyArtist =>
      !_userUncheckedArtist &&
      _selected != null &&
      _selected!.candidate.artists.any((artist) => artist.trim().isNotEmpty);

  bool get _effectiveApplyAlbum =>
      !_userUncheckedAlbum &&
      _selected != null &&
      _selected!.candidate.album.trim().isNotEmpty;

  bool get _effectiveApplyCover =>
      !_userUncheckedCover &&
      _coverState == MetadataCoverLoadState.loaded &&
      _cover != null;

  bool get _isWaitingForWantedCover =>
      !_userUncheckedCover && _coverState == MetadataCoverLoadState.loading;

  bool get _canApply =>
      !_isSaving &&
      _selected != null &&
      !_isWaitingForWantedCover &&
      (_effectiveApplyTitle ||
          _effectiveApplyArtist ||
          _effectiveApplyAlbum ||
          _effectiveApplyCover);

  @override
  void initState() {
    super.initState();
    final provider = context.read<AudioProvider>();
    _initialKeyword = provider.buildInitialOnlineSearchKeyword(widget.file);
    _coverSaveTarget = provider.coverSaveTarget;
    _hasLocalCover = widget.file.metadata?.pictures.isNotEmpty ?? false;
    _userUncheckedCover = _hasLocalCover;
    if (!_hasLocalCover) {
      unawaited(_detectLocalCover(provider));
    }
    _enabledSources = Set<MetadataSourceId>.from(
      provider.metadataEnabledSources,
    );
    _keywordController = TextEditingController(text: _initialKeyword)
      ..addListener(_onKeywordChanged);
    _isKeywordEmpty = _initialKeyword.trim().isEmpty;
  }

  Future<void> _detectLocalCover(AudioProvider provider) async {
    Future<void> check(Future<Object?> future) async {
      try {
        final result = await future;
        if (!mounted || result == null || _hasLocalCover) return;
        setState(() {
          _hasLocalCover = true;
          if (!_userToggledCover) {
            _userUncheckedCover = true;
          }
        });
      } on Object {
        // 忽略读取失败，保持默认行为。
      }
    }

    await Future.wait([
      check(provider.loadEmbeddedCover(widget.file)),
      check(provider.loadSidecarCover(widget.file)),
    ]);
  }

  void _onKeywordChanged() {
    if (!mounted) return;
    final isEmpty = _keywordController.text.trim().isEmpty;
    final clearError = !isEmpty && _showEmptyKeywordError;
    if (isEmpty != _isKeywordEmpty || clearError) {
      setState(() {
        _isKeywordEmpty = isEmpty;
        if (clearError) _showEmptyKeywordError = false;
      });
    }
  }

  @override
  void runDeferredInitialLoad() => _runFullSearch(useStructuredMetadata: true);

  @override
  void dispose() {
    _keywordController.removeListener(_onKeywordChanged);
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _runFullSearch({bool useStructuredMetadata = false}) async {
    if (_isSaving) return;
    final trimmed = _keywordController.text.trim();
    if (!useStructuredMetadata && trimmed.isEmpty) {
      setState(() => _showEmptyKeywordError = true);
      return;
    }
    final requestSeq = ++_searchSeq;
    ++_coverSeq;
    final customKeyword = useStructuredMetadata || trimmed == _initialKeyword
        ? null
        : trimmed;
    _activeCustomKeyword = customKeyword;
    _resultsBySource.clear();
    _fetchedSources.clear();
    _failedSources.clear();
    _loadingSources
      ..clear()
      ..addAll(_enabledSources);
    setState(() {
      _showEmptyKeywordError = false;
      _isSearching = true;
      _selected = null;
      _cover = null;
      _coverRequested = false;
      _coverState = MetadataCoverLoadState.loading;
      _userToggledCover = false;
      _userUncheckedCover = _hasLocalCover;
      _userUncheckedTitle = false;
      _userUncheckedArtist = false;
      _userUncheckedAlbum = false;
      _userHasManuallySelected = false;
    });
    await Future.wait([
      for (final id in _enabledSources.toList())
        _fetchSource(id, requestSeq, customKeyword, autoUpgradeSelection: true),
    ]);
    if (!mounted || requestSeq != _searchSeq) return;
    final results = _visibleCandidates;
    setState(() => _isSearching = false);
    if (!_userHasManuallySelected && _selected == null && results.isNotEmpty) {
      await _selectCandidate(results.first);
    }
  }

  Future<List<MetadataMatchResult>> _fetchSource(
    MetadataSourceId id,
    int requestSeq,
    String? customKeyword, {
    bool autoUpgradeSelection = false,
  }) async {
    final provider = context.read<AudioProvider>();
    try {
      final outcome = await provider.searchOnlineMetadata(
        widget.file,
        customKeyword: customKeyword,
        enabledSources: {id},
      );
      final results = outcome.results
          .where((r) => r.candidate.sourceId == id)
          .toList();
      if (!mounted || requestSeq != _searchSeq) return const [];
      setState(() {
        _resultsBySource[id] = results;
        _loadingSources.remove(id);
        if (outcome.failedSourceCount > 0) {
          _failedSources.add(id);
          _fetchedSources.remove(id);
        } else {
          _failedSources.remove(id);
          _fetchedSources.add(id);
        }
      });
      // Immediately pre-select the best visible candidate and kick off loading
      // its cover as soon as fast sources return, without waiting for slower
      // sources. Once the user manually clicks any item, lock their choice.
      if (autoUpgradeSelection &&
          !_userHasManuallySelected &&
          results.isNotEmpty) {
        final visible = _visibleCandidates;
        if (visible.isNotEmpty) {
          final top = visible.first;
          final shouldUpgrade =
              _selected == null ||
              (_selected != top &&
                  AudioProvider.compareOnlineMatchResults(top, _selected!) < 0);
          if (shouldUpgrade) {
            unawaited(_selectCandidate(top));
          }
        }
      }
      return results;
    } on Object {
      if (!mounted || requestSeq != _searchSeq) return const [];
      setState(() {
        _resultsBySource[id] = const [];
        _fetchedSources.remove(id);
        _failedSources.add(id);
        _loadingSources.remove(id);
      });
      return const [];
    }
  }

  Future<void> _toggleSource(MetadataSourceId id) async {
    if (_isSaving || _isSearching || _loadingSources.contains(id)) return;
    final isSelected = _enabledSources.contains(id);
    if (isSelected) {
      if (_enabledSources.length == 1) {
        return;
      }
      setState(() {
        _enabledSources.remove(id);
      });
      context.read<AudioProvider>().setMetadataEnabledSources([
        for (final sourceId in MetadataSourceRegistry.allIds)
          if (_enabledSources.contains(sourceId)) sourceId,
      ]);
      final visible = _visibleCandidates;
      if (_selected != null && !visible.contains(_selected)) {
        if (visible.isNotEmpty) {
          await _selectCandidate(visible.first);
        } else {
          ++_coverSeq;
          setState(() {
            _selected = null;
            _cover = null;
            _coverRequested = false;
            _coverState = MetadataCoverLoadState.unavailable;
          });
        }
      }
      return;
    }
    setState(() => _enabledSources.add(id));
    context.read<AudioProvider>().setMetadataEnabledSources([
      for (final sourceId in MetadataSourceRegistry.allIds)
        if (_enabledSources.contains(sourceId)) sourceId,
    ]);
    if (_fetchedSources.contains(id)) {
      final visible = _visibleCandidates;
      if (_selected == null && visible.isNotEmpty) {
        await _selectCandidate(visible.first);
      }
      return;
    }
    final requestSeq = _searchSeq;
    setState(() {
      _failedSources.remove(id);
      _loadingSources.add(id);
    });
    await _fetchSource(id, requestSeq, _activeCustomKeyword);
    if (!mounted || requestSeq != _searchSeq) return;
    final visible = _visibleCandidates;
    if (_selected == null && visible.isNotEmpty) {
      await _selectCandidate(visible.first);
    }
  }

  Future<void> _selectCandidate(
    MetadataMatchResult match, {
    bool isManual = false,
  }) async {
    if (_isSaving) return;
    if (isManual) {
      _userHasManuallySelected = true;
    }
    final requestSeq = ++_coverSeq;
    final provider = context.read<AudioProvider>();
    final sameTitle = _sameText(match.candidate.title, widget.file.title);
    // Compare both sides through the same formatter: trackArtist always joins
    // with ';', while the candidate uses the user's configured separator.
    final sameArtist = _sameText(
      provider.formatCandidateTrackArtist(match.candidate.artists),
      provider.formatCandidateTrackArtist(widget.file.trackArtistParts),
    );
    final sameAlbum = _sameText(match.candidate.album, widget.file.album);
    setState(() {
      _selected = match;
      _cover = null;
      _coverRequested = false;
      _coverState = MetadataCoverLoadState.loading;
      _userUncheckedTitle = sameTitle;
      _userUncheckedArtist = sameArtist;
      _userUncheckedAlbum = sameAlbum;
    });
    await _loadCover(match.candidate, requestSeq);
  }

  bool _sameText(String candidate, String current) =>
      candidate.trim() == current.trim();

  Future<void> _loadCover(MetadataCandidate candidate, int requestSeq) async {
    if (_coverRequested) return;
    _coverRequested = true;
    if (!candidate.hasCoverSource) {
      if (mounted && requestSeq == _coverSeq) {
        setState(() => _coverState = MetadataCoverLoadState.unavailable);
      }
      return;
    }
    if (mounted && requestSeq == _coverSeq) {
      setState(() => _coverState = MetadataCoverLoadState.loading);
    }
    final provider = context.read<AudioProvider>();
    try {
      final result = await provider.fetchOnlineCoverResult(candidate);
      if (!mounted || requestSeq != _coverSeq) return;
      setState(() {
        _cover = result.cover;
        _coverState = switch (result.status) {
          CoverFetchStatus.loaded when result.cover != null =>
            MetadataCoverLoadState.loaded,
          CoverFetchStatus.notFound => MetadataCoverLoadState.unavailable,
          _ => MetadataCoverLoadState.failed,
        };
      });
    } on Object {
      if (!mounted || requestSeq != _coverSeq) return;
      setState(() => _coverState = MetadataCoverLoadState.failed);
    }
  }

  Future<void> _retryCover() async {
    final selected = _selected;
    if (_isSaving ||
        selected == null ||
        _coverState != MetadataCoverLoadState.failed) {
      return;
    }
    final requestSeq = ++_coverSeq;
    _coverRequested = false;
    setState(() {
      _cover = null;
      _coverState = MetadataCoverLoadState.loading;
    });
    await _loadCover(selected.candidate, requestSeq);
  }

  Future<void> _applySelected() async {
    final selected = _selected;
    if (!_canApply || selected == null) return;
    final applyTitle = _effectiveApplyTitle;
    final applyArtist = _effectiveApplyArtist;
    final applyAlbum = _effectiveApplyAlbum;
    final applyCover = _effectiveApplyCover;
    final cover = applyCover ? _cover : null;
    final coverSaveTarget = _coverSaveTarget;
    final provider = context.read<AudioProvider>();
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);

    setState(() => _isSaving = true);
    try {
      if (applyCover && coverSaveTarget != CoverSaveTarget.embedded) {
        final existingSidecar = await provider.loadSidecarCover(widget.file);
        if (!mounted) return;
        if (existingSidecar != null && existingSidecar.isFolderShared) {
          final confirmed = await confirmOverwriteSharedSidecar(
            context,
            l10n,
            existingSidecar.fileName,
          );
          if (!mounted) return;
          if (!confirmed) {
            setState(() => _isSaving = false);
            return;
          }
        }
      }

      final applied = await provider.applyOnlineMetadata(
        widget.file,
        title: applyTitle ? selected.candidate.title : null,
        trackArtist: applyArtist
            ? provider.formatCandidateTrackArtist(selected.candidate.artists)
            : null,
        album: applyAlbum ? selected.candidate.album : null,
        updateCover: applyCover,
        cover: cover,
        coverSaveTarget: coverSaveTarget,
      );
      if (!mounted) return;
      if (!applied) {
        setState(() => _isSaving = false);
        return;
      }
      final displayName = applyTitle
          ? selected.candidate.title
          : (widget.file.title.isNotEmpty
                ? widget.file.title
                : widget.file.originalFileName);
      BragiMintSnackBar.showFloating(
        context,
        message: l10n.metadataSearchAppliedSuccess(displayName),
        coversWindow: false,
      );
      navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(error, l10n),
      );
    }
  }

  Future<void> _showDisclaimerDialog() async {
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.metadataSourceDisclaimerTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.settingDisclaimerTooltipMaxWidth,
          ),
          child: Text(l10n.metadataSourceDisclaimerBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final candidates = _visibleCandidates;
    final failedEnabledCount = _enabledSources
        .where(_failedSources.contains)
        .length;
    final allEnabledFailed =
        _enabledSources.isNotEmpty &&
        _enabledSources.every(_failedSources.contains) &&
        candidates.isEmpty;

    return PopScope(
      canPop: !_isSaving,
      child: SearchSplitDialogShell(
        title: l10n.metadataSearchDialogTitle,
        closeTooltip: l10n.close,
        onClose: _isSaving ? null : () => Navigator.of(context).pop(),
        maxWidth: AppConstants.metadataDialogMaxWidth,
        maxHeight: AppConstants.metadataDialogMaxHeight,
        headerActions: [
          IconButton(
            tooltip: l10n.metadataSourceDisclaimerTitle,
            onPressed: _isSaving ? null : _showDisclaimerDialog,
            icon: const Icon(Icons.info_outline, size: 18),
          ),
        ],
        keywordController: _keywordController,
        keywordHint: l10n.metadataSearchKeywordHint,
        keywordErrorText: _showEmptyKeywordError
            ? l10n.lyricsSearchKeywordRequired
            : null,
        searchActionLabel: l10n.lyricsSearchAction,
        isBusy: _isSaving,
        isSearching: _isSearching,
        isKeywordEmpty: _isKeywordEmpty,
        onSearch: () => _runFullSearch(),
        subHeader: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppConstants.spacingSmall),
            Text(
              l10n.metadataSearchSourcesLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingExtraSmall),
            MetadataSearchSourceChips(
              enabledSources: _enabledSources,
              loadingSources: _loadingSources,
              isDisabled: _isSaving || _isSearching,
              onToggleSource: _toggleSource,
            ),
            if (failedEnabledCount > 0 && !_isSearching && !allEnabledFailed)
              Padding(
                padding: const EdgeInsets.only(top: AppConstants.spacingSmall),
                child: Text(
                  l10n.metadataSearchPartialFailed(
                    failedEnabledCount,
                    _enabledSources.length,
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        resultsPane: MetadataSearchResultsPane(
          candidates: candidates,
          selected: _selected,
          isAnyLoading: _isSearching || _loadingSources.isNotEmpty,
          allFailed: allEnabledFailed,
          isSaving: _isSaving,
          onSelect: (match) => _selectCandidate(match, isManual: true),
        ),
        previewPane: MetadataSearchPreviewPane(
          file: widget.file,
          selected: _selected,
          cover: _cover,
          coverState: _coverState,
          coverSaveTarget: _coverSaveTarget,
          isSaving: _isSaving,
          userUncheckedCover: _userUncheckedCover,
          effectiveApplyTitle: _effectiveApplyTitle,
          effectiveApplyArtist: _effectiveApplyArtist,
          effectiveApplyAlbum: _effectiveApplyAlbum,
          onRetryCover: _retryCover,
          onToggleCover: (value) => setState(() {
            _userToggledCover = true;
            _userUncheckedCover = value == false;
          }),
          onCoverSaveTargetChanged: (target) {
            setState(() => _coverSaveTarget = target);
            context.read<AudioProvider>().setCoverSaveTarget(target);
          },
          onToggleTitle: (checked) =>
              setState(() => _userUncheckedTitle = !checked),
          onToggleArtist: (checked) =>
              setState(() => _userUncheckedArtist = !checked),
          onToggleAlbum: (checked) =>
              setState(() => _userUncheckedAlbum = !checked),
        ),
        footer: Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: AppConstants.spacingSmall,
            runSpacing: AppConstants.spacingExtraSmall,
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                child: Text(l10n.cancel),
              ),
              FilledButton.icon(
                onPressed: _canApply ? _applySelected : null,
                icon: const Icon(Icons.check),
                label: Text(l10n.metadataSearchApplyAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
