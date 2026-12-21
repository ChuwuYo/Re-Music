import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppConstants {
  AppConstants._();

  /// Whether the current platform uses custom frameless window chrome via
  /// `window_manager` (currently Windows; extendable to macOS/Linux once
  /// native runner framing is enabled).
  static bool get usesCustomWindowChrome =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static const int lyricsEditorClassifyDebounceThresholdChars = 4096;
  static const Duration lyricsEditorClassifyDebounceDuration = Duration(
    milliseconds: 150,
  );
  static const int amllMaxIndexBytes = 32 * 1024 * 1024;

  /// Lyric processing defaults.
  static const LyricOutputFormat defaultLyricOutputFormat =
      LyricOutputFormat.verbatimLrc;
  static const LyricTranslationLayout defaultLyricTranslationLayout =
      LyricTranslationLayout.sameTimestamp;
  static const LyricSaveTarget defaultLyricSaveTarget =
      LyricSaveTarget.embedded;
  static const LyricConflictPolicy defaultLyricConflictPolicy =
      LyricConflictPolicy.skipVerbatim;
  static const bool defaultLyricIncludeMetadataHeaders = true;
  static const bool defaultLyricSkipInstrumental = true;
  static const int lyricOffsetMaxAbsMs = 600000;
  static const List<int> lyricQuickOffsetStepsMs = [-500, -100, 100, 500];
  static const List<LyricTrackType> defaultLyricTrackOrder = [
    LyricTrackType.original,
    LyricTrackType.translation,
  ];
  static const int defaultLyricTimestampPrecision = 2;
  static const int lyricTimestampPrecisionMin = 2;
  static const int lyricTimestampPrecisionMax = 3;
  static const int lyricTrackMergeToleranceMs = 100;
  static const int lyricFallbackLineDurationMs = 3000;
  static const String lyricInlineTranslationSeparator = ' / ';
  static const List<String> supportedSidecarLyricExtensions = ['lrc', 'ttml'];

  /// 在线歌词检索与工作台默认值
  static const List<LyricSourceId> defaultLyricSourceOrder = [
    LyricSourceId.netease,
    LyricSourceId.qq,
    LyricSourceId.kugou,
    LyricSourceId.kuwo,
    LyricSourceId.amll,
    LyricSourceId.lrclib,
  ];
  static const List<LyricSourceId> availableLyricSources = [
    LyricSourceId.netease,
    LyricSourceId.qq,
    LyricSourceId.kugou,
    LyricSourceId.kuwo,
    LyricSourceId.migu,
    LyricSourceId.qianqian,
    LyricSourceId.joox,
    LyricSourceId.amll,
    LyricSourceId.lrclib,
  ];
  static const Duration lyricRequestTimeout = Duration(seconds: 10);
  static const int lyricTextMaxBytes = 4 * 1024 * 1024;
  static const int lyricSearchLimit = 10;
  static const int lyricBatchConcurrency = 3;
  static const int lyricMaxAutoFetchAttempts = 8;
  static const int lyricMaxAutoFetchPerSource = 2;
  static const double lyricMinAutoMatchScore = 0.55;
  static const double lyricMinTitleMatchScore = 0.30;
  static const double lyricHighConfidenceMatchScore = 0.85;
  static const String lrclibUserAgent =
      '$appName/$appVersion (https://github.com/ChuwuYo/BragiMint)';
  static const String kuwoDecryptKey = 'yeelion';
  static const String kuwoSearchEndpoint = 'https://search.kuwo.cn/r.s';
  static const String kuwoNewLyricEndpoint =
      'https://newlyric.kuwo.cn/newlyric.lrc';
  static const String kuwoUserAgent = 'Mozilla/5.0';
  static const String desktopBrowserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36';
  static const String miguSearchEndpoint =
      'https://c.musicapp.migu.cn/v1.0/content/search_all.do';
  static const String miguListenStrategyEndpoint =
      'https://app.c.nf.migu.cn/MIGUM3.0/strategy/pc/listen/v1.0';
  static const String miguResourceBaseUrl = 'https://d.musicapp.migu.cn';
  static const String miguSearchSwitchJson =
      '{"song":1,"album":0,"singer":0,"tagSong":1,"mvSong":0,"bestShow":1}';
  static const String miguOrigin = 'https://h5.nf.migu.cn';
  static const String miguReferer = 'https://h5.nf.migu.cn/';
  static const String miguUserAgent = 'Android_migu';
  static const String miguVersion = '6.8.8';
  static const String miguChannel = '014021I';
  static const String qianqianSearchEndpoint =
      'https://music.91q.com/v1/search';
  static const String qianqianTrackLinkEndpoint =
      'https://music.91q.com/v1/song/tracklink';
  static const String qianqianAppId = '16073360';

  /// Qianqian Music public client-side web/app MD5 signing salt (not a private
  /// credential or user secret).
  static const String qianqianSignSecret =
      '0b50b02fd0d73a9c4c8c3a781c30845f'; // ggignore
  static const String qianqianReferer = 'https://music.91q.com/player';
  static const List<String> qianqianLyricHostSuffixes = [
    'taihe.com',
    '91q.com',
    'dmhmusic.com',
    'qianqian.com',
  ];
  static const String jooxSearchEndpoint =
      'https://cache.api.joox.com/openjoox/v2/search_type';
  static const String jooxLyricEndpoint =
      'https://api.joox.com/web-fcgi-bin/web_lyric';
  static const String jooxForwardedForIp = '36.73.34.109';
  static const String jooxOrigin = 'https://www.joox.com';
  static const String jooxReferer = 'https://www.joox.com/';
  static const String jooxCountry = 'hk';
  static const String jooxLanguage = 'zh_TW';

  static const String qrcDecryptKey = '!@#)(*\$%123ZXC!@!@#)(NHL';
  static const List<int> krcDecryptKey = [
    0x40,
    0x47,
    0x61,
    0x77,
    0x5E,
    0x32,
    0x74,
    0x47,
    0x51,
    0x36,
    0x31,
    0x2D,
    0xCE,
    0xD2,
    0x6E,
    0x69,
  ];
  static const String krcMagicHeader = 'krc1';
  static const List<String> amllIndexUrls = [
    'https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/metadata/raw-lyrics-index.jsonl',
    'https://cdn.jsdelivr.net/gh/amll-dev/amll-ttml-db@main/metadata/raw-lyrics-index.jsonl',
  ];
  static const List<String> amllRawLyricBaseUrls = [
    'https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/raw-lyrics/',
    'https://cdn.jsdelivr.net/gh/amll-dev/amll-ttml-db@main/raw-lyrics/',
  ];
  static const Duration amllIndexCacheTtl = Duration(hours: 24);
  static const Duration amllIndexFailureCooldown = Duration(seconds: 60);
  static const String amllIndexCacheFileName =
      'bragimint_amll_ttml_index.jsonl';
  static const double amllMinSearchScore = 0.25;
  static const LyricItemFilter defaultLyricItemFilter = LyricItemFilter.all;
  static const String defaultLyricSortCriteria = 'name';
  static const double settingHelpTooltipMaxWidth = 280.0;
  static const double settingDisclaimerTooltipMaxWidth = 380.0;
  static const Duration settingHelpTooltipWaitDuration = Duration(
    milliseconds: 300,
  );

  /// 在线请求通用重试策略常量（供歌词与元数据仓储复用）
  static const int httpMaxRetries = 2;
  static const Duration httpBaseRetryDelay = Duration(milliseconds: 500);
  static const Duration httpMaxRetryDelay = Duration(seconds: 3);
  static const Set<int> httpRetryStatusCodes = {429, 502, 503, 504};

  /// 单曲在线元数据匹配常量
  static const int metadataSearchLimitPerSource = 8;
  static const Duration metadataRequestTimeout = Duration(seconds: 10);
  static const Duration metadataCoverDownloadTimeout = Duration(seconds: 12);
  static const int metadataCoverMaxBytes = 15 * 1024 * 1024;
  static const int metadataCoverMaxRedirects = 5;
  static const int metadataCoverCacheMaxEntries = 12;
  static const int metadataCoverCacheMaxTotalBytes = 24 * 1024 * 1024;
  static const int metadataCoverNotFoundCacheMaxEntries = 64;
  static const String itunesSearchEndpoint = 'https://itunes.apple.com/search';
  static const String deezerSearchEndpoint =
      'https://api.deezer.com/search/track';
  static const String musicBrainzRecordingEndpoint =
      'https://musicbrainz.org/ws/2/recording/';
  static const String coverArtArchiveReleaseBaseUrl =
      'https://coverartarchive.org/release/';
  static const String coverArtArchiveReleaseGroupBaseUrl =
      'https://coverartarchive.org/release-group/';
  static const String musicBrainzUserAgent =
      '$appName/$appVersion (https://github.com/ChuwuYo/BragiMint)';
  static const Duration musicBrainzMinRequestInterval = Duration(
    milliseconds: 1100,
  );

  /// 过滤并返回合法的歌词轨道顺序，保证始终包含原文轨道且无重复。
  static List<LyricTrackType> sanitizeLyricTrackOrder(
    Iterable<LyricTrackType>? tracks,
  ) {
    if (tracks == null) {
      return List<LyricTrackType>.from(defaultLyricTrackOrder);
    }
    final seen = <LyricTrackType>{};
    final ordered = <LyricTrackType>[];
    for (final track in tracks) {
      if (seen.add(track)) ordered.add(track);
    }
    if (!ordered.contains(LyricTrackType.original)) {
      ordered.insert(0, LyricTrackType.original);
    }
    return ordered;
  }

  /// 过滤并返回合法的在线歌词源优先级列表，保证至少包含一个可用源。
  static List<LyricSourceId> sanitizeLyricSourceOrder(
    Iterable<LyricSourceId>? sources,
  ) {
    if (sources == null) {
      return List<LyricSourceId>.from(defaultLyricSourceOrder);
    }
    final seen = <LyricSourceId>{};
    final ordered = <LyricSourceId>[];
    for (final source in sources) {
      if (availableLyricSources.contains(source) && seen.add(source)) {
        ordered.add(source);
      }
    }
    return ordered.isEmpty
        ? List<LyricSourceId>.from(defaultLyricSourceOrder)
        : ordered;
  }

  /// 默认启用的在线元数据匹配源列表。
  static const List<MetadataSourceId> defaultMetadataEnabledSources = [
    MetadataSourceId.netease,
    MetadataSourceId.qq,
    MetadataSourceId.kugou,
    MetadataSourceId.itunes,
    MetadataSourceId.musicbrainz,
  ];

  /// 过滤并返回合法的在线元数据匹配源列表，保证至少包含一个可用源。
  static List<MetadataSourceId> sanitizeMetadataEnabledSources(
    Iterable<MetadataSourceId>? sources,
  ) {
    if (sources == null) {
      return List<MetadataSourceId>.from(defaultMetadataEnabledSources);
    }
    final seen = <MetadataSourceId>{};
    final ordered = <MetadataSourceId>[];
    for (final source in sources) {
      if (MetadataSourceId.values.contains(source) && seen.add(source)) {
        ordered.add(source);
      }
    }
    return ordered.isEmpty
        ? List<MetadataSourceId>.from(defaultMetadataEnabledSources)
        : ordered;
  }

  /// 支持的音频文件扩展名
  static const List<String> supportedAudioExtensions = [
    'mp3',
    'flac',
    'ogg',
    'm4a',
    'aac',
    'wma',
    'wv',
    'opus',
    'dsf',
    'dff',
  ];

  /// 支持转码探测/输入的音频文件扩展名
  static const List<String> supportedTranscodeInputExtensions = [
    'mp3',
    'flac',
    'wav',
    'm4a',
    'aac',
    'ogg',
    'opus',
    'wma',
  ];

  /// 预定义的命名模式
  static const List<Map<String, String>> predefinedPatterns = [
    {'name': 'Artist - Title', 'pattern': '{artist} - {title}'},
    {'name': 'Title - Artist', 'pattern': '{title} - {artist}'},
    {'name': 'Track - Title', 'pattern': '{track} - {title}'},
    {
      'name': 'Album Artist - Track - Title',
      'pattern': '{albumArtist} - {track} - {title}',
    },
    {
      'name': 'Artist - Album - Title',
      'pattern': '{artist} - {album} - {title}',
    },
  ];

  /// 默认命名模式
  static const String defaultNamingPattern = '{artist} - {title}';

  /// 默认排序标准
  static const String defaultSortCriteria = 'name';

  /// 默认排序顺序（升序）
  static const bool defaultSortAscending = true;

  /// 默认转码排序标准
  static const String defaultTranscodeSortCriteria = 'name';

  /// 默认转码筛选器
  static const TranscodeItemFilter defaultTranscodeItemFilter =
      TranscodeItemFilter.all;

  /// 零宽字符（拆分前会被移除，不能作为有效分隔符保存）
  static final RegExp zeroWidthChars = RegExp(r'[\u200B-\u200D\uFEFF]');

  /// 文件名非法字符正则表达式（含 ASCII 控制字符）
  static final RegExp invalidFilenameChars = RegExp(r'[\\/:*?"<>|\x00-\x1F]');

  /// 文件名非法字符替换字符
  static const String invalidFilenameReplacement = '_';

  /// 数字填充长度
  static const int numberPaddingLength = 2;

  /// 处理状态常量
  static const String errorMetadataReadFailed = 'metadataReadFailed';
  static const String errorLyricDecodingWarning = 'lyricDecodingWarning';

  /// 默认语言代码（null 表示系统语言）
  static const String? defaultLocale = null;

  /// 默认主题模式
  static const ThemeMode defaultThemeMode = ThemeMode.system;

  /// 默认主题色相（范围 0-360）
  static const int defaultThemeHue = 80;

  /// 主题色相范围
  static const int themeHueMin = 0;
  static const int themeHueMax = 360;

  /// 内置默认界面字体（pubspec 中注册的 family），亦作为自定义字体的回退
  static const String defaultFontFamily = 'HanYiJiaShuJian';

  /// 系统字体枚举超时
  static const Duration systemFontLoadTimeout = Duration(seconds: 15);

  /// 字体选择弹窗尺寸
  static const double fontPickerDialogWidth = 420;
  static const double fontPickerDialogHeight = 480;
  static const double fontPreviewTileSize = 48;

  /// 封面载体切换卡最大宽度
  static const double coverCarrierOptionMaxWidth = 260;

  /// 封面扩展名未知时的默认值（用于外挂文件名预览）
  static const String defaultCoverFileExtension = 'jpg';

  /// 主题色实时预览节流间隔（避免拖动时高频重建）
  static const Duration themeHuePreviewInterval = Duration(milliseconds: 50);

  /// 主题色实时预览最小变化步进（拖动中小于该值不触发主题重建）
  static const int themeHuePreviewMinDelta = 2;

  /// 主题色彩虹条（OKLCH）参数
  static const int themeHueGradientStep = 30;
  static const double themeHueGradientChroma = 0.10;
  static const double themeHueGradientLightnessLight = 0.80;
  static const double themeHueGradientLightnessDark = 0.70;

  /// 主题种子色（OKLCH）参数
  /// 与 Charlotte 的主色参数保持一致，提升滑块和实际主题的对应性。
  static const double themeHueSeedLightness = 0.70;
  static const double themeHueSeedChroma = 0.14;

  /// 默认文件过滤器
  static const FileFilter defaultFileFilter = FileFilter.all;

  /// 默认占位符文本
  static const String defaultUnknownArtist = 'Unknown artist';
  static const String defaultUnknownTitle = 'Unknown title';
  static const String defaultUnknownAlbum = 'Unknown album';
  static const String defaultUntitledTrack = 'Untitled track';

  /// 默认艺术家分隔符（多个艺术家时使用什么符号分割）
  static const String defaultArtistSeparator = '_';

  /// 内部展示使用的艺术家分隔符
  static const String internalArtistDisplaySeparator = '; ';

  /// 默认艺术家识别分隔符列表（用于从标签文本拆分多位艺术家）
  static const List<String> defaultArtistSplitDelimiters = [
    '/',
    '／',
    ';',
    '；',
    '、',
  ];

  /// 校验艺术家识别分隔符是否合法（允许自定义符号/词组，拒绝空串、纯空白和控制换行符）
  static bool isValidArtistSplitDelimiter(String delimiter) {
    return delimiter.trim().isNotEmpty &&
        !delimiter.contains('\u0000') &&
        !delimiter.contains('\r') &&
        !delimiter.contains('\n') &&
        !zeroWidthChars.hasMatch(delimiter);
  }

  /// 过滤并返回合法的艺术家识别分隔符列表，保持传入顺序并去重。
  /// 传入 null 时返回默认列表；显式传入空列表时保留空列表（仅按原生多值标签拆分）。
  static List<String> sanitizeArtistSplitDelimiters(
    Iterable<String>? delimiters,
  ) {
    if (delimiters == null) {
      return List<String>.from(defaultArtistSplitDelimiters);
    }
    final seen = <String>{};
    final ordered = <String>[];
    for (final delimiter in delimiters) {
      if (isValidArtistSplitDelimiter(delimiter) && seen.add(delimiter)) {
        ordered.add(delimiter);
      }
    }
    return ordered;
  }

  /// 结构化艺术家结果中的 key
  static const String tagArtistTrackKey = 'trackArtist';
  static const String tagArtistAlbumKey = 'albumArtist';

  /// 常用元数据字段名
  static const String normalizedAlbumArtistMetadataKey = 'albumartist';
  static const String mp3TrackArtistFrameId = 'TPE1';
  static const String mp3AlbumArtistFrameId = 'TPE2';
  static const String vorbisTrackArtistCommentKey = 'ARTIST';
  static const String vorbisAlbumArtistCommentKey = 'ALBUMARTIST';

  /// 可选的艺术家分隔符列表
  static const List<String> artistSeparatorOptions = ['_', ';', ',', '·', '、'];

  /// 默认允许的艺术家分隔符列表
  static const List<String> defaultAllowedArtistSeparators = ['_'];

  /// 文件名中默认最多保留的艺术家数量（0 表示不限制）
  static const int defaultMaxArtistsInFileName = 2;

  /// 文件名艺术家上限可选预设（0 表示不限制）
  static const List<int> maxArtistsInFileNameOptions = [1, 2, 3, 4, 0];

  /// 文件名艺术家上限最大有效值
  static const int maxArtistsInFileNameUpperBound = 20;

  /// 默认超出艺术家上限时的替代后缀
  static const String defaultArtistOverflowSuffix = '…';

  /// 可选的超出艺术家上限替代后缀（空字符串表示仅截断）
  static const List<String> artistOverflowSuffixOptions = [
    '…',
    '等',
    'et al.',
    '',
  ];

  /// 校验文件名艺术家上限是否合法（0 表示不限制）
  static bool isValidMaxArtistsInFileName(int value) {
    return value == 0 ||
        (value >= 1 && value <= maxArtistsInFileNameUpperBound);
  }

  /// 校验超出艺术家上限替代后缀是否合法
  static bool isValidArtistOverflowSuffix(String suffix) {
    return artistOverflowSuffixOptions.contains(suffix) &&
        !invalidFilenameChars.hasMatch(suffix);
  }

  /// 校验艺术家分隔符是否可用于文件名
  static bool isValidArtistSeparator(String separator) {
    return separator.isNotEmpty &&
        artistSeparatorOptions.contains(separator) &&
        !invalidFilenameChars.hasMatch(separator);
  }

  /// 过滤并返回合法的艺术家分隔符列表，保持传入顺序，保证至少包含一个有效符号。
  /// 首项即当前用于生成文件名的分隔符，顺序由用户点选决定。
  static List<String> sanitizeAllowedArtistSeparators(
    Iterable<String>? separators,
  ) {
    if (separators == null) {
      return List<String>.from(defaultAllowedArtistSeparators);
    }
    final seen = <String>{};
    final ordered = <String>[];
    for (final separator in separators) {
      if (isValidArtistSeparator(separator) && seen.add(separator)) {
        ordered.add(separator);
      }
    }
    return ordered.isEmpty
        ? List<String>.from(defaultAllowedArtistSeparators)
        : ordered;
  }

  /// 默认文件添加模式
  static const FileAddMode defaultSingleFileAddMode = FileAddMode.append;
  static const FileAddMode defaultDirectoryAddMode = FileAddMode.append;

  /// 默认转码设置
  static const TranscodeOutputFormat defaultTranscodeOutputFormat =
      TranscodeOutputFormat.flac;
  static const TranscodeLosslessPreset defaultTranscodeLosslessPreset =
      TranscodeLosslessPreset.cd16;
  static const int defaultTranscodeMp3BitRateKbps = 320;
  static const bool defaultAllowFormatOnlyConversion = false;
  static const bool defaultEnableTranscodeDither = false;
  static const TranscodeOutputMode defaultTranscodeOutputMode =
      TranscodeOutputMode.keepOriginal;
  static const int transcodeConcurrencyMin = 1;
  static const int transcodeConcurrencyMax = 5;
  static const int defaultTranscodeConcurrency = 2;
  static const List<int> transcodeMp3BitRateOptions = [128, 192, 256, 320];
  static const double transcodeSettingFieldWidth = 220;
  static const double binaryToolLabelWidth = 72;

  /// 转码工具打包相关
  static const String bundledToolsDirectory = 'tools';
  static const String bundledFfmpegDirectory = 'ffmpeg';
  static const String bundledWindowsDirectory = 'windows';
  static const String bundledMacosDirectory = 'macos';
  static const String bundledLinuxDirectory = 'linux';
  static const String ffmpegBaseName = 'ffmpeg';
  static const String ffprobeBaseName = 'ffprobe';
  static String executableNameFor(String baseName, {required bool isWindows}) =>
      isWindows ? '$baseName.exe' : baseName;
  static const Duration ffmpegValidationTimeout = Duration(seconds: 5);
  static const String replaceTempFileMarker = '.bragimint-transcoding';
  static const String ffmpegWindowsDownloadUrl =
      'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-full.7z';
  static const String ffmpegOfficialDownloadUrl =
      'https://ffmpeg.org/download.html';
  static const String logsDirectoryName = 'logs';
  static const String probeErrorLogFileName = 'probe_errors.log';
  static const String transcodeErrorLogFileName = 'transcode_errors.log';

  /// 转码跳过原因 key
  static const String transcodeSkipLossyToLossless =
      'transcodeSkipLossyToLossless';
  static const String transcodeSkipAlreadyCompliantLossless =
      'transcodeSkipAlreadyCompliantLossless';
  static const String transcodeSkipAlreadyCompliantMp3 =
      'transcodeSkipAlreadyCompliantMp3';
  static const String transcodeSkipUnsupportedSourceFormat =
      'transcodeSkipUnsupportedSourceFormat';
  static const String transcodeSkipNoOutputDirectory =
      'transcodeSkipNoOutputDirectory';
  static const String transcodeSkipOutputDirectoryMissing =
      'transcodeSkipOutputDirectoryMissing';
  static const String transcodeSkipBinaryMissing = 'transcodeSkipBinaryMissing';
  static const String transcodeCustomFfmpegInvalid =
      'transcodeCustomFfmpegInvalid';
  static const String transcodeCustomFfprobeInvalid =
      'transcodeCustomFfprobeInvalid';

  /// 窗口配置
  static const double defaultWindowWidth = 1440;
  static const double defaultWindowHeight = 900;
  static const double minimumWindowWidth = 900;
  static const double minimumWindowHeight = 760;

  /// 左侧栏响应式：窗口宽度低于此值时自动收起
  static const double sidebarAutoCollapseWidth = 1000.0;
  static const double sidebarCollapsedWidth = 56.0;
  static const double sidebarExpandedWidth = 220.0;

  /// 侧边栏默认是否展开
  static const bool defaultSidebarExpanded = true;

  /// UI 间距常量
  static const double spacingTiny = 2.0;
  static const double spacingExtraSmall = 4.0;
  static const double spacingSmall = 8.0;
  static const double spacingMediumSmall = 12.0;
  static const double spacingMedium = 16.0;
  static const double spacingLarge = 24.0;

  /// 根据总数和可见数推导列表展示状态
  static ListState resolveListState(int totalCount, int visibleCount) {
    if (totalCount == 0) return ListState.empty;
    if (visibleCount == 0) return ListState.noMatch;
    return ListState.ready;
  }

  /// 边框半径常量
  static const double borderRadiusSmall = 4.0;
  static const double borderRadiusMedium = 8.0;
  static const double borderRadiusLarge = 16.0;

  /// 动画时长
  static const Duration defaultAnimationDuration = Duration(milliseconds: 300);
  static const Duration fastAnimationDuration = Duration(milliseconds: 150);
  static const Duration settingsTabTransitionDuration = Duration(
    milliseconds: 200,
  );
  static const Duration settingsTabReverseTransitionDuration = Duration(
    milliseconds: 120,
  );

  /// 水平分类标签栏滚动常量
  static const double categoryTabScrollStep = 200.0;
  static const double categoryTabEdgeFadeWidth = 24.0;

  /// 元数据并发读取数量上限
  static const int metadataConcurrency = 8;

  /// 转码探测并发数量上限
  static const int transcodeProbeConcurrency = 4;

  /// 设置相关常量
  static const String settingsFileName = 'bragimint.settings.json';
  static const String legacySettingsFileName = 'remusic.settings.json';
  static const String legacyAppName = 'ReMusic';
  static const Duration settingsSaveDebounce = Duration(milliseconds: 200);
  static const String jsonIndent = '  ';
  static const String programFilesPath = 'program files';
  static const String windowsAppsPath = 'windowsapps';
  static const String appName = 'BragiMint';
  static const String appVersion = '0.3.2';

  /// UI 尺寸常量
  static const double defaultMenuWidth = 260.0;
  static const double menuMinWidth = 140.0;
  static const double menuMaxWidth = 420.0;
  static const double menuPaddingAndIconSpace = 76.0;
  static const double renameSettingsNarrowWidth = 480.0;
  static const double artistSeparatorOptionWidth = 40.0;

  /// 主题色选择器尺寸常量
  static const double themeHueSliderTrackHeight = 24.0;
  static const double themeHueSliderThumbHeight = 16.0;
  static const double themeHueInputWidth = 64.0;
  static const double themeHueControlHeight = 32.0;
  static const double themeHueSliderEdgeInset =
      (themeHueSliderTrackHeight - themeHueSliderThumbHeight) / 2;

  /// 阴影相关常量
  static const double shadowBlurRadius = 18.0;
  static const double shadowOffsetY = 8.0;
  static const double highlightBlurRadius = 12.0;
  static const double highlightOffsetY = -2.0;
  static const double floatingPanelShadowDarkAlpha = 0.6;
  static const double floatingPanelShadowLightAlpha = 0.22;
  static const double floatingPanelHighlightAlpha = 0.6;
  static const double floatingPanelBorderAlpha = 0.7;

  /// 主页文件列表底部留白（为 BottomRightPanel 悬浮面板预留空间）
  static const double homeListBottomPadding = 80.0;

  /// 页面切换动画横向位移量（AnimatedSwitcher slide offset）
  static const double pageTransitionSlideOffset = 0.03;

  /// 通用对话框相关常量
  static const double dialogMaxWidth = 720.0;

  /// 元数据编辑对话框尺寸约束
  /// 当窗口处于最小限制 900x760 时，配合左右各 24px 的 insetPadding（可用宽度 852px），
  /// 对话框会自动响应式收缩适应视口；在较宽窗口下最大限制为 860px 以保证双栏排版最佳阅读体验。
  static const double metadataDialogMaxWidth = 860.0;
  static const double metadataDialogMaxHeight = 700.0;

  static const List<String> supportedCoverImageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'bmp',
    'gif',
    'webp',
  ];
  static const List<String> sidecarCoverReadExtensions = [
    'jpg',
    'jpeg',
    'png',
    'bmp',
    'gif',
  ];
  static const List<String> sidecarCoverSharedBaseNames = [
    'cover',
    'folder',
    'front',
  ];
  static const CoverSidecarNaming defaultCoverSidecarNaming =
      CoverSidecarNaming.cover;
  static const CoverSaveTarget defaultCoverSaveTarget =
      CoverSaveTarget.embedded;
  static const int coverMaxSourceBytes = 32 * 1024 * 1024;
  static const List<int> coverCompressionQualityOptions = [75, 85, 90, 95];
  static const int defaultCoverCompressionQuality = 85;
  static const List<int> coverCompressionMaxDimensionOptions = [
    0,
    600,
    1000,
    1400,
  ];
  static const int defaultCoverCompressionMaxDimension = 1000;
  static const double coverPreviewSize = 240.0;
  static bool isValidCoverCompressionQuality(int value) =>
      coverCompressionQualityOptions.contains(value);
  static bool isValidCoverCompressionMaxDimension(int value) =>
      coverCompressionMaxDimensionOptions.contains(value);
  static const double dialogPadding = 20.0;
  static const double dialogHorizontalPadding = 24.0;
  static const double dialogVerticalPadding = 24.0;

  /// 进度条相关常量
  static const double progressPanelMinWidth = 220.0;
  static const double progressPanelMaxWidth = 320.0;
  static const double progressBorderRadius = 4.0;

  /// 提示通知（SnackBar）相关常量
  static const Duration snackBarDefaultDuration = Duration(seconds: 2);
  static const double snackBarDefaultHorizontalMargin = spacingMedium;
  static const double snackBarDefaultBottomMargin = spacingMedium;
  static const double homeRenameSnackBarTargetWidth = 400.0;
  static const double snackBarAdaptiveMinWidth = 180.0;
  static const double snackBarAdaptiveMaxWidth = homeRenameSnackBarTargetWidth;
  static const double snackBarNarrowAvoidanceWidth = 1100.0;
  static const double snackBarBottomActionClearance = 64.0;

  /// 主题与高亮透明度常量
  static const double matchedNameCardAlpha = 0.14;
  static const double matchedNameBorderAlpha = 0.7;
  static const double themeHueSliderBorderAlpha = 0.6;
  static const double themeHueThumbFillAlpha = 0.78;
  static const double themeHueThumbStrokeAlpha = 0.18;
  static const double bannerErrorBackgroundAlpha = 0.12;
  static const double bannerErrorBorderAlpha = 0.35;
  static const double bannerErrorButtonBorderAlpha = 0.5;

  /// 图标相关常量
  static const double iconSizeSmall = 16.0;
  static const double iconSizeMedium = 18.0;
  static const double iconSizeNotice = 20.0;
  static const double iconSizeDefault = 24.0;
  static const double iconSizeExtraLarge = 72.0;
  static const double iconSizeHuge = 80.0;

  /// 标题栏相关常量
  static const double titleBarHeight = 40.0;
  static const double titleBarLogoWidth = 28.0;
  static const double titleBarLogoHeight = 28.0;
  static const double titleBarLeftPadding = 12.0;
  static const double titleBarRightPadding = 8.0;
  static const double titleBarRightMargin = 4.0;
  static const double titleBarIconSpacing = 8.0;
  static const Color titleBarCloseHoverColor = Color(0xFFE81123);
  static const Color titleBarClosePressedColor = Color(0xFFB71C1C);
}

