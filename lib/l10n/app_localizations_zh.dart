// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Re:Music';

  @override
  String get clearList => '清空列表';

  @override
  String get language => '语言';

  @override
  String get followSystem => '自动';

  @override
  String get chinese => '简体中文';

  @override
  String get english => 'English';

  @override
  String get switchToDark => '深色模式';

  @override
  String get switchToLight => '浅色模式';

  @override
  String get themeColor => '主题色';

  @override
  String get themeHueLabel => '色相 (Hue)';

  @override
  String get addFiles => '添加文件';

  @override
  String get scanDirectory => '扫描目录';

  @override
  String get namingMode => '命名模式';

  @override
  String namingModeHint(Object artist, Object title) {
    return '选择或输入自定义模式（例如：$artist - $title）';
  }

  @override
  String get patternArtistTitle => '艺术家 - 标题';

  @override
  String get patternTitleArtist => '标题 - 艺术家';

  @override
  String get patternTrackTitle => '音轨号 - 标题';

  @override
  String get patternAlbumArtistTrackTitle => '专辑艺术家 - 音轨号 - 标题';

  @override
  String get patternArtistAlbumTitle => '艺术家 - 专辑 - 标题';

  @override
  String get customPattern => '自定义模式';

  @override
  String get filter => '筛选';

  @override
  String get showAll => '显示全部';

  @override
  String get showNoRenameNeeded => '仅显示无需重命名';

  @override
  String get showNeedRename => '仅显示需重命名';

  @override
  String get sort => '排序';

  @override
  String get sortByName => '按文件名';

  @override
  String get sortByArtist => '按艺术家';

  @override
  String get sortByTitle => '按标题';

  @override
  String get sortBySize => '按大小';

  @override
  String get sortByModifiedTime => '按修改时间';

  @override
  String get emptyTitle => '拖入文件或点击添加';

  @override
  String get emptySubtitle => '支持 MP3、FLAC、M4A 等常见音频格式';

  @override
  String get noMatchTitle => '没有符合当前筛选的文件';

  @override
  String get noMatchSubtitle => '请调整筛选条件后再查看';

  @override
  String processingProgress(int percent) {
    return '处理中... $percent%';
  }

  @override
  String totalFiles(int count) {
    return '共 $count 个文件';
  }

  @override
  String get startRename => '开始';

  @override
  String renameCompleted(int count) {
    return '完成！成功重命名 $count 个文件';
  }

  @override
  String renamePartial(int renamed, int failed) {
    return '已重命名 $renamed 个文件，$failed 个失败';
  }

  @override
  String get readingMetadata => '正在读取元数据...';

  @override
  String get readFailed => '读取失败';

  @override
  String get nameMatches => '名称符合标准';

  @override
  String get renameToPrefix => '重命名为：';

  @override
  String get unknownArtist => '未知艺术家';

  @override
  String get unknownTitle => '未知标题';

  @override
  String get unknownAlbum => '未知专辑';

  @override
  String get untitledTrack => '未命名音轨';

  @override
  String get metadataReadFailed => '无法读取元数据';

  @override
  String get renameFailed => '重命名文件失败';

  @override
  String get unknownError => '未知错误';

  @override
  String get editTags => '编辑标签';

  @override
  String get metadataEditorTitle => '编辑元数据';

  @override
  String get metadataTitle => '标题';

  @override
  String get metadataTrackArtist => '曲目艺术家';

  @override
  String get metadataAlbumArtist => '专辑艺术家';

  @override
  String get metadataAlbum => '专辑';

  @override
  String get metadataTrackNumber => '音轨号';

  @override
  String get metadataTrackTotal => '总音轨数';

  @override
  String get metadataYear => '年份';

  @override
  String get metadataGenre => '流派';

  @override
  String get metadataLanguage => '语言';

  @override
  String get metadataComment => '注释';

  @override
  String get metadataPrimaryTitle => '主要信息';

  @override
  String get metadataPrimarySubtitle => '核心曲目与专辑信息';

  @override
  String get metadataExtendedTitle => '其他项';

  @override
  String get metadataExtendedSubtitle => '光盘编号与节拍 (BPM)';

  @override
  String get metadataDiscNumber => '光盘号';

  @override
  String get metadataDiscTotal => '总光盘数';

  @override
  String get metadataComposer => '作曲';

  @override
  String get metadataLyricist => '作词';

  @override
  String get metadataBpm => 'BPM (节拍)';

  @override
  String get metadataPublisher => '发行方';

  @override
  String get metadataLyrics => '歌词';

  @override
  String get customTagsTitle => '自定义标签';

  @override
  String get customTagsSubtitle => '支持自定义键值对元数据';

  @override
  String get addCustomTag => '添加自定义标签';

  @override
  String get customTagKey => '标签名称 (Key)';

  @override
  String get customTagValue => '内容值 (Value)';

  @override
  String get deleteCustomTag => '删除标签';

  @override
  String get expandEditor => '展开编辑';

  @override
  String get viewFullContent => '查看完整内容';

  @override
  String get apply => '应用';

  @override
  String get confirm => '确认';

  @override
  String get cancel => '取消';

  @override
  String get close => '关闭';

  @override
  String get invalidNumber => '请输入有效的数字';

  @override
  String invalidHueRange(int min, int max) {
    return '请输入 $min 到 $max 之间的色相值';
  }

  @override
  String get sortAscending => '升序';

  @override
  String get sortDescending => '降序';

  @override
  String get sidebarExpand => '展开侧边栏';

  @override
  String get sidebarCollapse => '收起侧边栏';

  @override
  String get sidebarTooNarrow => '窗口太窄，拖宽窗口后可展开';

  @override
  String get navHome => '主页';

  @override
  String get navSettings => '设置';

  @override
  String get appearance => '外观';

  @override
  String get themeMode => '主题模式';

  @override
  String get renameSettings => '重命名设置';

  @override
  String get singleFileAddMode => '添加单文件时';

  @override
  String get directoryAddMode => '扫描目录时';

  @override
  String get addModeAppend => '叠加到列表';

  @override
  String get addModeReplace => '替换现有列表';

  @override
  String get artistSeparator => '艺术家分隔符';

  @override
  String get artistSeparatorSubtitle =>
      '当前符号用于生成新文件名；其余选中符号用于识别已有文件名并保留不改。点击符号设为当前，再点取消。';

  @override
  String get artistSplitDelimiters => '艺术家识别分隔符';

  @override
  String get artistSplitDelimitersSubtitle =>
      '用于从音频标签中拆分多位艺术家（如 /、;、feat.）。支持自定义符号；清空后仅按标签原生多值拆分。';

  @override
  String get artistSplitDelimiterHint => '输入自定义符号（如 , 或 feat.）';

  @override
  String get artistSplitDelimiterAdd => '添加';

  @override
  String get artistSplitDelimiterReset => '恢复默认';

  @override
  String get artistSplitDelimiterEmpty => '当前无自定义分隔符，仅按标签原生多值拆分';

  @override
  String get artistSplitDelimiterInvalid => '请输入非空白且不含换行符的符号';

  @override
  String get artistSplitDelimiterDuplicate => '该分隔符已存在';

  @override
  String get maxArtistsInFileName => '文件名艺术家上限';

  @override
  String get maxArtistsInFileNameSubtitle =>
      '限制生成文件名时最多保留的艺术家数量，避免多位合作者导致文件名过长。';

  @override
  String get maxArtistsUnlimited => '不限制';

  @override
  String get artistOverflowSuffix => '超出时的替代符号';

  @override
  String get artistOverflowSuffixNone => '仅截断';

  @override
  String maxArtistsPreview(String preview) {
    return '示例：$preview';
  }

  @override
  String get scrollTabsLeft => '向左滚动分类';

  @override
  String get scrollTabsRight => '向右滚动分类';

  @override
  String artistSeparatorActive(String separator) {
    return '用于生成文件名：$separator';
  }

  @override
  String get artistSeparatorKeepOne => '至少需要保留一个分隔符';

  @override
  String get navTranscode => '转码';

  @override
  String get transcodeTitle => '转码';

  @override
  String get transcodeStart => '开始转码';

  @override
  String transcodeCompleted(int count) {
    return '完成！成功处理 $count 个文件';
  }

  @override
  String transcodeProgress(int percent) {
    return '处理中... $percent%';
  }

  @override
  String transcodeTotalFiles(int count) {
    return '共 $count 个任务';
  }

  @override
  String get transcodeEmptyTitle => '添加音频文件后即可开始转码';

  @override
  String get transcodeEmptySubtitle => '这里会显示探测结果、跳过原因和输出路径';

  @override
  String get transcodeOutputFormat => '输出格式';

  @override
  String get transcodePreset => '无损规格';

  @override
  String get transcodeMp3Bitrate => 'MP3 比特率';

  @override
  String get transcodeAllowFormatOnly => '也转换仅需换格式的文件';

  @override
  String get transcodeAllowFormatOnlySubtitle => '同时转换仅需更换容器或格式、无需重新编码音频的曲目。';

  @override
  String get transcodeEnableDither => '启用三角概率密度抖动';

  @override
  String get transcodeEnableDitherSubtitle => '降低位深时减少量化噪声';

  @override
  String get transcodeConcurrency => '并发数';

  @override
  String get transcodeInvalidNumber => '请输入有效数值';

  @override
  String transcodeConcurrencyLabel(Object from, Object to) {
    return '并发数（$from-$to）';
  }

  @override
  String get transcodeKeepOriginal => '保留原文件';

  @override
  String get transcodeReplaceOriginal => '替换原文件';

  @override
  String get transcodeOutputDirectory => '输出到目录';

  @override
  String get transcodeChooseOutputDirectory => '选择输出目录';

  @override
  String get transcodeOutputDirectoryRequired => '请先选择输出目录';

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
  String get transcodeTaskTarget => '目标';

  @override
  String get transcodeTaskOutput => '输出';

  @override
  String get transcodeTaskUnknownOutput => '输出路径待确定';

  @override
  String get transcodeTaskUnknownProbe => '等待探测';

  @override
  String get transcodeStatusProbing => '探测中';

  @override
  String get transcodeStatusReady => '就绪';

  @override
  String get transcodeStatusSkipped => '已跳过';

  @override
  String get transcodeStatusQueued => '排队中';

  @override
  String get transcodeStatusRunning => '处理中';

  @override
  String get transcodeStatusSuccess => '成功';

  @override
  String get transcodeStatusError => '失败';

  @override
  String get transcodeSkipLossyToLossless => '有损输入不能转为无损目标';

  @override
  String get transcodeSkipAlreadyCompliantLossless => '已符合目标无损规格';

  @override
  String get transcodeSkipAlreadyCompliantMp3 => '已符合目标 MP3 采样率和比特率';

  @override
  String get transcodeSkipUnsupportedSourceFormat => '该源格式暂不支持转码';

  @override
  String get transcodeSkipNoOutputDirectory => '当前输出模式必须先选择输出目录';

  @override
  String get transcodeSkipBinaryMissing => '缺少 FFmpeg 二进制文件';

  @override
  String get transcodeOpenDownloadPage => '打开 FFmpeg 下载页面';

  @override
  String get transcodeOpenDownloadPageSuccess => '已打开 FFmpeg 下载页面';

  @override
  String get transcodeOpenDownloadPageFailed => '打开 FFmpeg 下载页面失败';

  @override
  String get transcodeOpenBinaryFolder => '打开 FFmpeg 文件夹';

  @override
  String get transcodeOpenBinaryFolderSuccess => '已打开 FFmpeg 文件夹';

  @override
  String get transcodeOpenBinaryFolderFailed => '打开 FFmpeg 文件夹失败';

  @override
  String get transcodeRefreshBinary => '重新检测';

  @override
  String get transcodeRefreshBinarySuccess => '已检测到 FFmpeg 二进制文件';

  @override
  String get transcodeRefreshBinaryStillMissing => '仍未找到 FFmpeg 二进制文件';

  @override
  String get transcodeShowAll => '显示全部';

  @override
  String get transcodeShowReady => '仅显示就绪';

  @override
  String get transcodeShowSkipped => '仅显示已跳过';

  @override
  String get transcodeShowSuccess => '仅显示成功';

  @override
  String get transcodeShowError => '仅显示失败';

  @override
  String get transcodeSortByName => '按文件名';

  @override
  String get transcodeSortByFormat => '按格式';

  @override
  String get transcodeSortBySampleRate => '按采样率';

  @override
  String get transcodeSortByStatus => '按状态';

  @override
  String get transcodeNoMatchTitle => '没有符合当前筛选的任务';

  @override
  String get transcodeNoMatchSubtitle => '请调整筛选条件后再查看';

  @override
  String get transcodeSettings => '转码设置';
}
