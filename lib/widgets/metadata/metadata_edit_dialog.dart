import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/audio_file.dart';
import '../../providers/audio_provider.dart';
import '../../services/cover_image_service.dart';
import '../../services/error_message_mapper.dart';
import '../common/bragimint_snack_bar.dart';
import '../common/category_tab_bar.dart';
import 'metadata_cover_section.dart';
import 'metadata_extended_section.dart';
import 'metadata_primary_section.dart';
import 'overflow_text_field.dart';

enum _MetadataDialogTab { tags, cover }

/// Comprehensive audio metadata editor dialog supporting standard writable tags
/// and single-track embedded + external sidecar cover management.
class MetadataEditDialog extends StatefulWidget {
  final AudioFile file;

  const MetadataEditDialog({super.key, required this.file});

  @override
  State<MetadataEditDialog> createState() => _MetadataEditDialogState();
}

class _MetadataEditDialogState extends State<MetadataEditDialog>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  _MetadataDialogTab _selectedTab = _MetadataDialogTab.tags;
  late final AnimationController _tabAnimationController;
  late final Animation<double> _tabAnimation;

  bool _isSubmitting = false;
  bool _isCoverLoading = true;
  bool _isCoverBusy = false;
  bool _isCompressing = false;
  bool _isCompressionExpanded = false;
  CoverCarrier _activeCarrier = CoverCarrier.embedded;

  // Embedded cover draft state
  CoverImageData? _originalEmbeddedCover;
  CoverImageData? _draftEmbeddedCover;
  bool _embeddedDirty = false;
  CoverDraftState _embeddedDraftState = CoverDraftState.original;
  CoverCompressionResult? _embeddedCompressionResult;

  // External sidecar cover draft state
  SidecarCoverInfo? _originalSidecarInfo;
  CoverImageData? _draftSidecarCover;
  bool _sidecarDirty = false;
  CoverDraftState _sidecarDraftState = CoverDraftState.original;
  CoverCompressionResult? _sidecarCompressionResult;

  late int _compressionQuality;
  late int _compressionMaxDimension;

  // Full-width title
  late final TextEditingController _titleController;

  // Primary fields
  late final TextEditingController _trackArtistController;
  late final TextEditingController _albumArtistController;
  late final TextEditingController _albumController;
  late final TextEditingController _trackNumberController;
  late final TextEditingController _trackTotalController;
  late final TextEditingController _yearController;
  late final TextEditingController _genreController;

  // Right column fields (comment & extended)
  late final TextEditingController _commentController;
  late final TextEditingController _discNumberController;
  late final TextEditingController _discTotalController;
  late final TextEditingController _bpmController;

  late final List<TextEditingController> _tagControllers;
  late List<String> _initialTagSnapshot;
  bool _tagsDirty = false;

  bool get _isBusy => _isSubmitting || _isCoverBusy || _isCompressing;

  bool get _hasUnsavedChanges => _tagsDirty || _embeddedDirty || _sidecarDirty;

  CoverImageData? get _activeDraftCover =>
      _activeCarrier == CoverCarrier.embedded
      ? _draftEmbeddedCover
      : _draftSidecarCover;

  bool get _activeCarrierDirty =>
      _activeCarrier == CoverCarrier.embedded ? _embeddedDirty : _sidecarDirty;

  CoverDraftState get _activeDraftState =>
      _activeCarrier == CoverCarrier.embedded
      ? _embeddedDraftState
      : _sidecarDraftState;

  CoverCompressionResult? get _activeCompressionResult =>
      _activeCarrier == CoverCarrier.embedded
      ? _embeddedCompressionResult
      : _sidecarCompressionResult;

  @override
  void initState() {
    super.initState();
    _tabAnimationController = AnimationController(
      vsync: this,
      duration: AppConstants.settingsTabTransitionDuration,
      value: 0.0,
    );
    _tabAnimation = CurvedAnimation(
      parent: _tabAnimationController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic,
    );
    final file = widget.file;
    final metadata = file.metadata;
    final audioProvider = context.read<AudioProvider>();

    _compressionQuality = audioProvider.coverCompressionQuality;
    _compressionMaxDimension = audioProvider.coverCompressionMaxDimension;

    _titleController = TextEditingController(text: metadata?.title ?? '');
    _trackArtistController = TextEditingController(text: file.trackArtist);
    _albumArtistController = TextEditingController(text: file.albumArtist);
    _albumController = TextEditingController(text: metadata?.album ?? '');
    _trackNumberController = TextEditingController(
      text: metadata?.trackNumber?.toString() ?? '',
    );
    _trackTotalController = TextEditingController(
      text: metadata?.trackTotal?.toString() ?? '',
    );
    _yearController = TextEditingController(
      text: metadata?.year?.year.toString() ?? '',
    );
    _genreController = TextEditingController(
      text: (metadata?.genres ?? []).join(', '),
    );

    _commentController = TextEditingController(text: file.comment ?? '');
    _discNumberController = TextEditingController(
      text: file.discNumber?.toString() ?? '',
    );
    _discTotalController = TextEditingController(
      text: file.discTotal?.toString() ?? '',
    );
    _bpmController = TextEditingController(
      text: file.bpm != null ? file.bpm.toString() : '',
    );

    _tagControllers = [
      _titleController,
      _trackArtistController,
      _albumArtistController,
      _albumController,
      _trackNumberController,
      _trackTotalController,
      _yearController,
      _genreController,
      _commentController,
      _discNumberController,
      _discTotalController,
      _bpmController,
    ];
    _initialTagSnapshot = _captureTagSnapshot();
    for (final controller in _tagControllers) {
      controller.addListener(_onTagFieldChanged);
    }

    _loadInitialCovers();
  }

  List<String> _captureTagSnapshot() =>
      _tagControllers.map((c) => c.text).toList(growable: false);

  bool _computeTagsDirty() {
    for (var i = 0; i < _tagControllers.length; i++) {
      if (_tagControllers[i].text != _initialTagSnapshot[i]) return true;
    }
    return false;
  }

  void _onTagFieldChanged() {
    if (!mounted) return;
    final nextDirty = _computeTagsDirty();
    if (nextDirty != _tagsDirty) {
      setState(() => _tagsDirty = nextDirty);
    }
  }

  Future<void> _loadInitialCovers() async {
    final provider = context.read<AudioProvider>();
    CoverImageData? embedded;
    SidecarCoverInfo? sidecar;
    try {
      final results = await Future.wait<Object?>([
        provider.loadEmbeddedCover(widget.file).catchError((_) => null),
        provider.loadSidecarCover(widget.file).catchError((_) => null),
      ]);
      embedded = results[0] as CoverImageData?;
      sidecar = results[1] as SidecarCoverInfo?;
    } catch (_) {
      // Keep null defaults if initial cover read fails.
    }
    if (!mounted) return;
    setState(() {
      _originalEmbeddedCover = embedded;
      if (!_embeddedDirty) {
        _draftEmbeddedCover = embedded;
      }
      _originalSidecarInfo = sidecar;
      if (!_sidecarDirty) {
        _draftSidecarCover = sidecar?.cover;
      }
      if (embedded == null && sidecar != null && !_embeddedDirty) {
        _activeCarrier = CoverCarrier.sidecar;
      }
      _isCoverLoading = false;
    });
  }

  @override
  void dispose() {
    _tabAnimationController.dispose();
    for (final controller in _tagControllers) {
      controller.removeListener(_onTagFieldChanged);
      controller.dispose();
    }
    super.dispose();
  }

  void _selectTab(_MetadataDialogTab tab) {
    if (_isBusy || _selectedTab == tab) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _selectedTab = tab;
    });
    final target = tab == _MetadataDialogTab.tags ? 0.0 : 1.0;
    if (disableAnimations) {
      _tabAnimationController.value = target;
    } else {
      _tabAnimationController.animateTo(
        target,
        duration: AppConstants.settingsTabTransitionDuration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _selectCarrier(CoverCarrier carrier) {
    if (_isBusy || _activeCarrier == carrier) return;
    setState(() {
      _activeCarrier = carrier;
      _isCompressionExpanded = false;
    });
  }

  void _toggleCompressionPanel() {
    if (_isBusy || _isCoverLoading || _activeDraftCover == null) return;
    setState(() {
      _isCompressionExpanded = !_isCompressionExpanded;
    });
  }

  void _setActiveCoverDraft({
    required CoverImageData? cover,
    required bool dirty,
    required CoverDraftState state,
    required CoverCompressionResult? compressionResult,
  }) {
    if (_activeCarrier == CoverCarrier.embedded) {
      _draftEmbeddedCover = cover;
      _embeddedDirty = dirty;
      _embeddedDraftState = state;
      _embeddedCompressionResult = compressionResult;
    } else {
      _draftSidecarCover = cover;
      _sidecarDirty = dirty;
      _sidecarDraftState = state;
      _sidecarCompressionResult = compressionResult;
    }
    if (cover == null) {
      _isCompressionExpanded = false;
    }
  }

  Future<void> _handleReplaceCover() async {
    if (_isBusy || _isCoverLoading) return;
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    setState(() {
      _isCoverBusy = true;
    });
    try {
      final picked = await provider.pickReplacementCover(
        dialogTitle: l10n.coverPickDialogTitle,
      );
      if (!mounted) return;
      if (picked != null) {
        setState(() {
          _setActiveCoverDraft(
            cover: picked,
            dirty: true,
            state: CoverDraftState.replaced,
            compressionResult: null,
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(e, l10n),
        adaptiveHorizontalMargin: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCoverBusy = false;
        });
      }
    }
  }

  Future<void> _handleCompressCover() async {
    final current = _activeDraftCover;
    if (_isBusy || _isCoverLoading || current == null) return;
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    setState(() {
      _isCoverBusy = true;
      _isCompressing = true;
    });
    try {
      final result = await provider.compressCover(
        current,
        quality: _compressionQuality,
        maxDimension: _compressionMaxDimension,
      );
      if (!mounted) return;
      if (!result.shouldApply) {
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.coverAlreadyOptimal,
          adaptiveHorizontalMargin: true,
        );
        return;
      }
      setState(() {
        _setActiveCoverDraft(
          cover: result.cover,
          dirty: true,
          state: CoverDraftState.compressed,
          compressionResult: result,
        );
      });
    } catch (e) {
      if (!mounted) return;
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(e, l10n),
        adaptiveHorizontalMargin: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCoverBusy = false;
          _isCompressing = false;
        });
      }
    }
  }

  Future<void> _handleExportCover() async {
    final current = _activeDraftCover;
    if (_isBusy || _isCoverLoading || current == null) return;
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<AudioProvider>();
    setState(() {
      _isCoverBusy = true;
    });
    try {
      final savedPath = await provider.exportCover(
        widget.file,
        current,
        dialogTitle: l10n.coverExportDialogTitle,
      );
      if (!mounted) return;
      if (savedPath != null && savedPath.isNotEmpty) {
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.coverExportSuccess(p.basename(savedPath)),
          adaptiveHorizontalMargin: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(e, l10n),
        adaptiveHorizontalMargin: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCoverBusy = false;
        });
      }
    }
  }

  void _handleRemoveCover() {
    if (_isBusy || _isCoverLoading || _activeDraftCover == null) return;
    setState(() {
      final hasOriginal = _activeCarrier == CoverCarrier.embedded
          ? _originalEmbeddedCover != null
          : _originalSidecarInfo != null;
      _setActiveCoverDraft(
        cover: null,
        dirty: hasOriginal,
        state: hasOriginal
            ? CoverDraftState.pendingRemoval
            : CoverDraftState.original,
        compressionResult: null,
      );
    });
  }

  void _handleRestoreCover() {
    if (_isBusy) return;
    setState(() {
      if (_activeCarrier == CoverCarrier.embedded) {
        _draftEmbeddedCover = _originalEmbeddedCover;
        _embeddedDirty = false;
        _embeddedDraftState = CoverDraftState.original;
        _embeddedCompressionResult = null;
      } else {
        _draftSidecarCover = _originalSidecarInfo?.cover;
        _sidecarDirty = false;
        _sidecarDraftState = CoverDraftState.original;
        _sidecarCompressionResult = null;
      }
      _isCompressionExpanded = false;
    });
  }

  void _handleCopyFromOtherCarrier() {
    if (_isBusy || _isCoverLoading) return;
    final sourceCover = _activeCarrier == CoverCarrier.embedded
        ? _draftSidecarCover
        : _draftEmbeddedCover;
    if (sourceCover == null) return;
    setState(() {
      _setActiveCoverDraft(
        cover: sourceCover,
        dirty: true,
        state: CoverDraftState.replaced,
        compressionResult: null,
      );
    });
  }

  Future<bool> _confirmSharedSidecarMutation(String fileName) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.coverSidecarSharedConfirmTitle),
        content: Text(l10n.coverSidecarSharedConfirmBody(fileName)),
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
    return confirmed == true;
  }

  Future<void> _applyChanges({required bool close}) async {
    if (_isBusy) return;
    if (!_hasUnsavedChanges) {
      if (close) Navigator.of(context).pop();
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      if (_selectedTab != _MetadataDialogTab.tags) {
        _selectTab(_MetadataDialogTab.tags);
      }
      return;
    }

    final provider = context.read<AudioProvider>();
    final sidecarPreview = provider.previewSidecarCoverTarget(
      widget.file,
      cover: _draftSidecarCover,
      existingSidecarPath: _originalSidecarInfo?.path,
    );
    final sidecarIsFolderShared =
        _originalSidecarInfo?.isFolderShared ??
        (sidecarPreview.scope == SidecarCoverScope.folderShared);
    final mutatesExistingSharedSidecar =
        _sidecarDirty &&
        _originalSidecarInfo != null &&
        _originalSidecarInfo!.isFolderShared;

    if (mutatesExistingSharedSidecar) {
      final confirmed = await _confirmSharedSidecarMutation(
        _originalSidecarInfo!.fileName,
      );
      if (!confirmed || !mounted) return;
    } else if (_sidecarDirty &&
        sidecarIsFolderShared &&
        _draftSidecarCover != null) {
      // Newly creating a folder-shared cover does not overwrite an existing file,
      // so no blocking modal is needed; the inline notice already informs the user.
    }

    setState(() {
      _isSubmitting = true;
    });

    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final hostContext = navigator.context;
    final needAudioWrite = _tagsDirty || _embeddedDirty;
    final needSidecarWrite = _sidecarDirty;
    var audioWriteSucceeded = false;

    try {
      if (needAudioWrite) {
        await provider.updateMetadata(
          widget.file,
          title: _titleController.text,
          trackArtist: _trackArtistController.text,
          albumArtist: _albumArtistController.text,
          album: _albumController.text,
          trackNumber: _trackNumberController.text,
          trackTotal: _trackTotalController.text,
          year: _yearController.text,
          genre: _genreController.text,
          comment: _commentController.text,
          discNumber: int.tryParse(_discNumberController.text.trim()),
          discTotal: int.tryParse(_discTotalController.text.trim()),
          bpm: double.tryParse(_bpmController.text.trim()),
          updateCover: _embeddedDirty,
          cover: _draftEmbeddedCover,
        );
        audioWriteSucceeded = true;
        if (mounted) {
          _initialTagSnapshot = _captureTagSnapshot();
          _tagsDirty = false;
          _originalEmbeddedCover = _draftEmbeddedCover;
          _embeddedDirty = false;
          _embeddedDraftState = CoverDraftState.original;
          _embeddedCompressionResult = null;
        }
      }

      if (needSidecarWrite) {
        SidecarCoverInfo? committedSidecar;
        if (_draftSidecarCover != null) {
          committedSidecar = await provider.saveSidecarCover(
            widget.file,
            _draftSidecarCover!,
            existingSidecarPath: _originalSidecarInfo?.path,
          );
        } else if (_originalSidecarInfo != null) {
          await provider.removeSidecarCover(
            widget.file,
            _originalSidecarInfo!.path,
          );
          committedSidecar = null;
        }
        if (mounted) {
          _originalSidecarInfo = committedSidecar;
          _draftSidecarCover = committedSidecar?.cover;
          _sidecarDirty = false;
          _sidecarDraftState = CoverDraftState.original;
          _sidecarCompressionResult = null;
        }
      }

      if (!mounted) return;

      if (close) {
        navigator.pop();
        if (hostContext.mounted) {
          BragiMintSnackBar.showFloating(
            hostContext,
            message: l10n.metadataSavedSuccess,
            adaptiveHorizontalMargin: true,
          );
        }
      } else {
        setState(() {
          _isSubmitting = false;
          _isCompressionExpanded = false;
        });
        BragiMintSnackBar.showFloating(
          context,
          message: l10n.metadataSavedSuccess,
          adaptiveHorizontalMargin: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      final formatted = ErrorMessageMapper.format(e, l10n);
      BragiMintSnackBar.showFloating(
        context,
        message: audioWriteSucceeded
            ? l10n.coverPartialSaveWarning(formatted)
            : formatted,
        adaptiveHorizontalMargin: true,
      );
    }
  }

  Widget _buildTagsTab(AppLocalizations l10n) {
    return SingleChildScrollView(
      key: const ValueKey(_MetadataDialogTab.tags),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Full-width Song Title Input
            OverflowTextField(
              controller: _titleController,
              label: l10n.metadataTitle,
              enablePopout: true,
              enabled: !_isBusy,
            ),
            const SizedBox(height: AppConstants.spacingMedium),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Primary Fields
                Expanded(
                  child: MetadataPrimarySection(
                    trackArtistController: _trackArtistController,
                    albumArtistController: _albumArtistController,
                    albumController: _albumController,
                    trackNumberController: _trackNumberController,
                    trackTotalController: _trackTotalController,
                    yearController: _yearController,
                    genreController: _genreController,
                    enabled: !_isBusy,
                  ),
                ),
                const SizedBox(width: AppConstants.spacingLarge),

                // Right Column: Comment & Extended Fields
                Expanded(
                  child: MetadataExtendedSection(
                    commentController: _commentController,
                    discNumberController: _discNumberController,
                    discTotalController: _discTotalController,
                    bpmController: _bpmController,
                    enabled: !_isBusy,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoverTab() {
    final provider = context.read<AudioProvider>();
    final sidecarTarget = provider.previewSidecarCoverTarget(
      widget.file,
      cover: _draftSidecarCover ?? _draftEmbeddedCover,
      existingSidecarPath: _originalSidecarInfo?.path,
    );
    final isSidecarShared =
        _originalSidecarInfo?.isFolderShared ??
        (sidecarTarget.scope == SidecarCoverScope.folderShared);
    final canCopyFromOther = _activeCarrier == CoverCarrier.embedded
        ? _draftSidecarCover != null
        : _draftEmbeddedCover != null;

    return SingleChildScrollView(
      key: const ValueKey(_MetadataDialogTab.cover),
      child: MetadataCoverSection(
        activeCarrier: _activeCarrier,
        onCarrierChanged: _selectCarrier,
        embeddedHasCover: _draftEmbeddedCover != null,
        sidecarHasCover: _draftSidecarCover != null,
        sidecarFileName: _originalSidecarInfo?.fileName,
        sidecarTargetFileName: sidecarTarget.fileName,
        isSidecarFolderShared: isSidecarShared,
        cover: _activeDraftCover,
        isLoading: _isCoverLoading,
        isBusy: _isBusy,
        isCompressing: _isCompressing,
        isCompressionExpanded: _isCompressionExpanded,
        hasPendingChanges: _activeCarrierDirty,
        draftState: _activeDraftState,
        lastCompressionResult: _activeCompressionResult,
        compressionQuality: _compressionQuality,
        compressionMaxDimension: _compressionMaxDimension,
        onQualityChanged: (value) {
          setState(() => _compressionQuality = value);
        },
        onMaxDimensionChanged: (value) {
          setState(() => _compressionMaxDimension = value);
        },
        onToggleCompression: _toggleCompressionPanel,
        onReplace: _handleReplaceCover,
        onExport: _handleExportCover,
        onCompress: _handleCompressCover,
        onRemove: _handleRemoveCover,
        onRestore: _handleRestoreCover,
        onCopyFromOtherCarrier: canCopyFromOther
            ? _handleCopyFromOtherCarrier
            : null,
      ),
    );
  }

  Widget _buildTabPane({
    required _MetadataDialogTab tab,
    required double visibility,
    required double slideX,
    required Widget child,
  }) {
    final isSelected = _selectedTab == tab;
    final isVisible = visibility > 0.001;
    return IgnorePointer(
      ignoring: !isSelected,
      child: ExcludeSemantics(
        excluding: !isSelected,
        child: FocusScope(
          canRequestFocus: isSelected,
          child: TickerMode(
            enabled: isVisible,
            child: Offstage(
              offstage: !isVisible,
              child: Opacity(
                opacity: visibility.clamp(0.0, 1.0),
                child: FractionalTranslation(
                  translation: Offset(slideX, 0),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;
    context.select<AudioProvider, CoverSidecarNaming>(
      (p) => p.coverSidecarNaming,
    );
    final tagsTab = _buildTagsTab(l10n);
    final coverTab = _buildCoverTab();

    final tabItems = <CategoryTabItem<_MetadataDialogTab>>[
      CategoryTabItem(
        value: _MetadataDialogTab.tags,
        icon: Icons.edit_note_outlined,
        label: l10n.metadataTabTags,
      ),
      CategoryTabItem(
        value: _MetadataDialogTab.cover,
        icon: Icons.image_outlined,
        label: l10n.metadataTabCover,
      ),
    ];

    return PopScope(
      canPop: !_isBusy,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppConstants.dialogHorizontalPadding,
          vertical: AppConstants.dialogVerticalPadding,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.metadataDialogMaxWidth,
            maxHeight: AppConstants.metadataDialogMaxHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppConstants.dialogPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header with Title, Filename and Close Button
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.metadataEditorTitle,
                            style: textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.file.originalFileName,
                            style: textTheme.bodySmall?.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.close,
                      onPressed: _isBusy
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingMediumSmall),

                // Smooth dual-tab switcher: Tags | Cover
                CategoryTabBar<_MetadataDialogTab>(
                  items: tabItems,
                  selectedValue: _selectedTab,
                  onChanged: _selectTab,
                  scrollLeftTooltip: l10n.scrollTabsLeft,
                  scrollRightTooltip: l10n.scrollTabsRight,
                ),
                const SizedBox(height: AppConstants.spacingMedium),

                // Smoothly transitioning tab body (keeps Tags Form mounted so
                // rapid switches never duplicate GlobalKeys and validation always runs)
                Expanded(
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _tabAnimation,
                      builder: (context, _) {
                        final t = _tabAnimation.value;
                        const offset = AppConstants.pageTransitionSlideOffset;
                        return Stack(
                          fit: StackFit.expand,
                          alignment: Alignment.topCenter,
                          children: [
                            _buildTabPane(
                              tab: _MetadataDialogTab.tags,
                              visibility: 1.0 - t,
                              slideX: -t * offset,
                              child: tagsTab,
                            ),
                            _buildTabPane(
                              tab: _MetadataDialogTab.cover,
                              visibility: t,
                              slideX: (1.0 - t) * offset,
                              child: coverTab,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AppConstants.spacingMedium),

                // Footer Action Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isBusy
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    OutlinedButton(
                      onPressed: (_isBusy || !_hasUnsavedChanges)
                          ? null
                          : () => _applyChanges(close: false),
                      child: Text(l10n.apply),
                    ),
                    const SizedBox(width: AppConstants.spacingSmall),
                    FilledButton(
                      onPressed: _isBusy
                          ? null
                          : () => _applyChanges(close: true),
                      child: Text(l10n.confirm),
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
