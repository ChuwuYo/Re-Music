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
/// and single-track cover management (replace, compress, export, remove).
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

  CoverImageData? _originalCover;
  CoverImageData? _draftCover;
  bool _coverDirty = false;
  CoverDraftState _coverDraftState = CoverDraftState.original;
  CoverCompressionResult? _lastCompressionResult;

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

  bool get _isBusy => _isSubmitting || _isCoverBusy;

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

    _loadInitialCover();
  }

  Future<void> _loadInitialCover() async {
    try {
      final loaded = await context.read<AudioProvider>().loadEmbeddedCover(
        widget.file,
      );
      if (!mounted) return;
      setState(() {
        _originalCover = loaded;
        if (!_coverDirty) {
          _draftCover = loaded;
        }
        _isCoverLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCoverLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabAnimationController.dispose();
    _titleController.dispose();
    _trackArtistController.dispose();
    _albumArtistController.dispose();
    _albumController.dispose();
    _trackNumberController.dispose();
    _trackTotalController.dispose();
    _yearController.dispose();
    _genreController.dispose();
    _commentController.dispose();
    _discNumberController.dispose();
    _discTotalController.dispose();
    _bpmController.dispose();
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
          _draftCover = picked;
          _coverDirty = true;
          _coverDraftState = CoverDraftState.replaced;
          _lastCompressionResult = null;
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
    final current = _draftCover;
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
        _draftCover = result.cover;
        _coverDirty = true;
        _coverDraftState = CoverDraftState.compressed;
        _lastCompressionResult = result;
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
    final current = _draftCover;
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
    if (_isBusy || _isCoverLoading || _draftCover == null) return;
    setState(() {
      _draftCover = null;
      _lastCompressionResult = null;
      if (_originalCover == null) {
        _coverDirty = false;
        _coverDraftState = CoverDraftState.original;
      } else {
        _coverDirty = true;
        _coverDraftState = CoverDraftState.pendingRemoval;
      }
    });
  }

  void _handleRestoreCover() {
    if (_isBusy) return;
    setState(() {
      _draftCover = _originalCover;
      _coverDirty = false;
      _coverDraftState = CoverDraftState.original;
      _lastCompressionResult = null;
    });
  }

  Future<void> _applyChanges({required bool close}) async {
    if (_isBusy) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      if (_selectedTab != _MetadataDialogTab.tags) {
        _selectTab(_MetadataDialogTab.tags);
      }
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final hostContext = navigator.context;

    try {
      await context.read<AudioProvider>().updateMetadata(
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
        updateCover: _coverDirty,
        cover: _draftCover,
      );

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
          _originalCover = _draftCover;
          _coverDirty = false;
          _coverDraftState = CoverDraftState.original;
          _lastCompressionResult = null;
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
      BragiMintSnackBar.showFloating(
        context,
        message: ErrorMessageMapper.format(e, l10n),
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
    return SingleChildScrollView(
      key: const ValueKey(_MetadataDialogTab.cover),
      child: MetadataCoverSection(
        cover: _draftCover,
        isLoading: _isCoverLoading,
        isBusy: _isBusy,
        isCompressing: _isCompressing,
        hasPendingChanges: _coverDirty,
        draftState: _coverDraftState,
        lastCompressionResult: _lastCompressionResult,
        compressionQuality: _compressionQuality,
        compressionMaxDimension: _compressionMaxDimension,
        onQualityChanged: (value) {
          setState(() => _compressionQuality = value);
        },
        onMaxDimensionChanged: (value) {
          setState(() => _compressionMaxDimension = value);
        },
        onReplace: _handleReplaceCover,
        onExport: _handleExportCover,
        onCompress: _handleCompressCover,
        onRemove: _handleRemoveCover,
        onRestore: _handleRestoreCover,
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
                              child: _buildTagsTab(l10n),
                            ),
                            _buildTabPane(
                              tab: _MetadataDialogTab.cover,
                              visibility: t,
                              slideX: (1.0 - t) * offset,
                              child: _buildCoverTab(),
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
                      onPressed: _isBusy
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