/// 文件过滤器枚举
enum FileFilter { all, valid, invalid }

/// 文件添加模式枚举（点击添加文件/扫描目录时的行为）
enum FileAddMode { append, replace }

/// 处理状态枚举
enum ProcessingStatus { pending, success, error }

/// 应用页面枚举
enum AppPage { home, transcode, lyrics, settings }

/// 设置页分类枚举
enum SettingsCategory { general, appearance, rename, transcode, lyrics }

/// 列表内容状态
enum ListState { empty, noMatch, ready }

/// 转码输出格式
enum TranscodeOutputFormat { flac, wav, alac, mp3 }

/// 无损输出目标规格
enum TranscodeLosslessPreset {
  studio24,
  cd24,
  cd16;

  int get sampleRate => switch (this) {
    TranscodeLosslessPreset.studio24 => 48000,
    TranscodeLosslessPreset.cd24 || TranscodeLosslessPreset.cd16 => 44100,
  };

  int get bitDepth => switch (this) {
    TranscodeLosslessPreset.studio24 || TranscodeLosslessPreset.cd24 => 24,
    TranscodeLosslessPreset.cd16 => 16,
  };
}

/// 转码输出策略
enum TranscodeOutputMode { keepOriginal, replaceOriginal, outputDirectory }

/// 转码任务状态
enum TranscodeItemStatus {
  pending,
  probing,
  ready,
  skipped,
  queued,
  running,
  success,
  error,
}

