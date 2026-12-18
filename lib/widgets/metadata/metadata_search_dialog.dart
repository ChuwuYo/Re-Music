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

/// Single-track online metadata search, preview, and selective-apply dialog.
///
/// All network, cover, and tag operations are delegated to [AudioProvider].
class MetadataSearchDialog extends StatefulWidget {
  const MetadataSearchDialog({super.key, required this.file});

  final AudioFile file;

  @override
  State<MetadataSearchDialog> createState() => _MetadataSearchDialogState();
}

enum _CoverLoadState { loading, loaded, unavailable, failed }

class _MetadataSearchDialogState extends State<MetadataSearchDialog> {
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
  _CoverLoadState _coverState = _CoverLoadState.loading;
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

  bool _initialSearchScheduled = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;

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
      _coverState == _CoverLoadState.loaded &&
      _cover != null;

  bool get _isWaitingForWantedCover =>
      !_userUncheckedCover && _coverState == _CoverLoadState.loading;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialSearchScheduled) return;
    _initialSearchScheduled = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runFullSearch(useStructuredMetadata: true);
      });
      return;
    }
    // Start only after the opening transition so it remains frame-stable.
    _routeAnimation = animation;
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      _detachRouteListener();
      if (mounted) _runFullSearch(useStructuredMetadata: true);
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
      _coverState = _CoverLoadState.loading;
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
            _coverState = _CoverLoadState.unavailable;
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
      _coverState = _CoverLoadState.loading;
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
        setState(() => _coverState = _CoverLoadState.unavailable);
      }
      return;
    }
    if (mounted && requestSeq == _coverSeq) {
      setState(() => _coverState = _CoverLoadState.loading);
    }
    final provider = context.read<AudioProvider>();
    try {
      final result = await provider.fetchOnlineCoverResult(candidate);
      if (!mounted || requestSeq != _coverSeq) return;
      setState(() {
        _cover = result.cover;
        _coverState = switch (result.status) {
          CoverFetchStatus.loaded when result.cover != null =>
            _CoverLoadState.loaded,
          CoverFetchStatus.notFound => _CoverLoadState.unavailable,
          _ => _CoverLoadState.failed,
        };
      });
    } on Object {
      if (!mounted || requestSeq != _coverSeq) return;
      setState(() => _coverState = _CoverLoadState.failed);
    }
  }

  Future<void> _retryCover() async {
    final selected = _selected;
    if (_isSaving ||
        selected == null ||
        _coverState != _CoverLoadState.failed) {
      return;
    }
    final requestSeq = ++_coverSeq;
    _coverRequested = false;
    setState(() {
      _cover = null;
      _coverState = _CoverLoadState.loading;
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
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(l10n.coverSidecarSharedConfirmTitle),
              content: Text(
                l10n.coverSidecarSharedConfirmBody(existingSidecar.fileName),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(l10n.confirm),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (confirmed != true) {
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
        adaptiveHorizontalMargin: true,
        coversWindow: false,
      );
      navigator.pop();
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
    final failedEnabledCount = _enabledSources
        .where(_failedSources.contains)
        .length;
    final allEnabledFailed =
        _enabledSources.isNotEmpty &&
        _enabledSources.every(_failedSources.contains) &&
        _visibleCandidates.isEmpty;

    return PopScope(
      canPop: !_isSaving,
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
                        l10n.metadataSearchDialogTitle,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.metadataSourceDisclaimerTitle,
                      onPressed: _isSaving ? null : _showDisclaimerDialog,
                      icon: const Icon(Icons.info_outline, size: 18),
                    ),
                    IconButton(
                      tooltip: l10n.close,
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(),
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
                          hintText: l10n.metadataSearchKeywordHint,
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
                          if (!_isSearching && !_isSaving) _runFullSearch();
                        },
                      ),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    FilledButton.tonalIcon(
                      onPressed: _isSearching || _isSaving || _isKeywordEmpty
                          ? null
                          : () => _runFullSearch(),
                      icon: const Icon(Icons.search),
                      label: Text(l10n.lyricsSearchAction),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingSmall),
                Text(
                  l10n.metadataSearchSourcesLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppConstants.spacingExtraSmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final descriptor
                          in MetadataSourceRegistry.descriptors)
                        _buildSourceChip(descriptor, l10n),
                    ],
                  ),
                ),
                if (failedEnabledCount > 0 &&
                    !_isSearching &&
                    !allEnabledFailed)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: AppConstants.spacingSmall,
                    ),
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
                const SizedBox(height: AppConstants.spacingMedium),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: _buildResultsPane(context)),
                      const SizedBox(width: AppConstants.spacingMedium),
                      Expanded(flex: 6, child: _buildPreviewPane(context)),
                    ],
                  ),
                ),
                const SizedBox(height: AppConstants.spacingMedium),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: AppConstants.spacingSmall,
                    runSpacing: AppConstants.spacingExtraSmall,
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSourceChip(
    MetadataSourceDescriptor descriptor,
    AppLocalizations l10n,
  ) {
    final isSelected = _enabledSources.contains(descriptor.id);
    final isLastSource = isSelected && _enabledSources.length == 1;
    final isChipLoading = _loadingSources.contains(descriptor.id);
    final isDisabled = _isSaving || _isSearching || isChipLoading;
    final chip = FilterChip(
      avatar: isChipLoading
          ? const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            )
          : null,
      label: Text(descriptor.labelBuilder(l10n)),
      selected: isSelected,
      onSelected: isDisabled ? null : (_) => _toggleSource(descriptor.id),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    if (!isLastSource) return chip;
    return Tooltip(message: l10n.metadataSearchSourceKeepOne, child: chip);
  }

  Widget _buildResultsPane(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final candidates = _visibleCandidates;
    final isAnyLoading = _isSearching || _loadingSources.isNotEmpty;
    final allFailed =
        _enabledSources.isNotEmpty &&
        _enabledSources.every(_failedSources.contains) &&
        candidates.isEmpty;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: isAnyLoading && candidates.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : candidates.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spacingMedium),
                child: Text(
                  allFailed && !isAnyLoading
                      ? AppLocalizations.of(context)!.metadataSearchAllFailed
                      : AppLocalizations.of(context)!.metadataSearchEmpty,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          : ListView.separated(
              itemCount: candidates.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final match = candidates[index];
                final candidate = match.candidate;
                final isSelected = _selected == match;
                final l10n = AppLocalizations.of(context)!;
                final provider = context.read<AudioProvider>();
                final durationMs = candidate.durationMs ?? 0;
                final duration = durationMs > 0
                    ? '${(durationMs ~/ 60000).toString().padLeft(2, '0')}:${((durationMs % 60000) ~/ 1000).toString().padLeft(2, '0')}'
                    : null;
                return ListTile(
                  dense: true,
                  selected: isSelected,
                  selectedColor: scheme.primary,
                  title: Text(
                    candidate.title,
                    style: isSelected
                        ? const TextStyle(fontWeight: FontWeight.w600)
                        : null,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      provider.formatCandidateTrackArtist(candidate.artists),
                      if (candidate.album.trim().isNotEmpty) candidate.album,
                      MetadataSourceRegistry.labelOf(candidate.sourceId, l10n),
                      ?duration,
                      '${(match.score * 100).round()}%',
                    ].where((part) => part.isNotEmpty).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: _isSaving
                      ? null
                      : () => _selectCandidate(match, isManual: true),
                );
              },
            ),
    );
  }

  Widget _buildPreviewPane(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMediumSmall),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: _selected == null
          ? Center(
              child: Text(
                AppLocalizations.of(context)!.metadataSearchPreviewPlaceholder,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCoverCard(context),
                  const SizedBox(height: AppConstants.spacingMedium),
                  _buildFieldDiff(context),
                  const SizedBox(height: AppConstants.spacingSmall),
                  Text(
                    AppLocalizations.of(context)!.metadataSearchPreservedNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildCoverCard(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cover = _cover;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppConstants.borderRadiusMedium),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingSmall),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(
                AppConstants.borderRadiusMedium,
              ),
              child: Container(
                width: 96,
                height: 96,
                color: scheme.surfaceContainerHighest,
                child: cover != null
                    ? Image.memory(
                        cover.bytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _coverPlaceholder(context),
                      )
                    : _coverState == _CoverLoadState.loading
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _coverPlaceholder(context),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_coverState == _CoverLoadState.loading)
                    Text(l10n.metadataSearchCoverLoading)
                  else if (cover != null)
                    Text(
                      '${cover.formatLabel} · ${cover.dimensionsLabel ?? l10n.coverDimensionsUnknown} · ${CoverImageService.formatByteSize(cover.sizeBytes)}',
                      style: theme.textTheme.bodySmall,
                    )
                  else ...[
                    Text(
                      _coverState == _CoverLoadState.failed
                          ? l10n.metadataSearchCoverLoadFailed
                          : l10n.metadataSearchCoverUnavailable,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (_coverState == _CoverLoadState.failed)
                      TextButton(
                        onPressed: _isSaving ? null : _retryCover,
                        child: Text(l10n.metadataSearchCoverRetry),
                      ),
                  ],
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value:
                        (_coverState == _CoverLoadState.loading ||
                            cover != null) &&
                        !_userUncheckedCover,
                    onChanged:
                        (cover == null &&
                                _coverState != _CoverLoadState.loading) ||
                            _isSaving
                        ? null
                        : (value) => setState(() {
                            _userToggledCover = true;
                            _userUncheckedCover = value == false;
                          }),
                    title: Text(l10n.metadataSearchApplyCover),
                  ),
                  if ((_coverState == _CoverLoadState.loading ||
                          cover != null) &&
                      !_userUncheckedCover) ...[
                    const SizedBox(height: AppConstants.spacingExtraSmall),
                    Wrap(
                      spacing: AppConstants.spacingExtraSmall,
                      runSpacing: AppConstants.spacingExtraSmall,
                      children: [
                        for (final target in CoverSaveTarget.values)
                          ChoiceChip(
                            label: Text(_coverSaveTargetLabel(target, l10n)),
                            selected: _coverSaveTarget == target,
                            onSelected: _isSaving
                                ? null
                                : (_) {
                                    setState(() => _coverSaveTarget = target);
                                    context
                                        .read<AudioProvider>()
                                        .setCoverSaveTarget(target);
                                  },
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                      ],
                    ),
                    if (_coverSaveTarget != CoverSaveTarget.embedded)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppConstants.spacingTiny,
                        ),
                        child: Text(
                          l10n.coverSidecarEmptySubtitle(
                            context
                                .read<AudioProvider>()
                                .previewSidecarCoverTarget(
                                  widget.file,
                                  cover: cover,
                                )
                                .fileName,
                          ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _coverSaveTargetLabel(CoverSaveTarget target, AppLocalizations l10n) {
    return switch (target) {
      CoverSaveTarget.embedded => l10n.coverSaveTargetEmbedded,
      CoverSaveTarget.sidecar => l10n.coverSaveTargetSidecar,
      CoverSaveTarget.both => l10n.coverSaveTargetBoth,
    };
  }

  Widget _coverPlaceholder(BuildContext context) {
    return Icon(
      _coverState == _CoverLoadState.failed
          ? Icons.broken_image_outlined
          : Icons.music_note_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }

  Widget _buildFieldDiff(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    final candidate = _selected!.candidate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.metadataSearchFieldsTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        _buildFieldRow(
          context,
          label: l10n.metadataTitle,
          currentValue: widget.file.title,
          candidateValue: candidate.title,
          value: _effectiveApplyTitle,
          onChanged: (checked) =>
              setState(() => _userUncheckedTitle = !checked),
        ),
        _buildFieldRow(
          context,
          label: l10n.metadataTrackArtist,
          currentValue: provider.formatCandidateTrackArtist(
            widget.file.trackArtistParts,
          ),
          candidateValue: provider.formatCandidateTrackArtist(
            candidate.artists,
          ),
          value: _effectiveApplyArtist,
          onChanged: (checked) =>
              setState(() => _userUncheckedArtist = !checked),
        ),
        _buildFieldRow(
          context,
          label: l10n.metadataAlbum,
          currentValue: widget.file.album,
          candidateValue: candidate.album,
          value: _effectiveApplyAlbum,
          onChanged: (checked) =>
              setState(() => _userUncheckedAlbum = !checked),
        ),
      ],
    );
  }

  Widget _buildFieldRow(
    BuildContext context, {
    required String label,
    required String currentValue,
    required String candidateValue,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final hasCandidate = candidateValue.trim().isNotEmpty;
    return InkWell(
      onTap: hasCandidate && !_isSaving ? () => onChanged(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: hasCandidate && value,
              onChanged: hasCandidate && !_isSaving
                  ? (checked) => onChanged(checked ?? false)
                  : null,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: AppConstants.spacingSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  Text(
                    '${currentValue.trim().isEmpty ? l10n.metadataSearchFieldEmpty : currentValue} → ${hasCandidate ? candidateValue : l10n.metadataSearchFieldEmpty}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
