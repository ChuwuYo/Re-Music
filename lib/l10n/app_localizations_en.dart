// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'BragiMint';

  @override
  String get clearList => 'Clear list';

  @override
  String get language => 'Language';

  @override
  String get followSystem => 'Auto';

  @override
  String get chinese => '简体中文';

  @override
  String get english => 'English';

  @override
  String get switchToDark => 'Dark mode';

  @override
  String get switchToLight => 'Light mode';

  @override
  String get themeColor => 'Theme color';

  @override
  String get themeHueLabel => 'Hue';

  @override
  String get addFiles => 'Add files';

  @override
  String get scanDirectory => 'Scan folder';

  @override
  String get namingMode => 'Naming pattern';

  @override
  String namingModeHint(Object artist, Object title) {
    return 'Choose or enter a custom pattern (e.g. $artist - $title)';
  }

  @override
  String get patternArtistTitle => 'Artist - Title';

  @override
  String get patternTitleArtist => 'Title - Artist';

  @override
  String get patternTrackTitle => 'Track - Title';

  @override
  String get patternAlbumArtistTrackTitle => 'Album Artist - Track - Title';

  @override
  String get patternArtistAlbumTitle => 'Artist - Album - Title';

  @override
  String get customPattern => 'Custom pattern';

  @override
  String get filter => 'Filter';

  @override
  String get showAll => 'Show all';

  @override
  String get showNoRenameNeeded => 'Only show no-rename-needed';

  @override
  String get showNeedRename => 'Only show needs rename';

  @override
  String get sort => 'Sort';

  @override
  String get sortByName => 'By file name';

  @override
  String get sortByArtist => 'By artist';

  @override
  String get sortByTitle => 'By title';

  @override
  String get sortBySize => 'By size';

  @override
  String get sortByModifiedTime => 'By modified time';

  @override
  String get emptyTitle => 'Add audio files to get started';

  @override
  String get emptySubtitle => 'Supports MP3, FLAC, M4A and more';

  @override
  String get noMatchTitle => 'No files match the current filter';

  @override
  String get noMatchSubtitle => 'Adjust the filter to see your files';

  @override
  String processingProgress(int percent) {
    return 'Processing... $percent%';
  }

  @override
  String totalFiles(int count) {
    return 'Total $count files';
  }

  @override
  String get startRename => 'Start';

  @override
  String renameCompleted(int count) {
    return 'Done! Renamed $count files';
  }

  @override
  String renamePartial(int renamed, int failed) {
    return 'Renamed $renamed files, $failed failed';
  }

  @override
  String get readingMetadata => 'Reading metadata...';

  @override
  String get readFailed => 'Read failed';

  @override
  String get nameMatches => 'Name matches';

  @override
  String get renameToPrefix => 'Rename to: ';

  @override
  String get unknownArtist => 'Unknown artist';

  @override
  String get unknownTitle => 'Unknown title';

  @override
  String get unknownAlbum => 'Unknown album';

  @override
  String get untitledTrack => 'Untitled track';

  @override
  String get metadataReadFailed => 'Failed to read metadata';

  @override
  String get renameFailed => 'Failed to rename file';

  @override
  String get unknownError => 'Unknown error';

  @override
  String get editTags => 'Edit tags';

  @override
  String get metadataEditorTitle => 'Edit metadata';

  @override
  String get metadataTitle => 'Title';

  @override
  String get metadataTrackArtist => 'Track artist';

  @override
  String get metadataAlbumArtist => 'Album artist';

  @override
  String get metadataAlbum => 'Album';

  @override
  String get metadataTrackNumber => 'Track No.';

  @override
  String get metadataTrackTotal => 'Total tracks';

  @override
  String get metadataYear => 'Year';

  @override
  String get metadataGenre => 'Genre';

  @override
  String get metadataComment => 'Comment';

  @override
  String get metadataPrimaryTitle => 'Primary Info';

  @override
  String get metadataPrimarySubtitle => 'Core track and album information';

  @override
  String get metadataExtendedTitle => 'Other Fields';

  @override
  String get metadataExtendedSubtitle => 'Disc numbers and BPM';

  @override
  String get metadataDiscNumber => 'Disc No.';

  @override
  String get metadataDiscTotal => 'Total discs';

  @override
  String get metadataBpm => 'BPM';

  @override
  String get expandEditor => 'Expand Editor';

  @override
  String get apply => 'Apply';

  @override
  String get confirm => 'Confirm';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get invalidNumber => 'Please enter a valid number';

  @override
  String invalidHueRange(int min, int max) {
    return 'Enter a hue between $min and $max';
  }

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String get sidebarExpand => 'Expand sidebar';

  @override
  String get sidebarCollapse => 'Collapse sidebar';

  @override
  String get sidebarTooNarrow => 'Window too narrow — resize to expand';

  @override
  String get navHome => 'Home';

  @override
  String get navSettings => 'Settings';

  @override
  String get appearance => 'Appearance';

  @override
  String get themeMode => 'Theme mode';

  @override
  String get interfaceFont => 'Interface font';

  @override
  String get defaultFont => 'Default (built-in)';

  @override
  String get chooseFont => 'Choose font';

  @override
  String get searchFonts => 'Search installed fonts';

  @override
  String get noFontsFound => 'No fonts found';

  @override
  String get restoreDefaultFont => 'Restore default';

  @override
  String get fontPreviewSample =>
      'The quick brown fox jumps over the lazy dog · 0123456789';

  @override
  String get renameSettings => 'Tags & rename';

  @override
  String get singleFileAddMode => 'When adding single file';

  @override
  String get directoryAddMode => 'When scanning folder';

  @override
  String get addModeAppend => 'Append to list';

  @override
  String get addModeReplace => 'Replace existing list';

  @override
  String get artistSeparator => 'Artist separator';

  @override
  String get artistSeparatorSubtitle =>
      'Tap an unselected symbol to add it as the active generator; tap another selected symbol to promote it to active; tap the active symbol again to deselect it (at least one stays selected). Other selected symbols keep matching existing filenames unchanged.';

  @override
  String get artistSplitDelimiters => 'Artist recognition delimiters';

  @override
  String get artistSplitDelimitersSubtitle =>
      'Splits multiple artists in audio tags by these symbols; leave empty to split native multi-value tags only.';

  @override
  String get artistSplitDelimiterHint =>
      'Enter custom delimiter (e.g. , or feat.)';

  @override
  String get artistSplitDelimiterAdd => 'Add';

  @override
  String get artistSplitDelimiterReset => 'Reset defaults';

  @override
  String get artistSplitDelimiterEmpty =>
      'No custom delimiters — splitting native multi-value tags only';

  @override
  String get artistSplitDelimiterInvalid =>
      'Enter a non-blank symbol without line breaks';

  @override
  String get artistSplitDelimiterDuplicate => 'This delimiter already exists';

  @override
  String get maxArtistsInFileName => 'Max artists in filename';

  @override
  String get maxArtistsInFileNameSubtitle =>
      'Caps how many artists appear in generated filenames.';

  @override
  String get maxArtistsUnlimited => 'Unlimited';

  @override
  String get artistOverflowSuffix => 'Overflow suffix';

  @override
  String get artistOverflowSuffixNone => 'Truncate only';

  @override
  String maxArtistsPreview(String preview) {
    return 'Preview: $preview';
  }

  @override
  String get scrollTabsLeft => 'Scroll tabs left';

  @override
  String get scrollTabsRight => 'Scroll tabs right';

  @override
  String artistSeparatorActive(String separator) {
    return 'Used in filenames: $separator';
  }

  @override
  String get artistSeparatorKeepOne =>
      'At least one separator must stay selected';

  @override
  String get navTranscode => 'Transcode';

  @override
  String get transcodeStart => 'Start transcode';

  @override
  String transcodeCompleted(int count) {
    return 'Done! Processed $count files';
  }

  @override
  String transcodeProgress(int percent) {
    return 'Processing... $percent%';
  }

  @override
  String transcodeTotalFiles(int count) {
    return 'Total $count tasks';
  }

  @override
  String get transcodeEmptyTitle => 'Add audio files to start transcoding';

  @override
  String get transcodeEmptySubtitle =>
      'Probe results, skip reasons, and output paths will appear here';

  @override
  String get transcodeOutputFormat => 'Output format';

  @override
  String get transcodePreset => 'Lossless preset';

  @override
  String get transcodeMp3Bitrate => 'MP3 bitrate';

  @override
  String get transcodeAllowFormatOnly =>
      'Convert files that only need a format change';

  @override
  String get transcodeAllowFormatOnlySubtitle =>
      'Remuxes/converts tracks when spec matches but container format differs.';

  @override
  String get transcodeEnableDither => 'Enable triangular dither';

  @override
  String get transcodeEnableDitherSubtitle =>
      'Adds TPDF dither when lowering bit depth to reduce quantization noise.';

  @override
  String get transcodeConcurrency => 'Concurrency';

  @override
  String get transcodeInvalidNumber => 'Enter a valid value';

  @override
  String transcodeConcurrencyLabel(Object from, Object to) {
    return 'Concurrency ($from-$to)';
  }

  @override
  String get transcodeKeepOriginal => 'Keep original';

  @override
  String get transcodeReplaceOriginal => 'Replace original';

  @override
  String get transcodeOutputDirectory => 'Output folder';

  @override
  String get transcodeChooseOutputDirectory => 'Choose output folder';

  @override
  String get transcodeOutputDirectoryRequired =>
      'Choose an output folder first';

  @override
  String get transcodeFormatFlac => 'FLAC';

  @override
  String get transcodeFormatWav => 'WAV';

  @override
  String get transcodeFormatAlac => 'ALAC (.m4a)';

  @override
  String get transcodeFormatMp3 => 'MP3';

  @override
  String get transcodePresetStudio24 => '48kHz / 24bit';

  @override
  String get transcodePresetCd24 => '44.1kHz / 24bit';

  @override
  String get transcodePresetCd16 => '44.1kHz / 16bit';

  @override
  String get transcodeTaskTarget => 'Target';

  @override
  String get transcodeTaskOutput => 'Output';

  @override
  String get transcodeTaskUnknownOutput => 'Pending output path';

  @override
  String get transcodeTaskUnknownProbe => 'Probe pending';

  @override
  String get transcodeStatusProbing => 'Probing';

  @override
  String get transcodeStatusReady => 'Ready';

  @override
  String get transcodeStatusSkipped => 'Skipped';

  @override
  String get transcodeStatusQueued => 'Queued';

  @override
  String get transcodeStatusRunning => 'Running';

  @override
  String get transcodeStatusSuccess => 'Success';

  @override
  String get transcodeStatusError => 'Error';

  @override
  String get transcodeSkipLossyToLossless =>
      'Lossy input cannot be converted to a lossless target';

  @override
  String get transcodeSkipAlreadyCompliantLossless =>
      'Already within the target lossless spec';

  @override
  String get transcodeSkipAlreadyCompliantMp3 =>
      'Already matches the target MP3 sample rate and bitrate';

  @override
  String get transcodeSkipUnsupportedSourceFormat =>
      'Source format is not supported for transcoding';

  @override
  String get transcodeSkipNoOutputDirectory =>
      'Output folder is required for this output mode';

  @override
  String get transcodeSkipBinaryMissing => 'FFmpeg binaries are missing';

  @override
  String get transcodeCustomFfmpegInvalid =>
      'Custom FFmpeg path is invalid or missing';

  @override
  String get transcodeCustomFfprobeInvalid =>
      'Custom FFprobe path is invalid or missing';

  @override
  String get transcodeConfigureBinaryPath => 'Configure path';

  @override
  String get transcodeBinaryPathsTitle => 'FFmpeg & FFprobe paths';

  @override
  String get transcodeBinaryPathsHelp =>
      'Leave unset to detect automatically from the bundled tools folder or system PATH. Invalid custom paths report an error instead of falling back silently.';

  @override
  String get transcodeBinarySourceCustom => 'Custom';

  @override
  String get transcodeBinarySourceBundled => 'Bundled';

  @override
  String get transcodeBinarySourceSystemPath => 'System PATH';

  @override
  String get transcodeBinarySourceMissing => 'Not found';

  @override
  String get transcodeBinarySourceInvalid => 'Invalid path';

  @override
  String get transcodePickBinaryFolder => 'Choose folder';

  @override
  String get transcodePickFfmpeg => 'Choose ffmpeg';

  @override
  String get transcodePickFfprobe => 'Choose ffprobe';

  @override
  String get transcodeResetBinaryPaths => 'Reset to auto-detect';

  @override
  String get transcodeCustomBinaryApplied => 'Custom binary path updated';

  @override
  String get transcodeCustomBinaryInvalid =>
      'Selected file is not a valid FFmpeg/FFprobe executable';

  @override
  String get transcodeCustomBinaryNotFoundInFolder =>
      'No ffmpeg or ffprobe executable found in this folder';

  @override
  String get transcodeCustomBinaryIncompleteFolder =>
      'This folder must contain both ffmpeg and ffprobe executables';

  @override
  String get transcodeOpenDownloadPage => 'Open FFmpeg download page';

  @override
  String get transcodeOpenDownloadPageSuccess => 'FFmpeg download page opened';

  @override
  String get transcodeOpenDownloadPageFailed =>
      'Failed to open FFmpeg download page';

  @override
  String get transcodeOpenBinaryFolder => 'Open FFmpeg folder';

  @override
  String get transcodeOpenBinaryFolderSuccess => 'FFmpeg folder opened';

  @override
  String get transcodeOpenBinaryFolderFailed => 'Failed to open FFmpeg folder';

  @override
  String get transcodeRefreshBinary => 'Refresh check';

  @override
  String get transcodeRefreshBinarySuccess => 'FFmpeg binaries detected';

  @override
  String get transcodeRefreshBinaryStillMissing =>
      'FFmpeg binaries are still missing';

  @override
  String get transcodeShowAll => 'Show all';

  @override
  String get transcodeShowReady => 'Only show ready';

  @override
  String get transcodeShowSkipped => 'Only show skipped';

  @override
  String get transcodeShowSuccess => 'Only show success';

  @override
  String get transcodeShowError => 'Only show errors';

  @override
  String get transcodeSortByName => 'By file name';

  @override
  String get transcodeSortByFormat => 'By format';

  @override
  String get transcodeSortBySampleRate => 'By sample rate';

  @override
  String get transcodeSortByStatus => 'By status';

  @override
  String get transcodeNoMatchTitle => 'No tasks match the current filter';

  @override
  String get transcodeNoMatchSubtitle => 'Adjust the filter to see your tasks';

  @override
  String get transcodeSettings => 'Transcode settings';

  @override
  String get navLyrics => 'Lyrics';

  @override
  String get lyricsSettings => 'Lyrics settings';

  @override
  String get lyricsStartMatch => 'Fetch lyrics';

  @override
  String get lyricsEmptyTitle => 'Add audio files to inspect or fetch lyrics';

  @override
  String get lyricsEmptySubtitle =>
      'Detects embedded and sidecar lyrics, with batch matching and manual lookup';

  @override
  String get lyricsNoMatchTitle => 'No tracks match the current filter';

  @override
  String get lyricsNoMatchSubtitle => 'Adjust the filter to see other tracks';

  @override
  String lyricsProgress(int percent) {
    return 'Processing... $percent%';
  }

  @override
  String lyricsTotalFiles(int count) {
    return '$count tracks';
  }

  @override
  String lyricsBatchCompleted(
    int saved,
    int skipped,
    int notFound,
    int failed,
  ) {
    return 'Done: $saved saved, $skipped skipped, $notFound not found, $failed failed';
  }

  @override
  String get lyricsFilterAll => 'All';

  @override
  String get lyricsFilterMissing => 'No lyrics';

  @override
  String get lyricsFilterLineOnly => 'Line-synced only';

  @override
  String get lyricsFilterVerbatim => 'Verbatim';

  @override
  String get lyricsFilterSaved => 'Saved';

  @override
  String get lyricsFilterError => 'Not found / Error';

  @override
  String get lyricsSortByName => 'By file name';

  @override
  String get lyricsSortByTitle => 'By title';

  @override
  String get lyricsSortByArtist => 'By artist';

  @override
  String get lyricsSortByStatus => 'By lyric status';

  @override
  String get lyricsSyncNone => 'None';

  @override
  String get lyricsSyncPlain => 'Plain';

  @override
  String get lyricsSyncLine => 'Line';

  @override
  String get lyricsSyncVerbatim => 'Verbatim';

  @override
  String get lyricsTagEmbedded => 'Embedded';

  @override
  String get lyricsTagSidecar => 'Sidecar';

  @override
  String get lyricsStatusScanning => 'Scanning';

  @override
  String get lyricsStatusSearching => 'Searching';

  @override
  String get lyricsStatusSaved => 'Saved';

  @override
  String get lyricsStatusSkipped => 'Skipped';

  @override
  String get lyricsStatusNotFound => 'Not found';

  @override
  String get lyricsStatusError => 'Error';

  @override
  String get lyricsManualSearch => 'Manual search';

  @override
  String get lyricsRemoveItem => 'Remove';

  @override
  String get lyricsSearchDialogTitle => 'Search lyrics';

  @override
  String get lyricsSearchKeywordHint => 'Enter track title or artist';

  @override
  String get lyricsSearchAction => 'Search';

  @override
  String get lyricsSearchEmpty => 'No matching lyric candidates found';

  @override
  String get lyricsPreviewPlaceholder =>
      'Select a candidate on the left to preview formatted lyrics';

  @override
  String get lyricsPreviewLoading => 'Loading lyrics...';

  @override
  String get lyricsPreviewUnavailable => 'No usable lyrics for this candidate';

  @override
  String get lyricsApplyAndSave => 'Apply & Save';

  @override
  String lyricsAppliedSuccess(String title) {
    return 'Saved lyrics: $title';
  }

  @override
  String get lyricsSaveTarget => 'Save target';

  @override
  String get lyricsSaveTargetHelp =>
      'Embedded writes directly to audio tags (FLAC/MP3/M4A, etc.); sidecar saves a matching .lrc or .ttml file in the audio folder or a custom folder.';

  @override
  String get lyricsSaveTargetEmbedded => 'Embedded tag';

  @override
  String get lyricsSaveTargetSidecar => 'Sidecar file';

  @override
  String get lyricsSaveTargetBoth => 'Embedded + Sidecar';

  @override
  String get lyricsOutputFormat => 'Output format';

  @override
  String get lyricsOutputFormatHelp =>
      'Verbatim formats automatically fall back to standard line-synced LRC when word timing is unavailable.';

  @override
  String get lyricsFormatVerbatimLrc => 'Bracket verbatim LRC';

  @override
  String get lyricsFormatEnhancedLrc => 'Enhanced LRC (<>)';

  @override
  String get lyricsFormatLineLrc => 'Line-synced LRC';

  @override
  String get lyricsFormatTtml => 'TTML';

  @override
  String get lyricsTranslationLayout => 'Translation layout';

  @override
  String get lyricsTranslationLayoutHelp =>
      'Same-timestamp lines work across modern players; inline slash matches MusicPlayer2. Translation and romanization never carry word timestamps.';

  @override
  String get lyricsTranslationSameTimestamp => 'Same-timestamp lines';

  @override
  String get lyricsTranslationSlashInline => 'Inline / separator';

  @override
  String get lyricsTranslationNone => 'Original only';

  @override
  String get lyricsTracks => 'Lyric tracks';

  @override
  String get lyricsTracksHelp =>
      'Original is always included; enable translation or romanization to merge when available.';

  @override
  String get lyricsTrackOriginal => 'Original';

  @override
  String get lyricsTrackTranslation => 'Translation';

  @override
  String get lyricsTrackRomanization => 'Romanization';

  @override
  String get lyricsConflictPolicy => 'Existing lyrics';

  @override
  String get lyricsConflictPolicyHelp =>
      'Skips tracks that already have verbatim lyrics by default, while upgrading missing or line-only tracks.';

  @override
  String get lyricsConflictSkipVerbatim => 'Skip verbatim';

  @override
  String get lyricsConflictSkipExisting => 'Skip all existing';

  @override
  String get lyricsConflictOverwrite => 'Overwrite all';

  @override
  String get lyricsIncludeMetadataHeaders => 'Include lyric metadata headers';

  @override
  String get lyricsIncludeMetadataHeadersHelp =>
      'Writes standard header tags (title, artist, album, source, and BragiMint version) at the top of saved lyrics.';

  @override
  String get lyricsSources => 'Online sources';

  @override
  String get lyricsSourcesHelp =>
      'Searches enabled sources in parallel; among high-confidence matches, prefers verbatim lyrics first, then this source order.';

  @override
  String get lyricsSourceNetease => 'NetEase Cloud Music';

  @override
  String get lyricsSourceQq => 'QQ Music';

  @override
  String get lyricsSourceLrclib => 'LRCLIB';

  @override
  String get lyricsSourceKugou => 'Kugou Music';

  @override
  String get lyricsSourceAmll => 'AMLL-TTML-DB';

  @override
  String get lyricsSourceKuwo => 'Kuwo Music';

  @override
  String get lyricsSourceMigu => 'Migu Music';

  @override
  String get lyricsSourceQianqian => 'Qianqian Music';

  @override
  String get lyricsSourceJoox => 'JOOX';

  @override
  String get lyricsSourceLrcapi => 'LrcApi';

  @override
  String get lyricsCheckSources => 'Check availability';

  @override
  String get lyricsCheckingSources => 'Checking...';

  @override
  String lyricsSourceHealthOk(int ms) {
    return 'OK · $ms ms';
  }

  @override
  String lyricsSourceHealthEmpty(int ms) {
    return 'No results · $ms ms';
  }

  @override
  String lyricsSourceHealthHttpError(int statusCode) {
    return 'HTTP $statusCode';
  }

  @override
  String get lyricsSourceHealthTimeout => 'Timeout';

  @override
  String get lyricsSourceHealthNetworkError => 'Network error';

  @override
  String get lyricsSourceHealthParseError => 'Parse error';

  @override
  String get lyricsSourceMoveUp => 'Move up';

  @override
  String get lyricsSourceMoveDown => 'Move down';

  @override
  String get lyricsSourceKeepOne => 'Keep at least one online source';

  @override
  String get lyricsSkipInstrumental => 'Skip instrumental tracks';

  @override
  String get lyricsSkipInstrumentalHelp =>
      'Skips tracks marked as instrumental/off-vocal and ignores platform placeholder instrumental lyrics during batch matching.';

  @override
  String get lyricsEditLocal => 'View / edit local lyrics';

  @override
  String get lyricsEditorTitle => 'Local lyrics';

  @override
  String get lyricsEditorSourceEmbedded => 'Embedded';

  @override
  String get lyricsEditorSourceSidecar => 'Sidecar';

  @override
  String get lyricsEditorImportFile => 'Import file';

  @override
  String get lyricsEditorEmptyHint =>
      'No local lyrics yet. Type or paste lyrics here, or click \"Import file\" to load an .lrc or .ttml file.';

  @override
  String get lyricsEditorDecodingWarning =>
      'Possible non-UTF-8 garbled characters detected. Review the text before saving.';

  @override
  String get lyricsEditorOffsetLabel => 'Offset';

  @override
  String get lyricsEditorApplyOffset => 'Apply offset';

  @override
  String lyricsEditorOffsetApplied(int deltaMs) {
    return 'Applied offset: $deltaMs ms';
  }

  @override
  String lyricsEditorOffsetInvalid(int maxMs) {
    return 'Enter an integer offset within ±$maxMs ms';
  }

  @override
  String get lyricsEditorOffsetNoSynced =>
      'No synced timestamps found to shift';

  @override
  String get lyricsEditorFormatAction => 'Format / Convert';

  @override
  String lyricsBatchCancelled(
    int saved,
    int skipped,
    int notFound,
    int failed,
  ) {
    return 'Cancelled: $saved saved, $skipped skipped, $notFound not found, $failed failed';
  }

  @override
  String get lyricsCancelling => 'Cancelling...';

  @override
  String get lyricsToolsTooltip => 'Embedded / sidecar transfer';

  @override
  String get lyricsExtractEmbeddedToSidecar =>
      'Extract embedded lyrics to sidecar';

  @override
  String get lyricsImportSidecarToEmbedded =>
      'Embed sidecar lyrics into audio tags';

  @override
  String lyricsTransferCompleted(int transferred, int skipped, int failed) {
    return 'Transfer done: $transferred converted, $skipped skipped, $failed failed';
  }

  @override
  String lyricsTransferCancelled(int transferred, int skipped, int failed) {
    return 'Transfer cancelled: $transferred converted, $skipped skipped, $failed failed';
  }

  @override
  String get lyricsSidecarDecodingError =>
      'Sidecar file contains non-UTF-8 replacement characters; skipped embedding';

  @override
  String get lyricsDownloadFile => 'Download file';

  @override
  String get lyricsDownloadDialogTitle => 'Save lyrics file';

  @override
  String lyricsDownloadSuccess(String fileName) {
    return 'Saved lyrics file: $fileName';
  }

  @override
  String get lyricsSidecarDirectory => 'Sidecar save location';

  @override
  String get lyricsSidecarDirectoryHelp =>
      'Choose where external .lrc / .ttml files are saved and discovered. Defaults to the audio file\'s folder.';

  @override
  String get lyricsSidecarSameFolder => 'Same folder as audio';

  @override
  String get lyricsSidecarCustomFolder => 'Custom folder';

  @override
  String get lyricsSidecarChangeFolder => 'Change';

  @override
  String get lyricsSidecarResetFolder => 'Use audio folder';

  @override
  String get lyricsSourceDisclaimerTitle => 'Disclaimer & Acknowledgements';

  @override
  String get lyricsSourceDisclaimerBody =>
      'Selected decryption and translation layout conventions reference open-source projects including LDDC, WXRIW/QQMusicDecoder, 163MusicLyrics, and MusicPlayer2; community lyrics come from AMLL-TTML-DB (amll-dev/amll-ttml-db), LRCLIB (lrclib.net), and LrcApi (HisAtri/LrcApi).\n\nThird-party platform APIs (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX) and all lyric copyrights belong to their respective owners and platforms. BragiMint has no official affiliation with them, hosts or stores no lyrics, and is strictly for personal study and managing local audio you own.';

  @override
  String get metadataSavedSuccess => 'Metadata saved';

  @override
  String get metadataCommentSessionOnlyHint =>
      'Kept in memory for this session only (not yet written to file tags)';

  @override
  String get lyricsDiscardChangesTitle => 'Discard unsaved changes?';

  @override
  String get lyricsDiscardChangesMessage =>
      'You have unsaved changes. Closing now will discard them.';

  @override
  String get lyricsKeepEditing => 'Keep editing';

  @override
  String get lyricsDiscardAction => 'Discard';

  @override
  String lyricsEditorSaveToTarget(String target) {
    return 'Save ($target)';
  }

  @override
  String get metadataWriteFailed => 'Failed to write tags';

  @override
  String transcodeCompletedWithFailures(int succeeded, int failed) {
    return 'Completed: $succeeded succeeded, $failed failed';
  }

  @override
  String transcodeCancelled(int succeeded, int failed) {
    return 'Cancelled: $succeeded succeeded, $failed failed';
  }

  @override
  String get transcodeCancelling => 'Cancelling...';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

  @override
  String get removeItem => 'Remove from list';

  @override
  String get scanDirectoryEmpty =>
      'No supported audio files found in the selected folder';

  @override
  String get errorPermissionDenied =>
      'Permission denied. Check file or folder access permissions.';

  @override
  String get errorFileNotFound =>
      'File or folder not found. It may have been moved or deleted.';

  @override
  String get errorNetworkFailed =>
      'Network request failed. Check your connection and try again.';

  @override
  String get errorTimeout => 'Operation timed out. Please try again.';

  @override
  String get errorAudioProcessFailed =>
      'Audio processing failed. Check the file format or logs for details.';

  @override
  String get errorInvalidFormat => 'Unsupported or corrupted file format.';

  @override
  String get errorOperationFailed =>
      'Operation failed. Check logs for details.';

  @override
  String get retry => 'Retry';

  @override
  String get transcodeOutputDirectoryMissing =>
      'Selected output folder no longer exists';

  @override
  String lyricsFilteredFilesSummary(int visible, int total) {
    return 'Showing $visible / $total tracks (matches all)';
  }

  @override
  String get lyricsSearchKeywordRequired => 'Enter a search keyword';

  @override
  String get generalSettings => 'General';

  @override
  String get fileAddModeSection => 'File import behavior';

  @override
  String get fileAddModeScopeHelp =>
      'Applies when adding files or scanning folders across Home, Transcode, and Lyrics pages.';

  @override
  String get lyricsTrackOriginalLocked => 'Original track is always included';

  @override
  String get lyricsSourcesDisabled => 'Disabled sources';

  @override
  String get artistSampleA => 'Artist A';

  @override
  String get artistSampleB => 'Artist B';

  @override
  String get artistSampleC => 'Artist C';

  @override
  String get metadataTabTags => 'Tags';

  @override
  String get metadataTabCover => 'Cover';

  @override
  String get coverEmptyTitle => 'No embedded cover';

  @override
  String get coverEmptySubtitle =>
      'Click Replace to choose a local image as the cover';

  @override
  String get coverLoading => 'Loading cover...';

  @override
  String get coverStatusOriginal => 'Embedded cover';

  @override
  String get coverStatusReplaced => 'Replaced (pending save)';

  @override
  String get coverStatusCompressed => 'Compressed (pending save)';

  @override
  String get coverStatusPendingRemoval => 'Marked for removal (pending save)';

  @override
  String get coverInfoFormat => 'Format';

  @override
  String get coverInfoDimensions => 'Dimensions';

  @override
  String get coverInfoSize => 'Size';

  @override
  String get coverDimensionsUnknown => 'Unknown';

  @override
  String coverCompressedSummary(String before, String after, int percent) {
    return '$before → $after (-$percent%)';
  }

  @override
  String coverCompressedResizedOnly(String dimensions, String after) {
    return 'Resized to $dimensions ($after)';
  }

  @override
  String get coverActionReplace => 'Replace';

  @override
  String get coverActionExport => 'Export';

  @override
  String get coverActionCompress => 'Compress';

  @override
  String get coverActionRemove => 'Remove';

  @override
  String get coverActionRestore => 'Restore original';

  @override
  String get coverPickDialogTitle => 'Choose cover image';

  @override
  String get coverExportDialogTitle => 'Export cover image';

  @override
  String coverExportSuccess(String fileName) {
    return 'Cover exported: $fileName';
  }

  @override
  String get coverAlreadyOptimal =>
      'Cover is already compact; no further reduction needed';

  @override
  String get coverCompressing => 'Compressing...';

  @override
  String get coverCompressionSettingsTitle => 'Cover quick compression';

  @override
  String get coverCompressionSettingsHelp =>
      'Default JPEG re-encoding settings used when quick-compressing covers in the metadata editor. Aspect ratio and audio streams remain untouched.';

  @override
  String get coverCompressionQuality => 'JPEG quality';

  @override
  String get coverCompressionMaxDimension => 'Max dimension';

  @override
  String get coverCompressionUnlimited => 'Original';

  @override
  String get metadataOnlineMatch => 'Online metadata match';

  @override
  String get metadataSearchDialogTitle => 'Online Metadata Match';

  @override
  String get metadataSearchKeywordHint =>
      'Enter title, artist, or album keywords';

  @override
  String get metadataSearchSourcesLabel => 'Sources';

  @override
  String get metadataSearchSourceKeepOne =>
      'Keep at least one metadata source enabled';

  @override
  String get metadataSearchEmpty => 'No matching metadata candidates found';

  @override
  String get metadataSearchAllFailed =>
      'All selected sources failed. Check your network and try again';

  @override
  String metadataSearchPartialFailed(int failed, int total) {
    return 'Some sources failed ($failed/$total)';
  }

  @override
  String get metadataSearchPreviewPlaceholder =>
      'Select a candidate on the left to preview metadata and cover art';

  @override
  String get metadataSearchCoverLoading => 'Loading cover...';

  @override
  String get metadataSearchCoverUnavailable =>
      'No cover available for this candidate';

  @override
  String get metadataSearchCoverLoadFailed => 'Failed to load cover';

  @override
  String get metadataSearchCoverRetry => 'Retry';

  @override
  String get metadataSearchApplyCover => 'Also write cover';

  @override
  String get metadataSearchFieldsTitle => 'Fields to write';

  @override
  String get metadataSearchFieldEmpty => '(Empty)';

  @override
  String get metadataSearchPreservedNote =>
      'All other tags (album artist, track number, year, genre, lyrics, etc.) stay unchanged; existing artwork is preserved if cover is unchecked.';

  @override
  String get metadataSearchApplyAction => 'Apply & Save';

  @override
  String metadataSearchAppliedSuccess(String title) {
    return 'Online metadata saved: $title';
  }

  @override
  String get metadataSourceItunes => 'iTunes';

  @override
  String get metadataSourceDeezer => 'Deezer';

  @override
  String get metadataSourceMusicBrainz => 'MusicBrainz';

  @override
  String get metadataSourceDisclaimerTitle => 'Online Match Notice & Credits';

  @override
  String get metadataSourceDisclaimerBody =>
      'Single-track online metadata and cover matching runs on demand only (never in batch). Results come from public and third-party endpoints: NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX, iTunes Search API, Deezer Public API, MusicBrainz / Cover Art Archive, and LrcApi (HisAtri/LrcApi). All metadata and artwork copyrights belong to their respective owners and platforms; for personal local library use only.';

  @override
  String get coverCarrierEmbedded => 'Embedded Cover';

  @override
  String get coverCarrierSidecar => 'External Cover';

  @override
  String get coverCarrierStatusPresent => 'Embedded';

  @override
  String get coverCarrierStatusMissing => 'None';

  @override
  String coverSidecarCurrentBadge(String fileName) {
    return 'External: $fileName';
  }

  @override
  String get coverSidecarEmptyTitle => 'No external cover found';

  @override
  String coverSidecarEmptySubtitle(String fileName) {
    return 'Will save as $fileName in this folder';
  }

  @override
  String coverSidecarSharedWarning(String fileName) {
    return 'Folder-shared cover ($fileName): modifying or removing it also affects other tracks in this folder.';
  }

  @override
  String get coverSidecarSharedConfirmTitle => 'Modify folder-shared cover?';

  @override
  String coverSidecarSharedConfirmBody(String fileName) {
    return '$fileName is shared by all tracks in this folder. Continue saving this change?';
  }

  @override
  String get coverActionRunCompress => 'Run compression';

  @override
  String get coverActionCollapse => 'Hide';

  @override
  String get coverActionEmbedFromSidecar => 'Embed from external';

  @override
  String get coverActionSyncToSidecar => 'Save as external';

  @override
  String get coverSidecarNamingTitle => 'Default external cover name';

  @override
  String get coverSidecarNamingHelp =>
      'Filename used when creating a new external cover image in the track folder (compatible with Coriander Player, MusicPlayer2, PotPlayer, and VLC).';

  @override
  String get coverSidecarNamingCover => 'cover.jpg (Universal)';

  @override
  String get coverSidecarNamingFolder => 'folder.jpg (Explorer / VLC)';

  @override
  String get coverSidecarNamingTrackName => 'Same as audio file';

  @override
  String get coverSaveTargetTitle => 'Online match cover destination';

  @override
  String get coverSaveTargetHelp =>
      'Default destination when saving cover artwork from single-track online metadata matching.';

  @override
  String get coverSaveTargetEmbedded => 'Embedded only';

  @override
  String get coverSaveTargetSidecar => 'External only';

  @override
  String get coverSaveTargetBoth => 'Embedded + External';

  @override
  String coverPartialSaveWarning(String error) {
    return 'Audio tags saved, but external cover update failed: $error';
  }
}
