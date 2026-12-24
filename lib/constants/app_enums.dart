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
  lrcapi,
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
  lrcapi,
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
