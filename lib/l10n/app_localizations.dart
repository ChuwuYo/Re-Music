import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'BragiMint'**
  String get appTitle;

  /// No description provided for @clearList.
  ///
  /// In en, this message translates to:
  /// **'Clear list'**
  String get clearList;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @followSystem.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get followSystem;

  /// No description provided for @chinese.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get chinese;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @switchToDark.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get switchToDark;

  /// No description provided for @switchToLight.
  ///
  /// In en, this message translates to:
  /// **'Light mode'**
  String get switchToLight;

  /// No description provided for @themeColor.
  ///
  /// In en, this message translates to:
  /// **'Theme color'**
  String get themeColor;

  /// No description provided for @themeHueLabel.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get themeHueLabel;

  /// No description provided for @addFiles.
  ///
  /// In en, this message translates to:
  /// **'Add files'**
  String get addFiles;

  /// No description provided for @scanDirectory.
  ///
  /// In en, this message translates to:
  /// **'Scan folder'**
  String get scanDirectory;

  /// No description provided for @namingMode.
  ///
  /// In en, this message translates to:
  /// **'Naming pattern'**
  String get namingMode;

  /// No description provided for @namingModeHint.
  ///
  /// In en, this message translates to:
  /// **'Choose or enter a custom pattern (e.g. {artist} - {title})'**
  String namingModeHint(Object artist, Object title);

  /// No description provided for @patternArtistTitle.
  ///
  /// In en, this message translates to:
  /// **'Artist - Title'**
  String get patternArtistTitle;

  /// No description provided for @patternTitleArtist.
  ///
  /// In en, this message translates to:
  /// **'Title - Artist'**
  String get patternTitleArtist;

  /// No description provided for @patternTrackTitle.
  ///
  /// In en, this message translates to:
  /// **'Track - Title'**
  String get patternTrackTitle;

  /// No description provided for @patternAlbumArtistTrackTitle.
  ///
  /// In en, this message translates to:
  /// **'Album Artist - Track - Title'**
  String get patternAlbumArtistTrackTitle;

  /// No description provided for @patternArtistAlbumTitle.
  ///
  /// In en, this message translates to:
  /// **'Artist - Album - Title'**
  String get patternArtistAlbumTitle;

  /// No description provided for @customPattern.
  ///
  /// In en, this message translates to:
  /// **'Custom pattern'**
  String get customPattern;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @showNoRenameNeeded.
  ///
  /// In en, this message translates to:
  /// **'Only show no-rename-needed'**
  String get showNoRenameNeeded;

  /// No description provided for @showNeedRename.
  ///
  /// In en, this message translates to:
  /// **'Only show needs rename'**
  String get showNeedRename;

  /// No description provided for @sort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sort;

  /// No description provided for @sortByName.
  ///
  /// In en, this message translates to:
  /// **'By file name'**
  String get sortByName;

  /// No description provided for @sortByArtist.
  ///
  /// In en, this message translates to:
  /// **'By artist'**
  String get sortByArtist;

  /// No description provided for @sortByTitle.
  ///
  /// In en, this message translates to:
  /// **'By title'**
  String get sortByTitle;

  /// No description provided for @sortBySize.
  ///
  /// In en, this message translates to:
  /// **'By size'**
  String get sortBySize;

  /// No description provided for @sortByModifiedTime.
  ///
  /// In en, this message translates to:
  /// **'By modified time'**
  String get sortByModifiedTime;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add audio files to get started'**
  String get emptyTitle;

  /// No description provided for @emptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Supports MP3, FLAC, M4A and more'**
  String get emptySubtitle;

  /// No description provided for @noMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No files match the current filter'**
  String get noMatchTitle;

  /// No description provided for @noMatchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust the filter to see your files'**
  String get noMatchSubtitle;

  /// No description provided for @processingProgress.
  ///
  /// In en, this message translates to:
  /// **'Processing... {percent}%'**
  String processingProgress(int percent);

  /// No description provided for @totalFiles.
  ///
  /// In en, this message translates to:
  /// **'Total {count} files'**
  String totalFiles(int count);

  /// No description provided for @startRename.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startRename;

  /// No description provided for @renameCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done! Renamed {count} files'**
  String renameCompleted(int count);

  /// No description provided for @renamePartial.
  ///
  /// In en, this message translates to:
  /// **'Renamed {renamed} files, {failed} failed'**
  String renamePartial(int renamed, int failed);

  /// No description provided for @readingMetadata.
  ///
  /// In en, this message translates to:
  /// **'Reading metadata...'**
  String get readingMetadata;

  /// No description provided for @readFailed.
  ///
  /// In en, this message translates to:
  /// **'Read failed'**
  String get readFailed;

  /// No description provided for @nameMatches.
  ///
  /// In en, this message translates to:
  /// **'Name matches'**
  String get nameMatches;

  /// No description provided for @renameToPrefix.
  ///
  /// In en, this message translates to:
  /// **'Rename to: '**
  String get renameToPrefix;

  /// No description provided for @unknownArtist.
  ///
  /// In en, this message translates to:
  /// **'Unknown artist'**
  String get unknownArtist;

  /// No description provided for @unknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Unknown title'**
  String get unknownTitle;

  /// No description provided for @unknownAlbum.
  ///
  /// In en, this message translates to:
  /// **'Unknown album'**
  String get unknownAlbum;

  /// No description provided for @untitledTrack.
  ///
  /// In en, this message translates to:
  /// **'Untitled track'**
  String get untitledTrack;

  /// No description provided for @metadataReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to read metadata'**
  String get metadataReadFailed;

  /// No description provided for @renameFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to rename file'**
  String get renameFailed;

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get unknownError;

  /// No description provided for @editTags.
  ///
  /// In en, this message translates to:
  /// **'Edit tags'**
  String get editTags;

  /// No description provided for @metadataEditorTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit metadata'**
  String get metadataEditorTitle;

  /// No description provided for @metadataTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get metadataTitle;

  /// No description provided for @metadataTrackArtist.
  ///
  /// In en, this message translates to:
  /// **'Track artist'**
  String get metadataTrackArtist;

  /// No description provided for @metadataAlbumArtist.
  ///
  /// In en, this message translates to:
  /// **'Album artist'**
  String get metadataAlbumArtist;

  /// No description provided for @metadataAlbum.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get metadataAlbum;

  /// No description provided for @metadataTrackNumber.
  ///
  /// In en, this message translates to:
  /// **'Track No.'**
  String get metadataTrackNumber;

  /// No description provided for @metadataTrackTotal.
  ///
  /// In en, this message translates to:
  /// **'Total tracks'**
  String get metadataTrackTotal;

  /// No description provided for @metadataYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get metadataYear;

  /// No description provided for @metadataGenre.
  ///
  /// In en, this message translates to:
  /// **'Genre'**
  String get metadataGenre;

  /// No description provided for @metadataComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get metadataComment;

  /// No description provided for @metadataPrimaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Primary Info'**
  String get metadataPrimaryTitle;

  /// No description provided for @metadataPrimarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Core track and album information'**
  String get metadataPrimarySubtitle;

  /// No description provided for @metadataExtendedTitle.
  ///
  /// In en, this message translates to:
  /// **'Other Fields'**
  String get metadataExtendedTitle;

  /// No description provided for @metadataExtendedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Disc numbers and BPM'**
  String get metadataExtendedSubtitle;

  /// No description provided for @metadataDiscNumber.
  ///
  /// In en, this message translates to:
  /// **'Disc No.'**
  String get metadataDiscNumber;

  /// No description provided for @metadataDiscTotal.
  ///
  /// In en, this message translates to:
  /// **'Total discs'**
  String get metadataDiscTotal;

  /// No description provided for @metadataBpm.
  ///
  /// In en, this message translates to:
  /// **'BPM'**
  String get metadataBpm;

  /// No description provided for @expandEditor.
  ///
  /// In en, this message translates to:
  /// **'Expand Editor'**
  String get expandEditor;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @invalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid number'**
  String get invalidNumber;

  /// No description provided for @invalidHueRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a hue between {min} and {max}'**
  String invalidHueRange(int min, int max);

  /// No description provided for @sortAscending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get sortDescending;

  /// No description provided for @sidebarExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar'**
  String get sidebarExpand;

  /// No description provided for @sidebarCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get sidebarCollapse;

  /// No description provided for @sidebarTooNarrow.
  ///
  /// In en, this message translates to:
  /// **'Window too narrow — resize to expand'**
  String get sidebarTooNarrow;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get themeMode;

  /// No description provided for @interfaceFont.
  ///
  /// In en, this message translates to:
  /// **'Interface font'**
  String get interfaceFont;

  /// No description provided for @defaultFont.
  ///
  /// In en, this message translates to:
  /// **'Default (built-in)'**
  String get defaultFont;

  /// No description provided for @chooseFont.
  ///
  /// In en, this message translates to:
  /// **'Choose font'**
  String get chooseFont;

  /// No description provided for @searchFonts.
  ///
  /// In en, this message translates to:
  /// **'Search installed fonts'**
  String get searchFonts;

  /// No description provided for @noFontsFound.
  ///
  /// In en, this message translates to:
  /// **'No fonts found'**
  String get noFontsFound;

  /// No description provided for @restoreDefaultFont.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get restoreDefaultFont;

  /// No description provided for @fontPreviewSample.
  ///
  /// In en, this message translates to:
  /// **'The quick brown fox jumps over the lazy dog · 0123456789'**
  String get fontPreviewSample;

  /// No description provided for @renameSettings.
  ///
  /// In en, this message translates to:
  /// **'Tags & rename'**
  String get renameSettings;

  /// No description provided for @singleFileAddMode.
  ///
  /// In en, this message translates to:
  /// **'When adding single file'**
  String get singleFileAddMode;

  /// No description provided for @directoryAddMode.
  ///
  /// In en, this message translates to:
  /// **'When scanning folder'**
  String get directoryAddMode;

  /// No description provided for @addModeAppend.
  ///
  /// In en, this message translates to:
  /// **'Append to list'**
  String get addModeAppend;

  /// No description provided for @addModeReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace existing list'**
  String get addModeReplace;

  /// No description provided for @artistSeparator.
  ///
  /// In en, this message translates to:
  /// **'Artist separator'**
  String get artistSeparator;

  /// No description provided for @artistSeparatorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap an unselected symbol to add it as the active generator; tap another selected symbol to promote it to active; tap the active symbol again to deselect it (at least one stays selected). Other selected symbols keep matching existing filenames unchanged.'**
  String get artistSeparatorSubtitle;

  /// No description provided for @artistSplitDelimiters.
  ///
  /// In en, this message translates to:
  /// **'Artist recognition delimiters'**
  String get artistSplitDelimiters;

  /// No description provided for @artistSplitDelimitersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Splits multiple artists in audio tags by these symbols; leave empty to split native multi-value tags only.'**
  String get artistSplitDelimitersSubtitle;

  /// No description provided for @artistSplitDelimiterHint.
  ///
  /// In en, this message translates to:
  /// **'Enter custom delimiter (e.g. , or feat.)'**
  String get artistSplitDelimiterHint;

  /// No description provided for @artistSplitDelimiterAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get artistSplitDelimiterAdd;

  /// No description provided for @artistSplitDelimiterReset.
  ///
  /// In en, this message translates to:
  /// **'Reset defaults'**
  String get artistSplitDelimiterReset;

  /// No description provided for @artistSplitDelimiterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No custom delimiters — splitting native multi-value tags only'**
  String get artistSplitDelimiterEmpty;

  /// No description provided for @artistSplitDelimiterInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a non-blank symbol without line breaks'**
  String get artistSplitDelimiterInvalid;

  /// No description provided for @artistSplitDelimiterDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This delimiter already exists'**
  String get artistSplitDelimiterDuplicate;

  /// No description provided for @maxArtistsInFileName.
  ///
  /// In en, this message translates to:
  /// **'Max artists in filename'**
  String get maxArtistsInFileName;

  /// No description provided for @maxArtistsInFileNameSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Caps how many artists appear in generated filenames.'**
  String get maxArtistsInFileNameSubtitle;

  /// No description provided for @maxArtistsUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get maxArtistsUnlimited;

  /// No description provided for @artistOverflowSuffix.
  ///
  /// In en, this message translates to:
  /// **'Overflow suffix'**
  String get artistOverflowSuffix;

  /// No description provided for @artistOverflowSuffixNone.
  ///
  /// In en, this message translates to:
  /// **'Truncate only'**
  String get artistOverflowSuffixNone;

  /// No description provided for @maxArtistsPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview: {preview}'**
  String maxArtistsPreview(String preview);

  /// No description provided for @scrollTabsLeft.
  ///
  /// In en, this message translates to:
  /// **'Scroll tabs left'**
  String get scrollTabsLeft;

  /// No description provided for @scrollTabsRight.
  ///
  /// In en, this message translates to:
  /// **'Scroll tabs right'**
  String get scrollTabsRight;

  /// No description provided for @artistSeparatorActive.
  ///
  /// In en, this message translates to:
  /// **'Used in filenames: {separator}'**
  String artistSeparatorActive(String separator);

  /// No description provided for @artistSeparatorKeepOne.
  ///
  /// In en, this message translates to:
  /// **'At least one separator must stay selected'**
  String get artistSeparatorKeepOne;

  /// No description provided for @navTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode'**
  String get navTranscode;

  /// No description provided for @transcodeStart.
  ///
  /// In en, this message translates to:
  /// **'Start transcode'**
  String get transcodeStart;

  /// No description provided for @transcodeCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done! Processed {count} files'**
  String transcodeCompleted(int count);

  /// No description provided for @transcodeProgress.
  ///
  /// In en, this message translates to:
  /// **'Processing... {percent}%'**
  String transcodeProgress(int percent);

  /// No description provided for @transcodeTotalFiles.
  ///
  /// In en, this message translates to:
  /// **'Total {count} tasks'**
  String transcodeTotalFiles(int count);

  /// No description provided for @transcodeEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add audio files to start transcoding'**
  String get transcodeEmptyTitle;

  /// No description provided for @transcodeEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Probe results, skip reasons, and output paths will appear here'**
  String get transcodeEmptySubtitle;

  /// No description provided for @transcodeOutputFormat.
  ///
  /// In en, this message translates to:
  /// **'Output format'**
  String get transcodeOutputFormat;

  /// No description provided for @transcodePreset.
  ///
  /// In en, this message translates to:
  /// **'Lossless preset'**
  String get transcodePreset;

  /// No description provided for @transcodeMp3Bitrate.
  ///
  /// In en, this message translates to:
  /// **'MP3 bitrate'**
  String get transcodeMp3Bitrate;

  /// No description provided for @transcodeAllowFormatOnly.
  ///
  /// In en, this message translates to:
  /// **'Convert files that only need a format change'**
  String get transcodeAllowFormatOnly;

  /// No description provided for @transcodeAllowFormatOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remuxes/converts tracks when spec matches but container format differs.'**
  String get transcodeAllowFormatOnlySubtitle;

  /// No description provided for @transcodeEnableDither.
  ///
  /// In en, this message translates to:
  /// **'Enable triangular dither'**
  String get transcodeEnableDither;

  /// No description provided for @transcodeEnableDitherSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adds TPDF dither when lowering bit depth to reduce quantization noise.'**
  String get transcodeEnableDitherSubtitle;

  /// No description provided for @transcodeConcurrency.
  ///
  /// In en, this message translates to:
  /// **'Concurrency'**
  String get transcodeConcurrency;

  /// No description provided for @transcodeInvalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid value'**
  String get transcodeInvalidNumber;

  /// No description provided for @transcodeConcurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Concurrency ({from}-{to})'**
  String transcodeConcurrencyLabel(Object from, Object to);

  /// No description provided for @transcodeKeepOriginal.
  ///
  /// In en, this message translates to:
  /// **'Keep original'**
  String get transcodeKeepOriginal;

  /// No description provided for @transcodeReplaceOriginal.
  ///
  /// In en, this message translates to:
  /// **'Replace original'**
  String get transcodeReplaceOriginal;

  /// No description provided for @transcodeOutputDirectory.
  ///
  /// In en, this message translates to:
  /// **'Output folder'**
  String get transcodeOutputDirectory;

  /// No description provided for @transcodeChooseOutputDirectory.
  ///
  /// In en, this message translates to:
  /// **'Choose output folder'**
  String get transcodeChooseOutputDirectory;

  /// No description provided for @transcodeOutputDirectoryRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose an output folder first'**
  String get transcodeOutputDirectoryRequired;

  /// No description provided for @transcodeFormatFlac.
  ///
  /// In en, this message translates to:
  /// **'FLAC'**
  String get transcodeFormatFlac;

  /// No description provided for @transcodeFormatWav.
  ///
  /// In en, this message translates to:
  /// **'WAV'**
  String get transcodeFormatWav;

  /// No description provided for @transcodeFormatAlac.
  ///
  /// In en, this message translates to:
  /// **'ALAC (.m4a)'**
  String get transcodeFormatAlac;

  /// No description provided for @transcodeFormatMp3.
  ///
  /// In en, this message translates to:
  /// **'MP3'**
  String get transcodeFormatMp3;

  /// No description provided for @transcodePresetStudio24.
  ///
  /// In en, this message translates to:
  /// **'48kHz / 24bit'**
  String get transcodePresetStudio24;

  /// No description provided for @transcodePresetCd24.
  ///
  /// In en, this message translates to:
  /// **'44.1kHz / 24bit'**
  String get transcodePresetCd24;

  /// No description provided for @transcodePresetCd16.
  ///
  /// In en, this message translates to:
  /// **'44.1kHz / 16bit'**
  String get transcodePresetCd16;

  /// No description provided for @transcodeTaskTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get transcodeTaskTarget;

  /// No description provided for @transcodeTaskOutput.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get transcodeTaskOutput;

  /// No description provided for @transcodeTaskUnknownOutput.
  ///
  /// In en, this message translates to:
  /// **'Pending output path'**
  String get transcodeTaskUnknownOutput;

  /// No description provided for @transcodeTaskUnknownProbe.
  ///
  /// In en, this message translates to:
  /// **'Probe pending'**
  String get transcodeTaskUnknownProbe;

  /// No description provided for @transcodeStatusProbing.
  ///
  /// In en, this message translates to:
  /// **'Probing'**
  String get transcodeStatusProbing;

  /// No description provided for @transcodeStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get transcodeStatusReady;

  /// No description provided for @transcodeStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get transcodeStatusSkipped;

  /// No description provided for @transcodeStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get transcodeStatusQueued;

  /// No description provided for @transcodeStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get transcodeStatusRunning;

  /// No description provided for @transcodeStatusSuccess.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get transcodeStatusSuccess;

  /// No description provided for @transcodeStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get transcodeStatusError;

  /// No description provided for @transcodeSkipLossyToLossless.
  ///
  /// In en, this message translates to:
  /// **'Lossy input cannot be converted to a lossless target'**
  String get transcodeSkipLossyToLossless;

  /// No description provided for @transcodeSkipAlreadyCompliantLossless.
  ///
  /// In en, this message translates to:
  /// **'Already within the target lossless spec'**
  String get transcodeSkipAlreadyCompliantLossless;

  /// No description provided for @transcodeSkipAlreadyCompliantMp3.
  ///
  /// In en, this message translates to:
  /// **'Already matches the target MP3 sample rate and bitrate'**
  String get transcodeSkipAlreadyCompliantMp3;

  /// No description provided for @transcodeSkipUnsupportedSourceFormat.
  ///
  /// In en, this message translates to:
  /// **'Source format is not supported for transcoding'**
  String get transcodeSkipUnsupportedSourceFormat;

  /// No description provided for @transcodeSkipNoOutputDirectory.
  ///
  /// In en, this message translates to:
  /// **'Output folder is required for this output mode'**
  String get transcodeSkipNoOutputDirectory;

  /// No description provided for @transcodeSkipBinaryMissing.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg binaries are missing'**
  String get transcodeSkipBinaryMissing;

  /// No description provided for @transcodeCustomFfmpegInvalid.
  ///
  /// In en, this message translates to:
  /// **'Custom FFmpeg path is invalid or missing'**
  String get transcodeCustomFfmpegInvalid;

  /// No description provided for @transcodeCustomFfprobeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Custom FFprobe path is invalid or missing'**
  String get transcodeCustomFfprobeInvalid;

  /// No description provided for @transcodeConfigureBinaryPath.
  ///
  /// In en, this message translates to:
  /// **'Configure path'**
  String get transcodeConfigureBinaryPath;

  /// No description provided for @transcodeBinaryPathsTitle.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg & FFprobe paths'**
  String get transcodeBinaryPathsTitle;

  /// No description provided for @transcodeBinaryPathsHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave unset to detect automatically from the bundled tools folder or system PATH. Invalid custom paths report an error instead of falling back silently.'**
  String get transcodeBinaryPathsHelp;

  /// No description provided for @transcodeBinarySourceCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get transcodeBinarySourceCustom;

  /// No description provided for @transcodeBinarySourceBundled.
  ///
  /// In en, this message translates to:
  /// **'Bundled'**
  String get transcodeBinarySourceBundled;

  /// No description provided for @transcodeBinarySourceSystemPath.
  ///
  /// In en, this message translates to:
  /// **'System PATH'**
  String get transcodeBinarySourceSystemPath;

  /// No description provided for @transcodeBinarySourceMissing.
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get transcodeBinarySourceMissing;

  /// No description provided for @transcodeBinarySourceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid path'**
  String get transcodeBinarySourceInvalid;

  /// No description provided for @transcodePickBinaryFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get transcodePickBinaryFolder;

  /// No description provided for @transcodePickFfmpeg.
  ///
  /// In en, this message translates to:
  /// **'Choose ffmpeg'**
  String get transcodePickFfmpeg;

  /// No description provided for @transcodePickFfprobe.
  ///
  /// In en, this message translates to:
  /// **'Choose ffprobe'**
  String get transcodePickFfprobe;

  /// No description provided for @transcodeResetBinaryPaths.
  ///
  /// In en, this message translates to:
  /// **'Reset to auto-detect'**
  String get transcodeResetBinaryPaths;

  /// No description provided for @transcodeCustomBinaryApplied.
  ///
  /// In en, this message translates to:
  /// **'Custom binary path updated'**
  String get transcodeCustomBinaryApplied;

  /// No description provided for @transcodeCustomBinaryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Selected file is not a valid FFmpeg/FFprobe executable'**
  String get transcodeCustomBinaryInvalid;

  /// No description provided for @transcodeCustomBinaryNotFoundInFolder.
  ///
  /// In en, this message translates to:
  /// **'No ffmpeg or ffprobe executable found in this folder'**
  String get transcodeCustomBinaryNotFoundInFolder;

  /// No description provided for @transcodeCustomBinaryIncompleteFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder must contain both ffmpeg and ffprobe executables'**
  String get transcodeCustomBinaryIncompleteFolder;

  /// No description provided for @transcodeOpenDownloadPage.
  ///
  /// In en, this message translates to:
  /// **'Open FFmpeg download page'**
  String get transcodeOpenDownloadPage;

  /// No description provided for @transcodeOpenDownloadPageSuccess.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg download page opened'**
  String get transcodeOpenDownloadPageSuccess;

  /// No description provided for @transcodeOpenDownloadPageFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to open FFmpeg download page'**
  String get transcodeOpenDownloadPageFailed;

  /// No description provided for @transcodeOpenBinaryFolder.
  ///
  /// In en, this message translates to:
  /// **'Open FFmpeg folder'**
  String get transcodeOpenBinaryFolder;

  /// No description provided for @transcodeOpenBinaryFolderSuccess.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg folder opened'**
  String get transcodeOpenBinaryFolderSuccess;

  /// No description provided for @transcodeOpenBinaryFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to open FFmpeg folder'**
  String get transcodeOpenBinaryFolderFailed;

  /// No description provided for @transcodeRefreshBinary.
  ///
  /// In en, this message translates to:
  /// **'Refresh check'**
  String get transcodeRefreshBinary;

  /// No description provided for @transcodeRefreshBinarySuccess.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg binaries detected'**
  String get transcodeRefreshBinarySuccess;

  /// No description provided for @transcodeRefreshBinaryStillMissing.
  ///
  /// In en, this message translates to:
  /// **'FFmpeg binaries are still missing'**
  String get transcodeRefreshBinaryStillMissing;

  /// No description provided for @transcodeShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get transcodeShowAll;

  /// No description provided for @transcodeShowReady.
  ///
  /// In en, this message translates to:
  /// **'Only show ready'**
  String get transcodeShowReady;

  /// No description provided for @transcodeShowSkipped.
  ///
  /// In en, this message translates to:
  /// **'Only show skipped'**
  String get transcodeShowSkipped;

  /// No description provided for @transcodeShowSuccess.
  ///
  /// In en, this message translates to:
  /// **'Only show success'**
  String get transcodeShowSuccess;

  /// No description provided for @transcodeShowError.
  ///
  /// In en, this message translates to:
  /// **'Only show errors'**
  String get transcodeShowError;

  /// No description provided for @transcodeSortByName.
  ///
  /// In en, this message translates to:
  /// **'By file name'**
  String get transcodeSortByName;

  /// No description provided for @transcodeSortByFormat.
  ///
  /// In en, this message translates to:
  /// **'By format'**
  String get transcodeSortByFormat;

  /// No description provided for @transcodeSortBySampleRate.
  ///
  /// In en, this message translates to:
  /// **'By sample rate'**
  String get transcodeSortBySampleRate;

  /// No description provided for @transcodeSortByStatus.
  ///
  /// In en, this message translates to:
  /// **'By status'**
  String get transcodeSortByStatus;

  /// No description provided for @transcodeNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No tasks match the current filter'**
  String get transcodeNoMatchTitle;

  /// No description provided for @transcodeNoMatchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust the filter to see your tasks'**
  String get transcodeNoMatchSubtitle;

  /// No description provided for @transcodeSettings.
  ///
  /// In en, this message translates to:
  /// **'Transcode settings'**
  String get transcodeSettings;

  /// No description provided for @navLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get navLyrics;

  /// No description provided for @lyricsSettings.
  ///
  /// In en, this message translates to:
  /// **'Lyrics settings'**
  String get lyricsSettings;

  /// No description provided for @lyricsStartMatch.
  ///
  /// In en, this message translates to:
  /// **'Fetch lyrics'**
  String get lyricsStartMatch;

  /// No description provided for @lyricsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Add audio files to inspect or fetch lyrics'**
  String get lyricsEmptyTitle;

  /// No description provided for @lyricsEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Detects embedded and sidecar lyrics, with batch matching and manual lookup'**
  String get lyricsEmptySubtitle;

  /// No description provided for @lyricsNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No tracks match the current filter'**
  String get lyricsNoMatchTitle;

  /// No description provided for @lyricsNoMatchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust the filter to see other tracks'**
  String get lyricsNoMatchSubtitle;

  /// No description provided for @lyricsProgress.
  ///
  /// In en, this message translates to:
  /// **'Processing... {percent}%'**
  String lyricsProgress(int percent);

  /// No description provided for @lyricsTotalFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} tracks'**
  String lyricsTotalFiles(int count);

  /// No description provided for @lyricsBatchCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done: {saved} saved, {skipped} skipped, {notFound} not found, {failed} failed'**
  String lyricsBatchCompleted(int saved, int skipped, int notFound, int failed);

  /// No description provided for @lyricsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get lyricsFilterAll;

  /// No description provided for @lyricsFilterMissing.
  ///
  /// In en, this message translates to:
  /// **'No lyrics'**
  String get lyricsFilterMissing;

  /// No description provided for @lyricsFilterLineOnly.
  ///
  /// In en, this message translates to:
  /// **'Line-synced only'**
  String get lyricsFilterLineOnly;

  /// No description provided for @lyricsFilterVerbatim.
  ///
  /// In en, this message translates to:
  /// **'Verbatim'**
  String get lyricsFilterVerbatim;

  /// No description provided for @lyricsFilterSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get lyricsFilterSaved;

  /// No description provided for @lyricsFilterError.
  ///
  /// In en, this message translates to:
  /// **'Not found / Error'**
  String get lyricsFilterError;

  /// No description provided for @lyricsSortByName.
  ///
  /// In en, this message translates to:
  /// **'By file name'**
  String get lyricsSortByName;

  /// No description provided for @lyricsSortByTitle.
  ///
  /// In en, this message translates to:
  /// **'By title'**
  String get lyricsSortByTitle;

  /// No description provided for @lyricsSortByArtist.
  ///
  /// In en, this message translates to:
  /// **'By artist'**
  String get lyricsSortByArtist;

  /// No description provided for @lyricsSortByStatus.
  ///
  /// In en, this message translates to:
  /// **'By lyric status'**
  String get lyricsSortByStatus;

  /// No description provided for @lyricsSyncNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get lyricsSyncNone;

  /// No description provided for @lyricsSyncPlain.
  ///
  /// In en, this message translates to:
  /// **'Plain'**
  String get lyricsSyncPlain;

  /// No description provided for @lyricsSyncLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get lyricsSyncLine;

  /// No description provided for @lyricsSyncVerbatim.
  ///
  /// In en, this message translates to:
  /// **'Verbatim'**
  String get lyricsSyncVerbatim;

  /// No description provided for @lyricsTagEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embedded'**
  String get lyricsTagEmbedded;

  /// No description provided for @lyricsTagSidecar.
  ///
  /// In en, this message translates to:
  /// **'Sidecar'**
  String get lyricsTagSidecar;

  /// No description provided for @lyricsStatusScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning'**
  String get lyricsStatusScanning;

  /// No description provided for @lyricsStatusSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching'**
  String get lyricsStatusSearching;

  /// No description provided for @lyricsStatusSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get lyricsStatusSaved;

  /// No description provided for @lyricsStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get lyricsStatusSkipped;

  /// No description provided for @lyricsStatusNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get lyricsStatusNotFound;

  /// No description provided for @lyricsStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get lyricsStatusError;

  /// No description provided for @lyricsManualSearch.
  ///
  /// In en, this message translates to:
  /// **'Manual search'**
  String get lyricsManualSearch;

  /// No description provided for @lyricsRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get lyricsRemoveItem;

  /// No description provided for @lyricsSearchDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Search lyrics'**
  String get lyricsSearchDialogTitle;

  /// No description provided for @lyricsSearchKeywordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter track title or artist'**
  String get lyricsSearchKeywordHint;

  /// No description provided for @lyricsSearchAction.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get lyricsSearchAction;

  /// No description provided for @lyricsSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching lyric candidates found'**
  String get lyricsSearchEmpty;

  /// No description provided for @lyricsPreviewPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Select a candidate on the left to preview formatted lyrics'**
  String get lyricsPreviewPlaceholder;

  /// No description provided for @lyricsPreviewLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading lyrics...'**
  String get lyricsPreviewLoading;

  /// No description provided for @lyricsPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No usable lyrics for this candidate'**
  String get lyricsPreviewUnavailable;

  /// No description provided for @lyricsApplyAndSave.
  ///
  /// In en, this message translates to:
  /// **'Apply & Save'**
  String get lyricsApplyAndSave;

  /// No description provided for @lyricsAppliedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Saved lyrics: {title}'**
  String lyricsAppliedSuccess(String title);

  /// No description provided for @lyricsSaveTarget.
  ///
  /// In en, this message translates to:
  /// **'Save target'**
  String get lyricsSaveTarget;

  /// No description provided for @lyricsSaveTargetHelp.
  ///
  /// In en, this message translates to:
  /// **'Embedded writes directly to audio tags (FLAC/MP3/M4A, etc.); sidecar saves a matching .lrc or .ttml file in the audio folder or a custom folder.'**
  String get lyricsSaveTargetHelp;

  /// No description provided for @lyricsSaveTargetEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embedded tag'**
  String get lyricsSaveTargetEmbedded;

  /// No description provided for @lyricsSaveTargetSidecar.
  ///
  /// In en, this message translates to:
  /// **'Sidecar file'**
  String get lyricsSaveTargetSidecar;

  /// No description provided for @lyricsSaveTargetBoth.
  ///
  /// In en, this message translates to:
  /// **'Embedded + Sidecar'**
  String get lyricsSaveTargetBoth;

  /// No description provided for @lyricsOutputFormat.
  ///
  /// In en, this message translates to:
  /// **'Output format'**
  String get lyricsOutputFormat;

  /// No description provided for @lyricsOutputFormatHelp.
  ///
  /// In en, this message translates to:
  /// **'Verbatim formats automatically fall back to standard line-synced LRC when word timing is unavailable.'**
  String get lyricsOutputFormatHelp;

  /// No description provided for @lyricsFormatVerbatimLrc.
  ///
  /// In en, this message translates to:
  /// **'Bracket verbatim LRC'**
  String get lyricsFormatVerbatimLrc;

  /// No description provided for @lyricsFormatEnhancedLrc.
  ///
  /// In en, this message translates to:
  /// **'Enhanced LRC (<>)'**
  String get lyricsFormatEnhancedLrc;

  /// No description provided for @lyricsFormatLineLrc.
  ///
  /// In en, this message translates to:
  /// **'Line-synced LRC'**
  String get lyricsFormatLineLrc;

  /// No description provided for @lyricsFormatTtml.
  ///
  /// In en, this message translates to:
  /// **'TTML'**
  String get lyricsFormatTtml;

  /// No description provided for @lyricsTranslationLayout.
  ///
  /// In en, this message translates to:
  /// **'Translation layout'**
  String get lyricsTranslationLayout;

  /// No description provided for @lyricsTranslationLayoutHelp.
  ///
  /// In en, this message translates to:
  /// **'Same-timestamp lines work across modern players; inline slash matches MusicPlayer2. Translation and romanization never carry word timestamps.'**
  String get lyricsTranslationLayoutHelp;

  /// No description provided for @lyricsTranslationSameTimestamp.
  ///
  /// In en, this message translates to:
  /// **'Same-timestamp lines'**
  String get lyricsTranslationSameTimestamp;

  /// No description provided for @lyricsTranslationSlashInline.
  ///
  /// In en, this message translates to:
  /// **'Inline / separator'**
  String get lyricsTranslationSlashInline;

  /// No description provided for @lyricsTranslationNone.
  ///
  /// In en, this message translates to:
  /// **'Original only'**
  String get lyricsTranslationNone;

  /// No description provided for @lyricsTracks.
  ///
  /// In en, this message translates to:
  /// **'Lyric tracks'**
  String get lyricsTracks;

  /// No description provided for @lyricsTracksHelp.
  ///
  /// In en, this message translates to:
  /// **'Original is always included; enable translation or romanization to merge when available.'**
  String get lyricsTracksHelp;

  /// No description provided for @lyricsTrackOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get lyricsTrackOriginal;

  /// No description provided for @lyricsTrackTranslation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get lyricsTrackTranslation;

  /// No description provided for @lyricsTrackRomanization.
  ///
  /// In en, this message translates to:
  /// **'Romanization'**
  String get lyricsTrackRomanization;

  /// No description provided for @lyricsConflictPolicy.
  ///
  /// In en, this message translates to:
  /// **'Existing lyrics'**
  String get lyricsConflictPolicy;

  /// No description provided for @lyricsConflictPolicyHelp.
  ///
  /// In en, this message translates to:
  /// **'Skips tracks that already have verbatim lyrics by default, while upgrading missing or line-only tracks.'**
  String get lyricsConflictPolicyHelp;

  /// No description provided for @lyricsConflictSkipVerbatim.
  ///
  /// In en, this message translates to:
  /// **'Skip verbatim'**
  String get lyricsConflictSkipVerbatim;

  /// No description provided for @lyricsConflictSkipExisting.
  ///
  /// In en, this message translates to:
  /// **'Skip all existing'**
  String get lyricsConflictSkipExisting;

  /// No description provided for @lyricsConflictOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite all'**
  String get lyricsConflictOverwrite;

  /// No description provided for @lyricsIncludeMetadataHeaders.
  ///
  /// In en, this message translates to:
  /// **'Include lyric metadata headers'**
  String get lyricsIncludeMetadataHeaders;

  /// No description provided for @lyricsIncludeMetadataHeadersHelp.
  ///
  /// In en, this message translates to:
  /// **'Writes standard header tags (title, artist, album, source, and BragiMint version) at the top of saved lyrics.'**
  String get lyricsIncludeMetadataHeadersHelp;

  /// No description provided for @lyricsSources.
  ///
  /// In en, this message translates to:
  /// **'Online sources'**
  String get lyricsSources;

  /// No description provided for @lyricsSourcesHelp.
  ///
  /// In en, this message translates to:
  /// **'Searches enabled sources in parallel; among high-confidence matches, prefers verbatim lyrics first, then this source order.'**
  String get lyricsSourcesHelp;

  /// No description provided for @lyricsSourceNetease.
  ///
  /// In en, this message translates to:
  /// **'NetEase Cloud Music'**
  String get lyricsSourceNetease;

  /// No description provided for @lyricsSourceQq.
  ///
  /// In en, this message translates to:
  /// **'QQ Music'**
  String get lyricsSourceQq;

  /// No description provided for @lyricsSourceLrclib.
  ///
  /// In en, this message translates to:
  /// **'LRCLIB'**
  String get lyricsSourceLrclib;

  /// No description provided for @lyricsSourceKugou.
  ///
  /// In en, this message translates to:
  /// **'Kugou Music'**
  String get lyricsSourceKugou;

  /// No description provided for @lyricsSourceAmll.
  ///
  /// In en, this message translates to:
  /// **'AMLL-TTML-DB'**
  String get lyricsSourceAmll;

  /// No description provided for @lyricsSourceKuwo.
  ///
  /// In en, this message translates to:
  /// **'Kuwo Music'**
  String get lyricsSourceKuwo;

  /// No description provided for @lyricsSourceMigu.
  ///
  /// In en, this message translates to:
  /// **'Migu Music'**
  String get lyricsSourceMigu;

  /// No description provided for @lyricsSourceQianqian.
  ///
  /// In en, this message translates to:
  /// **'Qianqian Music'**
  String get lyricsSourceQianqian;

  /// No description provided for @lyricsSourceJoox.
  ///
  /// In en, this message translates to:
  /// **'JOOX'**
  String get lyricsSourceJoox;

  /// No description provided for @lyricsSourceLrcapi.
  ///
  /// In en, this message translates to:
  /// **'LrcApi'**
  String get lyricsSourceLrcapi;

  /// No description provided for @lyricsCheckSources.
  ///
  /// In en, this message translates to:
  /// **'Check availability'**
  String get lyricsCheckSources;

  /// No description provided for @lyricsCheckingSources.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get lyricsCheckingSources;

  /// No description provided for @lyricsSourceHealthOk.
  ///
  /// In en, this message translates to:
  /// **'OK · {ms} ms'**
  String lyricsSourceHealthOk(int ms);

  /// No description provided for @lyricsSourceHealthEmpty.
  ///
  /// In en, this message translates to:
  /// **'No results · {ms} ms'**
  String lyricsSourceHealthEmpty(int ms);

  /// No description provided for @lyricsSourceHealthHttpError.
  ///
  /// In en, this message translates to:
  /// **'HTTP {statusCode}'**
  String lyricsSourceHealthHttpError(int statusCode);

  /// No description provided for @lyricsSourceHealthTimeout.
  ///
  /// In en, this message translates to:
  /// **'Timeout'**
  String get lyricsSourceHealthTimeout;

  /// No description provided for @lyricsSourceHealthNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get lyricsSourceHealthNetworkError;

  /// No description provided for @lyricsSourceHealthParseError.
  ///
  /// In en, this message translates to:
  /// **'Parse error'**
  String get lyricsSourceHealthParseError;

  /// No description provided for @lyricsSourceMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get lyricsSourceMoveUp;

  /// No description provided for @lyricsSourceMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get lyricsSourceMoveDown;

  /// No description provided for @lyricsSourceKeepOne.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one online source'**
  String get lyricsSourceKeepOne;

  /// No description provided for @lyricsSkipInstrumental.
  ///
  /// In en, this message translates to:
  /// **'Skip instrumental tracks'**
  String get lyricsSkipInstrumental;

  /// No description provided for @lyricsSkipInstrumentalHelp.
  ///
  /// In en, this message translates to:
  /// **'Skips tracks marked as instrumental/off-vocal and ignores platform placeholder instrumental lyrics during batch matching.'**
  String get lyricsSkipInstrumentalHelp;

  /// No description provided for @lyricsEditLocal.
  ///
  /// In en, this message translates to:
  /// **'View / edit local lyrics'**
  String get lyricsEditLocal;

  /// No description provided for @lyricsEditorTitle.
  ///
  /// In en, this message translates to:
  /// **'Local lyrics'**
  String get lyricsEditorTitle;

  /// No description provided for @lyricsEditorSourceEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embedded'**
  String get lyricsEditorSourceEmbedded;

  /// No description provided for @lyricsEditorSourceSidecar.
  ///
  /// In en, this message translates to:
  /// **'Sidecar'**
  String get lyricsEditorSourceSidecar;

  /// No description provided for @lyricsEditorImportFile.
  ///
  /// In en, this message translates to:
  /// **'Import file'**
  String get lyricsEditorImportFile;

  /// No description provided for @lyricsEditorEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'No local lyrics yet. Type or paste lyrics here, or click \"Import file\" to load an .lrc or .ttml file.'**
  String get lyricsEditorEmptyHint;

  /// No description provided for @lyricsEditorDecodingWarning.
  ///
  /// In en, this message translates to:
  /// **'Possible non-UTF-8 garbled characters detected. Review the text before saving.'**
  String get lyricsEditorDecodingWarning;

  /// No description provided for @lyricsEditorOffsetLabel.
  ///
  /// In en, this message translates to:
  /// **'Offset'**
  String get lyricsEditorOffsetLabel;

  /// No description provided for @lyricsEditorApplyOffset.
  ///
  /// In en, this message translates to:
  /// **'Apply offset'**
  String get lyricsEditorApplyOffset;

  /// No description provided for @lyricsEditorOffsetApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied offset: {deltaMs} ms'**
  String lyricsEditorOffsetApplied(int deltaMs);

  /// No description provided for @lyricsEditorOffsetInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an integer offset within ±{maxMs} ms'**
  String lyricsEditorOffsetInvalid(int maxMs);

  /// No description provided for @lyricsEditorOffsetNoSynced.
  ///
  /// In en, this message translates to:
  /// **'No synced timestamps found to shift'**
  String get lyricsEditorOffsetNoSynced;

  /// No description provided for @lyricsEditorFormatAction.
  ///
  /// In en, this message translates to:
  /// **'Format / Convert'**
  String get lyricsEditorFormatAction;

  /// No description provided for @lyricsBatchCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {saved} saved, {skipped} skipped, {notFound} not found, {failed} failed'**
  String lyricsBatchCancelled(int saved, int skipped, int notFound, int failed);

  /// No description provided for @lyricsCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling...'**
  String get lyricsCancelling;

  /// No description provided for @lyricsToolsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Embedded / sidecar transfer'**
  String get lyricsToolsTooltip;

  /// No description provided for @lyricsExtractEmbeddedToSidecar.
  ///
  /// In en, this message translates to:
  /// **'Extract embedded lyrics to sidecar'**
  String get lyricsExtractEmbeddedToSidecar;

  /// No description provided for @lyricsImportSidecarToEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embed sidecar lyrics into audio tags'**
  String get lyricsImportSidecarToEmbedded;

  /// No description provided for @lyricsTransferCompleted.
  ///
  /// In en, this message translates to:
  /// **'Transfer done: {transferred} converted, {skipped} skipped, {failed} failed'**
  String lyricsTransferCompleted(int transferred, int skipped, int failed);

  /// No description provided for @lyricsTransferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Transfer cancelled: {transferred} converted, {skipped} skipped, {failed} failed'**
  String lyricsTransferCancelled(int transferred, int skipped, int failed);

  /// No description provided for @lyricsSidecarDecodingError.
  ///
  /// In en, this message translates to:
  /// **'Sidecar file contains non-UTF-8 replacement characters; skipped embedding'**
  String get lyricsSidecarDecodingError;

  /// No description provided for @lyricsDownloadFile.
  ///
  /// In en, this message translates to:
  /// **'Download file'**
  String get lyricsDownloadFile;

  /// No description provided for @lyricsDownloadDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Save lyrics file'**
  String get lyricsDownloadDialogTitle;

  /// No description provided for @lyricsDownloadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Saved lyrics file: {fileName}'**
  String lyricsDownloadSuccess(String fileName);

  /// No description provided for @lyricsSidecarDirectory.
  ///
  /// In en, this message translates to:
  /// **'Sidecar save location'**
  String get lyricsSidecarDirectory;

  /// No description provided for @lyricsSidecarDirectoryHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose where external .lrc / .ttml files are saved and discovered. Defaults to the audio file\'s folder.'**
  String get lyricsSidecarDirectoryHelp;

  /// No description provided for @lyricsSidecarSameFolder.
  ///
  /// In en, this message translates to:
  /// **'Same folder as audio'**
  String get lyricsSidecarSameFolder;

  /// No description provided for @lyricsSidecarCustomFolder.
  ///
  /// In en, this message translates to:
  /// **'Custom folder'**
  String get lyricsSidecarCustomFolder;

  /// No description provided for @lyricsSidecarChangeFolder.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get lyricsSidecarChangeFolder;

  /// No description provided for @lyricsSidecarResetFolder.
  ///
  /// In en, this message translates to:
  /// **'Use audio folder'**
  String get lyricsSidecarResetFolder;

  /// No description provided for @lyricsSourceDisclaimerTitle.
  ///
  /// In en, this message translates to:
  /// **'Disclaimer & Acknowledgements'**
  String get lyricsSourceDisclaimerTitle;

  /// No description provided for @lyricsSourceDisclaimerBody.
  ///
  /// In en, this message translates to:
  /// **'Selected decryption and translation layout conventions reference open-source projects including LDDC, WXRIW/QQMusicDecoder, 163MusicLyrics, and MusicPlayer2; community lyrics come from AMLL-TTML-DB (amll-dev/amll-ttml-db), LRCLIB (lrclib.net), and LrcApi (HisAtri/LrcApi).\n\nThird-party platform APIs (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX) and all lyric copyrights belong to their respective owners and platforms. BragiMint has no official affiliation with them, hosts or stores no lyrics, and is strictly for personal study and managing local audio you own.'**
  String get lyricsSourceDisclaimerBody;

  /// No description provided for @metadataSavedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Metadata saved'**
  String get metadataSavedSuccess;

  /// No description provided for @metadataCommentSessionOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Kept in memory for this session only (not yet written to file tags)'**
  String get metadataCommentSessionOnlyHint;

  /// No description provided for @lyricsDiscardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved changes?'**
  String get lyricsDiscardChangesTitle;

  /// No description provided for @lyricsDiscardChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes. Closing now will discard them.'**
  String get lyricsDiscardChangesMessage;

  /// No description provided for @lyricsKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get lyricsKeepEditing;

  /// No description provided for @lyricsDiscardAction.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get lyricsDiscardAction;

  /// No description provided for @lyricsEditorSaveToTarget.
  ///
  /// In en, this message translates to:
  /// **'Save ({target})'**
  String lyricsEditorSaveToTarget(String target);

  /// No description provided for @metadataWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to write tags'**
  String get metadataWriteFailed;

  /// No description provided for @transcodeCompletedWithFailures.
  ///
  /// In en, this message translates to:
  /// **'Completed: {succeeded} succeeded, {failed} failed'**
  String transcodeCompletedWithFailures(int succeeded, int failed);

  /// No description provided for @transcodeCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {succeeded} succeeded, {failed} failed'**
  String transcodeCancelled(int succeeded, int failed);

  /// No description provided for @transcodeCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling...'**
  String get transcodeCancelling;

  /// No description provided for @windowMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// No description provided for @removeItem.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get removeItem;

  /// No description provided for @scanDirectoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No supported audio files found in the selected folder'**
  String get scanDirectoryEmpty;

  /// No description provided for @errorPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Permission denied. Check file or folder access permissions.'**
  String get errorPermissionDenied;

  /// No description provided for @errorFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'File or folder not found. It may have been moved or deleted.'**
  String get errorFileNotFound;

  /// No description provided for @errorNetworkFailed.
  ///
  /// In en, this message translates to:
  /// **'Network request failed. Check your connection and try again.'**
  String get errorNetworkFailed;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Operation timed out. Please try again.'**
  String get errorTimeout;

  /// No description provided for @errorAudioProcessFailed.
  ///
  /// In en, this message translates to:
  /// **'Audio processing failed. Check the file format or logs for details.'**
  String get errorAudioProcessFailed;

  /// No description provided for @errorInvalidFormat.
  ///
  /// In en, this message translates to:
  /// **'Unsupported or corrupted file format.'**
  String get errorInvalidFormat;

  /// No description provided for @errorOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Check logs for details.'**
  String get errorOperationFailed;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @transcodeOutputDirectoryMissing.
  ///
  /// In en, this message translates to:
  /// **'Selected output folder no longer exists'**
  String get transcodeOutputDirectoryMissing;

  /// No description provided for @lyricsFilteredFilesSummary.
  ///
  /// In en, this message translates to:
  /// **'Showing {visible} / {total} tracks (matches all)'**
  String lyricsFilteredFilesSummary(int visible, int total);

  /// No description provided for @lyricsSearchKeywordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a search keyword'**
  String get lyricsSearchKeywordRequired;

  /// No description provided for @generalSettings.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get generalSettings;

  /// No description provided for @fileAddModeSection.
  ///
  /// In en, this message translates to:
  /// **'File import behavior'**
  String get fileAddModeSection;

  /// No description provided for @fileAddModeScopeHelp.
  ///
  /// In en, this message translates to:
  /// **'Applies when adding files or scanning folders across Home, Transcode, and Lyrics pages.'**
  String get fileAddModeScopeHelp;

  /// No description provided for @lyricsTrackOriginalLocked.
  ///
  /// In en, this message translates to:
  /// **'Original track is always included'**
  String get lyricsTrackOriginalLocked;

  /// No description provided for @lyricsSourcesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled sources'**
  String get lyricsSourcesDisabled;

  /// No description provided for @artistSampleA.
  ///
  /// In en, this message translates to:
  /// **'Artist A'**
  String get artistSampleA;

  /// No description provided for @artistSampleB.
  ///
  /// In en, this message translates to:
  /// **'Artist B'**
  String get artistSampleB;

  /// No description provided for @artistSampleC.
  ///
  /// In en, this message translates to:
  /// **'Artist C'**
  String get artistSampleC;

  /// No description provided for @metadataTabTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get metadataTabTags;

  /// No description provided for @metadataTabCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get metadataTabCover;

  /// No description provided for @coverEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No embedded cover'**
  String get coverEmptyTitle;

  /// No description provided for @coverEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Click Replace to choose a local image as the cover'**
  String get coverEmptySubtitle;

  /// No description provided for @coverLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading cover...'**
  String get coverLoading;

  /// No description provided for @coverStatusOriginal.
  ///
  /// In en, this message translates to:
  /// **'Embedded cover'**
  String get coverStatusOriginal;

  /// No description provided for @coverStatusReplaced.
  ///
  /// In en, this message translates to:
  /// **'Replaced (pending save)'**
  String get coverStatusReplaced;

  /// No description provided for @coverStatusCompressed.
  ///
  /// In en, this message translates to:
  /// **'Compressed (pending save)'**
  String get coverStatusCompressed;

  /// No description provided for @coverStatusPendingRemoval.
  ///
  /// In en, this message translates to:
  /// **'Marked for removal (pending save)'**
  String get coverStatusPendingRemoval;

  /// No description provided for @coverInfoFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get coverInfoFormat;

  /// No description provided for @coverInfoDimensions.
  ///
  /// In en, this message translates to:
  /// **'Dimensions'**
  String get coverInfoDimensions;

  /// No description provided for @coverInfoSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get coverInfoSize;

  /// No description provided for @coverDimensionsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get coverDimensionsUnknown;

  /// No description provided for @coverCompressedSummary.
  ///
  /// In en, this message translates to:
  /// **'{before} → {after} (-{percent}%)'**
  String coverCompressedSummary(String before, String after, int percent);

  /// No description provided for @coverCompressedResizedOnly.
  ///
  /// In en, this message translates to:
  /// **'Resized to {dimensions} ({after})'**
  String coverCompressedResizedOnly(String dimensions, String after);

  /// No description provided for @coverActionReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get coverActionReplace;

  /// No description provided for @coverActionExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get coverActionExport;

  /// No description provided for @coverActionCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress'**
  String get coverActionCompress;

  /// No description provided for @coverActionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get coverActionRemove;

  /// No description provided for @coverActionRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore original'**
  String get coverActionRestore;

  /// No description provided for @coverPickDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose cover image'**
  String get coverPickDialogTitle;

  /// No description provided for @coverExportDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Export cover image'**
  String get coverExportDialogTitle;

  /// No description provided for @coverExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Cover exported: {fileName}'**
  String coverExportSuccess(String fileName);

  /// No description provided for @coverAlreadyOptimal.
  ///
  /// In en, this message translates to:
  /// **'Cover is already compact; no further reduction needed'**
  String get coverAlreadyOptimal;

  /// No description provided for @coverCompressing.
  ///
  /// In en, this message translates to:
  /// **'Compressing...'**
  String get coverCompressing;

  /// No description provided for @coverCompressionSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Cover quick compression'**
  String get coverCompressionSettingsTitle;

  /// No description provided for @coverCompressionSettingsHelp.
  ///
  /// In en, this message translates to:
  /// **'Default JPEG re-encoding settings used when quick-compressing covers in the metadata editor. Aspect ratio and audio streams remain untouched.'**
  String get coverCompressionSettingsHelp;

  /// No description provided for @coverCompressionQuality.
  ///
  /// In en, this message translates to:
  /// **'JPEG quality'**
  String get coverCompressionQuality;

  /// No description provided for @coverCompressionMaxDimension.
  ///
  /// In en, this message translates to:
  /// **'Max dimension'**
  String get coverCompressionMaxDimension;

  /// No description provided for @coverCompressionUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get coverCompressionUnlimited;

  /// No description provided for @metadataOnlineMatch.
  ///
  /// In en, this message translates to:
  /// **'Online metadata match'**
  String get metadataOnlineMatch;

  /// No description provided for @metadataSearchDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Online Metadata Match'**
  String get metadataSearchDialogTitle;

  /// No description provided for @metadataSearchKeywordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter title, artist, or album keywords'**
  String get metadataSearchKeywordHint;

  /// No description provided for @metadataSearchSourcesLabel.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get metadataSearchSourcesLabel;

  /// No description provided for @metadataSearchSourceKeepOne.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one metadata source enabled'**
  String get metadataSearchSourceKeepOne;

  /// No description provided for @metadataSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching metadata candidates found'**
  String get metadataSearchEmpty;

  /// No description provided for @metadataSearchAllFailed.
  ///
  /// In en, this message translates to:
  /// **'All selected sources failed. Check your network and try again'**
  String get metadataSearchAllFailed;

  /// No description provided for @metadataSearchPartialFailed.
  ///
  /// In en, this message translates to:
  /// **'Some sources failed ({failed}/{total})'**
  String metadataSearchPartialFailed(int failed, int total);

  /// No description provided for @metadataSearchPreviewPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Select a candidate on the left to preview metadata and cover art'**
  String get metadataSearchPreviewPlaceholder;

  /// No description provided for @metadataSearchCoverLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading cover...'**
  String get metadataSearchCoverLoading;

  /// No description provided for @metadataSearchCoverUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No cover available for this candidate'**
  String get metadataSearchCoverUnavailable;

  /// No description provided for @metadataSearchCoverLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load cover'**
  String get metadataSearchCoverLoadFailed;

  /// No description provided for @metadataSearchCoverRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get metadataSearchCoverRetry;

  /// No description provided for @metadataSearchApplyCover.
  ///
  /// In en, this message translates to:
  /// **'Also write cover'**
  String get metadataSearchApplyCover;

  /// No description provided for @metadataSearchFieldsTitle.
  ///
  /// In en, this message translates to:
  /// **'Fields to write'**
  String get metadataSearchFieldsTitle;

  /// No description provided for @metadataSearchFieldEmpty.
  ///
  /// In en, this message translates to:
  /// **'(Empty)'**
  String get metadataSearchFieldEmpty;

  /// No description provided for @metadataSearchPreservedNote.
  ///
  /// In en, this message translates to:
  /// **'All other tags (album artist, track number, year, genre, lyrics, etc.) stay unchanged; existing artwork is preserved if cover is unchecked.'**
  String get metadataSearchPreservedNote;

  /// No description provided for @metadataSearchApplyAction.
  ///
  /// In en, this message translates to:
  /// **'Apply & Save'**
  String get metadataSearchApplyAction;

  /// No description provided for @metadataSearchAppliedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Online metadata saved: {title}'**
  String metadataSearchAppliedSuccess(String title);

  /// No description provided for @metadataSourceItunes.
  ///
  /// In en, this message translates to:
  /// **'iTunes'**
  String get metadataSourceItunes;

  /// No description provided for @metadataSourceDeezer.
  ///
  /// In en, this message translates to:
  /// **'Deezer'**
  String get metadataSourceDeezer;

  /// No description provided for @metadataSourceMusicBrainz.
  ///
  /// In en, this message translates to:
  /// **'MusicBrainz'**
  String get metadataSourceMusicBrainz;

  /// No description provided for @metadataSourceDisclaimerTitle.
  ///
  /// In en, this message translates to:
  /// **'Online Match Notice & Credits'**
  String get metadataSourceDisclaimerTitle;

  /// No description provided for @metadataSourceDisclaimerBody.
  ///
  /// In en, this message translates to:
  /// **'Single-track online metadata and cover matching runs on demand only (never in batch). Results come from public and third-party endpoints: NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX, iTunes Search API, Deezer Public API, MusicBrainz / Cover Art Archive, and LrcApi (HisAtri/LrcApi). All metadata and artwork copyrights belong to their respective owners and platforms; for personal local library use only.'**
  String get metadataSourceDisclaimerBody;

  /// No description provided for @coverCarrierEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embedded Cover'**
  String get coverCarrierEmbedded;

  /// No description provided for @coverCarrierSidecar.
  ///
  /// In en, this message translates to:
  /// **'External Cover'**
  String get coverCarrierSidecar;

  /// No description provided for @coverCarrierStatusPresent.
  ///
  /// In en, this message translates to:
  /// **'Embedded'**
  String get coverCarrierStatusPresent;

  /// No description provided for @coverCarrierStatusMissing.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get coverCarrierStatusMissing;

  /// No description provided for @coverSidecarCurrentBadge.
  ///
  /// In en, this message translates to:
  /// **'External: {fileName}'**
  String coverSidecarCurrentBadge(String fileName);

  /// No description provided for @coverSidecarEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No external cover found'**
  String get coverSidecarEmptyTitle;

  /// No description provided for @coverSidecarEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Will save as {fileName} in this folder'**
  String coverSidecarEmptySubtitle(String fileName);

  /// No description provided for @coverSidecarSharedWarning.
  ///
  /// In en, this message translates to:
  /// **'Folder-shared cover ({fileName}): modifying or removing it also affects other tracks in this folder.'**
  String coverSidecarSharedWarning(String fileName);

  /// No description provided for @coverSidecarSharedConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Modify folder-shared cover?'**
  String get coverSidecarSharedConfirmTitle;

  /// No description provided for @coverSidecarSharedConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'{fileName} is shared by all tracks in this folder. Continue saving this change?'**
  String coverSidecarSharedConfirmBody(String fileName);

  /// No description provided for @coverActionRunCompress.
  ///
  /// In en, this message translates to:
  /// **'Run compression'**
  String get coverActionRunCompress;

  /// No description provided for @coverActionCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get coverActionCollapse;

  /// No description provided for @coverActionEmbedFromSidecar.
  ///
  /// In en, this message translates to:
  /// **'Embed from external'**
  String get coverActionEmbedFromSidecar;

  /// No description provided for @coverActionSyncToSidecar.
  ///
  /// In en, this message translates to:
  /// **'Save as external'**
  String get coverActionSyncToSidecar;

  /// No description provided for @coverSidecarNamingTitle.
  ///
  /// In en, this message translates to:
  /// **'Default external cover name'**
  String get coverSidecarNamingTitle;

  /// No description provided for @coverSidecarNamingHelp.
  ///
  /// In en, this message translates to:
  /// **'Filename used when creating a new external cover image in the track folder (compatible with Coriander Player, MusicPlayer2, PotPlayer, and VLC).'**
  String get coverSidecarNamingHelp;

  /// No description provided for @coverSidecarNamingCover.
  ///
  /// In en, this message translates to:
  /// **'cover.jpg (Universal)'**
  String get coverSidecarNamingCover;

  /// No description provided for @coverSidecarNamingFolder.
  ///
  /// In en, this message translates to:
  /// **'folder.jpg (Explorer / VLC)'**
  String get coverSidecarNamingFolder;

  /// No description provided for @coverSidecarNamingTrackName.
  ///
  /// In en, this message translates to:
  /// **'Same as audio file'**
  String get coverSidecarNamingTrackName;

  /// No description provided for @coverSaveTargetTitle.
  ///
  /// In en, this message translates to:
  /// **'Online match cover destination'**
  String get coverSaveTargetTitle;

  /// No description provided for @coverSaveTargetHelp.
  ///
  /// In en, this message translates to:
  /// **'Default destination when saving cover artwork from single-track online metadata matching.'**
  String get coverSaveTargetHelp;

  /// No description provided for @coverSaveTargetEmbedded.
  ///
  /// In en, this message translates to:
  /// **'Embedded only'**
  String get coverSaveTargetEmbedded;

  /// No description provided for @coverSaveTargetSidecar.
  ///
  /// In en, this message translates to:
  /// **'External only'**
  String get coverSaveTargetSidecar;

  /// No description provided for @coverSaveTargetBoth.
  ///
  /// In en, this message translates to:
  /// **'Embedded + External'**
  String get coverSaveTargetBoth;

  /// No description provided for @coverPartialSaveWarning.
  ///
  /// In en, this message translates to:
  /// **'Audio tags saved, but external cover update failed: {error}'**
  String coverPartialSaveWarning(String error);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