/// 转码列表筛选器
enum TranscodeItemFilter { all, ready, skipped, success, error }

/// Synchronization granularity of a lyric document.
enum LyricSyncType { none, plain, line, verbatim }

/// Supported lyric input formats.
enum LyricFormat {
  unknown,
  plain,
  lineLrc,
  verbatimLrc,
  enhancedLrc,
  yrc,
  qrc,
  krc,
  lrcx,
  ttml,
}

/// Supported lyric serialization formats.
enum LyricOutputFormat { verbatimLrc, enhancedLrc, lineLrc, ttml }

/// Placement of translated and romanized lyric tracks.
enum LyricTranslationLayout { sameTimestamp, slashInline, none }

/// Destination for saved lyrics.
enum LyricSaveTarget { embedded, sidecar, both }

/// Behavior when target lyrics already exist.
enum LyricConflictPolicy { skipVerbatim, skipExisting, overwrite }

/// Logical lyric track.
enum LyricTrackType { original, translation, romanization }

/// Supported online lyric providers.
enum LyricSourceId {
  netease,
  qq,
  lrclib,
  kugou,
  kuwo,
  migu,
  qianqian,
  joox,
  amll,
}

/// Supported online metadata providers for single-track manual matching.
enum MetadataSourceId {
  netease,
  qq,
  kugou,
  kuwo,
  migu,
  qianqian,
  joox,
  itunes,
  deezer,
  musicbrainz,
}

/// 歌词任务单项状态
enum LyricItemStatus {
  idle,
  scanning,
  searching,
  saved,
  skipped,
  notFound,
  error,
}

/// 歌词列表筛选器
enum LyricItemFilter { all, missing, lineOnly, verbatim, saved, error }

/// 本地歌词载体互转方向
enum LyricTransferDirection { embeddedToSidecar, sidecarToEmbedded }

/// 默认外挂封面命名策略（兼容 Coriander Player / MusicPlayer2 / PotPlayer / VLC）
enum CoverSidecarNaming { cover, folder, trackName }

/// 在线匹配封面保存目标
enum CoverSaveTarget { embedded, sidecar, both }
