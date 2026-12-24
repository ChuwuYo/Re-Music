# BragiMint 开发计划与待办事项 (TODO)

> *仅保留尚未完成事项，已完成项已清理。序号不代表绝对优先级，按模块分类；具体方案、工具与接口选型在实际开发时按最佳实践调整。*

---

## 一、 代码精简与去重（第二轮）

> 第一轮精简已由 PR #13（`refactor/slim-codebase`）完成，以下为审计后剩余的高收益、低风险瘦身项，建议按优先级分 PR 推进。

### 1. 测试公共支撑抽离（已完成 — PR #14，净减 349 行测试代码，零 `lib/` 改动）
- [x] **建立 `test/support/` 共享 fakes 与 fixtures**：收口重复定义的 `LyricsSource`、`LyricsIoService`、`AudioProvider`、`FfmpegBinaryService`、`Process` / `TranscodeProcessHandle` stubs、转码辅助函数与 PNG/WebP/HTTP 测试夹具。
- [x] **精简大体积测试文件**：22 个测试文件迁移复用 `test/support/`，补齐 `test/transcode_provider_test.dart`（断言 `expectedTool`）、`test/theme_color_selector_test.dart`（原色相值与本地化错误文案）及 `Mp3ArtistTagParser.readStructuredArtists` 优先级单测（测试目录重组与 `step2/3/4` 合并留作后续）。
- **保留红线**：不删除/削弱 `test/file_service_test.dart`、`test/metadata_service_test.dart`、`test/app_configs_test.dart`，以及 Windows 保留名/路径穿越、侧车封面删除穿越保护、SSRF/DNS-rebinding/重定向/字节上限、`both` 模式回滚等核心安全与契约测试。

### 2. 统一 HTTP 源基类与受限重定向抓取（已完成）
- [x] **抽象共享 HTTP 源生命周期与 JSON 解码辅助**：通过 `HttpLyricsSource` / `HttpMetadataSource` 与 `HttpSourceSupport` 收口 9 个歌词源与 3 个 HTTP 元数据源中重复的 `_client` / `_ownsClient` / `_timeout` / `close()` 及状态/JSON 校验逻辑。
- [x] **抽取共享受限 HTTPS 重定向抓取辅助**：统一 `lib/services/lyrics/lyrics_source.dart`（`fetchTrustedText`）、`lib/services/lyrics/amll_ttml_db_source.dart`（`_fetchIndexBytes`）与 `lib/services/metadata/metadata_repository.dart`（`_downloadAndDecodeCoverOnce`）至 `HttpSourceSupport.fetchBoundedHttps`，严格保留 SSRF、DNS-rebinding、`userInfo` 与端口校验。
- [x] **统一 `LyricSourceHttpException` 与 `MetadataSourceHttpException`**：合并为 `SourceHttpException` 并同步更新 `RetryPolicy` / 仓储层异常分类。

### 3. 其余 `lib/` 重复逻辑收口（已完成 — PR #16–#18，`lib/` 净减 173 行）
- [x] **`lib/services/cover_image_service.dart`**：合并 3 处 `switch (mimeType)` getter、重复的 WebP→JPEG 转换块、路径规范化、临时目录清理与 GDI+ 分配空指针检查（刻意跳过 GDI+ `lookupFunction` / `heapAllocZero` 抽象：Dart FFI 要求 `lookupFunction` 使用编译期常量泛型参数，额外包装收益极低）。
- [x] **`lib/providers/lyrics_provider.dart`**：抽取 `startBatchFetch()` 与 `batchTransferLyrics()` 共用的 `_runBatchTask` runner、`_markSkipped` / `_recordItemError` / `_recordTransferSaved` / `_outputFormatFor` 辅助。
- [x] **`lib/services/lyrics/lyric_parser.dart` 与 `lib/services/lyrics/kuwo_lrcx_decryptor.dart`**：合并 TTML span 事件扫描（`_collectTtmlSpanEvents`）、缓存 `_parseTtmlTime` 结果；复用 `LyricParser.normalizeText` / `parseLrcTimestamp` 与 `dart:math` `max`（保留 Kuwo 独有的 `ml`/`kuwo` `_metadataTag` 与行首锚定正则）。
- [x] **`lib/services/mp3_artist_tag_parser.dart` / `lib/services/vorbis_artist_tag_parser.dart` / `lib/services/artist_name_service.dart` / `lib/services/metadata_service.dart`**：共用 sync-safe int 解码、前导 ID3v2 头尾跳过（含严格校验）、`_normalizeId3FrameData` 分支与 `ArtistNameService.buildArtistMap`，并将 `_windowsReserved` `RegExp` 提升为 `static final`。
- [x] **`lib/widgets/metadata/metadata_edit_dialog.dart`**：用 `_CoverDraft` 折叠内嵌封面与侧车封面的重复草稿逻辑。
- [x] **`lib/widgets/metadata/metadata_search_dialog.dart` 与 `lib/widgets/lyrics/lyrics_search_dialog.dart`**：在 `lib/widgets/common/search_split_dialog_shell.dart` 抽取公共 `SearchSplitDialogShell` 弹窗骨架、搜索栏与 5:6 分栏布局（显式透传 `maxWidth` / `maxHeight`）。
- [x] **零散小项收口**：
  - [x] `lib/widgets/home/rename_control_panel.dart`：内联单次使用的 `_FilterMenu` / `_SortMenu` / `_SortOrderButton`。
  - [x] `lib/widgets/common/list_state.dart`：合并 `ListState.empty` / `ListState.noMatch` 分支。
  - [x] `lib/main.dart`：提取亮暗 `ThemeData` 共享构建函数。
  - [x] `lib/constants.dart`：合并/别名化重复的 `appUserAgent` 与 `defaultSortCriteria` 常量（保留语义独立的超时/透明度/边距令牌）。
- [x] **静默磁盘错误日志收口（保留并抽共享 helper）**：在 `ProbeService` 抽取 `appendDiagnosticLog` / `resetDiagnosticLog`，供 `probe_errors.log` 与 `transcode_errors.log` 共用。

> 注：若后续仍希望向更大缩减幅度（如 -50%）推进，需由产品侧明确裁剪哪些功能模块或在线源，否则不破坏功能与测试前提下空间有限。

---

## 二、 代码结构与架构重构

> 以行为不变为前提：先锁定现有测试，再移动或拆层；不删测试、不放宽断言。

### 1. 拆分超长 UI 与状态类
- [ ] **拆分 `lib/widgets/metadata/metadata_search_dialog.dart`（975 → 624 行）**：已完成无状态面板抽离（`lib/widgets/metadata/metadata_search_panes.dart`，461 行：源筛选芯片、候选列表、右侧封面与字段差异预览）；弹窗仍持有搜索/提交状态，后续按需再拆提交控制器。
- [ ] **拆分 `lib/widgets/lyrics/lyrics_editor_dialog.dart`（785 → 617 行）**：已完成无状态工具栏与解码告警横幅抽离（`lib/widgets/lyrics/lyrics_editor_toolbar.dart`，235 行）；编辑/偏移/保存状态尚未抽独立 Controller/ViewModel。
- [ ] **拆分 `lib/providers/lyrics_provider.dart`（1,616 → 924 行）**：已将批量获取、载体互转与单曲持久化编排拆至 `part` 文件 `lib/providers/lyrics_provider_batch.dart`（692 行，净行数 `0`）；后续按需再评估抽独立服务/控制器。
- [ ] **拆分 `lib/providers/audio_provider.dart`（1,371 → 1,033 行）与 `lib/providers/transcode_provider.dart`（876 → 651 行）**：已将文件导入/重命名/协调器同步拆至 `lib/providers/audio_provider_files.dart`（323 行），将转码执行/决策/排序拆至 `lib/providers/transcode_provider_execution.dart`（220 行），并在 `FfmpegBinaryService` 收口 `errorMessage` 与 `normalizeOptionalPath`，统一 `_safeNotifyListeners()` 与 `_runProcessing`/`_runMetadataMutation`（净减 9 行）。因测试子类重写 `updateMetadata`/`saveSidecarCover` 且 `Zone` 可防止 `await` 间隙的并发伪造重入，刻意保留 `Zone` 仅移除 `removeSidecarCover` 死分支；Preferences Store 与纯 UseCase 拆层留作后续。
- [ ] **拆分单体配置模型 `lib/models/app_configs.dart`（575 行）**：`schemaVersion`、`migrateJson` 与 `_parseInt` `isFinite` 防护已落地；领域视图仅在调用方实际需要时再拆出，避免零调用方包装与重复字段。
- [ ] **精简/拆分 `lib/services/file_task_coordinator.dart`**：仅在配合 Provider 拆层真正迁走调用方时按需拆分（不提前叠加零调用方事件流或 `TrackId`）。
- [x] **拆分 `lib/constants.dart`（枚举分离）**：已将全部 25 个领域枚举拆至 `lib/constants/app_enums.dart` 并由 `lib/constants.dart` 统一导入导出。
  - [ ] **后续按需迁移**：UI Design Tokens、平台判断与字符串错误常量随调用方迁移时再拆。
- [ ] **对齐 Flutter 官方架构模式（`Command` + `Result`）**：参考 `.agents/skills/flutter-apply-architecture-best-practices`，在拆分 Provider 时随实际异步流程按需引入（避免无调用方脚手架）。
- [ ] **新代码约束**：新增弹窗/页面按区块拆分，单个 `State` 类超过约 400 行即评估拆分；新增业务编排优先落到 `services/`。

### 2. 评估以现成包替换自研实现
> 准入条件：维护活跃、许可证兼容、行为与现有测试完全等价且不显著增加体积或平台限制；达不到则保留自研。

- [x] **元数据读写 → `dart_taglib`**：暂缓替换（当前为 `0.1.x` 且要求 Dart `>=3.11`，本项目为 `^3.10.8`），待成熟并满足约束后复评（见「四、1」方案 B）。
- [x] **封面 JPEG 压缩 → `image` 包**：保留 Windows GDI+ / FFmpeg 原生实现（纯 Dart 编解码在速度、质量参数与包体积上均有劣势）。
- [x] **重试策略 → `retry` 包**：保留 `lib/services/retry_policy.dart`（需配合 `SourceHttpException` 分类与退避/超时语义，零额外依赖）。
- 歌词解析/格式化、QRC/KRC/LRCX 解密、匹配评分、艺术家拆分属本项目领域格式与算法，保留自研并随上游成熟度复评。

---

## 三、 可靠性、安全与工程质量

> 按 P0 → P1 → P2 逐步推进。

### 1. 可靠性与安全（P0）
- [x] **默认开启 `MetadataRepository` SSRF DNS 校验**：默认构造器即便传入共享 `http.Client` 也默认启用 `InternetAddress.lookup`，仅允许测试通过 `@visibleForTesting skipDnsValidation = true` 关闭；保留代理环境绕过（注：完整连接级 IP 绑定以彻底消除 DNS Rebinding TOCTOU 受限于 `package:http` 抽象，当前维持每跳与每次重试 DNS 复检）。
- [x] **子进程超时与强杀升级**：新增 `lib/services/process_utils.dart` 封装统一的 `terminateProcess` / `terminateProcessCallbacks`（`SIGTERM → gracePeriod → SIGKILL → 等待退出`），已接入 `ProbeService._defaultRunner`、`TranscodeTaskQueue`（无输出与壁钟超时 + 取消升级强杀后再清临时文件与释锁）、`CoverImageService._encodeJpeg`（FFmpeg 异步超时回退）、`SystemFontService.loadFamilies` 与 `FfmpegBinaryService.validateBinary`。
- [x] **`FfmpegBinaryService` 路径解析异步化**：消除 `resolveDetailed` / `resolveFfmpeg` / `matchBinariesInDirectory` 中的 `FileSystemEntity.typeSync` 与无超时 `Process.runSync('where'|'which')`；`TranscodeProvider.refreshBinaryStatus` 异步化并加入代际防竞态，启动加载持久化自定义路径时异步执行可执行性校验。

### 2. 原子 I/O 与服务一致性（P1）
- [ ] **结构化并发与分层 `CancellationToken`（`CancelScope`）**：支持父子级联取消与 `deadline`，贯穿 HTTP 请求、FFmpeg 子进程与 `FileTaskCoordinator` 锁释放。
- [ ] **`FileService.replaceFileAtomically` 真正原子替换**：POSIX 单步 `rename(temp, target)`；Windows 通过 Win32 FFI（或 Native Assets + `ffigen`）调用 `MoveFileExW` 或 `ReplaceFileW`，启动时扫描残留 `.bak` 提供恢复提示。
- [ ] **`LyricsIoService` 双载体 `both` 模式部分失败恢复**：内嵌成功但侧车失败时尽力回滚旧内嵌文本，或在 UI 提供一键重试侧车写入。
- [ ] **`TranscodeTaskQueue` 锁内重算冲突后缀**：避免获取锁前计算输出 `plan` 导致的并发同名冲突或源文件重命名后执行过期计划。
- [ ] **解压炸弹防护与歌词源限长**：抽取公共 `boundedZlibDecode(bytes, maxOutputBytes: 4 * 1024 * 1024)` 替换 `qrc_decryptor.dart`、`krc_decryptor.dart`、`kuwo_lrcx_decryptor.dart` 中的无上限 `zlib.decode`；评估将 `KugouLyricsSource._songSearchUri` 从明文 HTTP 切至 HTTPS，并逐步为各源响应读取加字节上限。
- [ ] **`LyricsIoService._readSidecarText` 大小上限与 GB18030 复用**：读取前校验 `file.length()` 上限；复用 `KuwoLrcxDecryptor._decodeWindowsGb18030` 改善中文老曲库 GBK `.lrc` 兼容性。
- [ ] **边界与防泄漏加固**：
  - `lib/services/lyrics/lyrics_source.dart`：`client.send(...).timeout(...)` 补充迟到响应流取消。
  - `MusicBrainzMetadataSource._throttle`：出队前校验超时预算。
  - `lib/widgets/lyrics/lyrics_editor_dialog.dart`：检查失败时保持只读/提供重试，并为 `_importFromFile` 补齐防重入锁。
  - `lib/widgets/metadata/metadata_edit_dialog.dart`：补充未保存丢弃确认与 `_applyChanges` 防重入锁，封面读取失败时避免覆盖已有侧车封面。
  - `lib/widgets/lyrics/lyrics_search_dialog.dart`：`applyDocumentToItem` 返回 `false` 时给出错误提示。
  - `lib/providers/audio_provider.dart`：`renameAll` 统一「已正确文件」在全成功/部分失败分支的移除规则。
- [ ] **`lib/services/retry_policy.dart` 加入 ±20% 随机抖动（Jitter）**：削弱多源并发扇出时的同步重试波峰。
- [ ] **结构化分级日志**：逐步替换 `CoverImageService`、`MetadataService` 等处的静默 `catch (_)`。

### 3. 表现层性能、无障碍与工程化（P2）
- [ ] **精准状态订阅与高频缓存**：将 `TranscodeSettings`、`TranscodeControlPanel`、`TranscodeItemCard`、`LeftSidebar` 由整块 `context.watch` 逐步改为 `context.select` / `Selector`；`MetadataSearchDialog._visibleCandidates` 改为缓存字段；`BragiMintSnackBar` 监听 `widget.navigation` 随侧边栏实时对齐。
- [ ] **Windows 原生体验与性能打磨**：`SystemFontService.loadFamilies` 评估从 `powershell.exe` 切换为 Registry / DirectWrite FFI；`CoverImageService._encodeGdiplus` 评估改为内存流；`MetadataService.repairFlacLastMetadataBlockFlag` 评估锁内 `RandomAccessFile` 原地写 1 字节。
- [ ] **UI 细节与一致性**：`lib/widgets/common/list_state.dart` 空/无匹配态恢复 `NeverScrollableScrollPhysics`；`selectable_card.dart` 新增显式锁定标志替代从 `onTap == null` 推断；`rename_settings.dart` 最后一项锁定分隔符时 `onTap` 传 `null`；`lib/widgets/settings/theme_color_selector.dart` 移除 3 位长度限制（避免 `1000` 被截断为 `100`）；`metadata_service.dart` 的 `getTagDetails` 避免对结构化多值艺术家再做分隔符拆分。
- [ ] **导航目标状态多消费者安全**：将 `NavigationController.navigateToSettings` 从单消费者 `consumeRequestedSettingsCategory()` 演进为带目标分类的路由状态或事件流；补充「转码控制面板点击『指定路径』→ 跳转到设置页转码分类」的 Widget 联动测试。
- [ ] **桌面端快捷键与无障碍语义**：补充 `Ctrl+Enter` 应用、`Esc` 关闭、`F5` 刷新、候选列表方向键切换，以及纯图标按钮的 `Semantics` 标签。
- [ ] **严格静态分析与现代验证工具**：在 `analysis_options.yaml` 逐步开启 `strict-casts`、`strict-inference`、`strict-raw-types`；评估 Widget Preview 入口与 `package:checks`。
- [ ] **CI、第三方风控与跨平台工程细节**：`ci-windows.yml` 生成 `release_notes.md` 改用 `printf '%s\n'` 避免 commit subject 中的特殊 Markdown 字符破坏格式；后续接入 macOS/Linux CI；在 README 说明 `Re-Music` / `BragiMint` / `package:bragimint` 命名历史；评估 `AppConstants.jooxForwardedForIp` 静态公网 IP 的风控失效降级或可配置开关。

---

## 四、 功能规划

### 1. 扩展标签物理读写升级（无 Rust 路线，待选型）
> 现状：`audiotags` 仅暴露基础字段，无法物理写入扩展标签（注释、作曲人等）；`audio_metadata_reader` 存在 FLAC/OGG 字段映射缺陷（已拦截）。

- [ ] **方案 A：基于已有 FFmpeg 的流拷贝重写**：通过 `-c copy -metadata key=value` 结合 `file_service.dart` 原子替换写回扩展标签，全格式支持且零新依赖。
- [ ] **方案 B：基于 TagLib C++ FFI 绑定（如 `dart_taglib`）**：评估统一替换 `audiotags` + `audio_metadata_reader`（需等 Dart SDK 约束对齐并评估 Windows 产物体积）。

### 2. 专业歌词编辑器进阶
- [ ] 从文本编辑演进为专属时间轴编辑界面：支持 LRC 毫秒级打点、逐字/逐句时间标签高亮。
- [ ] 支持与音频播放器联动试听与实时跟随校轴。

### 3. 自定义歌词翻译源
- [ ] 支持接入外部翻译源（微软翻译、谷歌翻译及各类 AI 翻译），为缺少官方译文的歌词补全翻译。

### 4. 无词曲目 AI 语音转写与初版打轴
- [ ] **基于 ASR 的本地音频转写制词**：针对冷门曲目、独立音乐、Live 录音等生成带时间轴的初版歌词草稿。
  - **插件化推理后端（零主包体积膨胀）**：支持 OpenAI 兼容音频转写 API（与自定义 AI 翻译源复用配置体系）或调用本地离线推理工具/服务。
  - **音频预处理复用现有 FFmpeg**：快速转封装/降采样为识别友好的轻量规格（如 `16kHz` 单声道）。
  - **草稿闭环**：按句级/词级时间戳组装为 `.lrc` / `.ttml` 草稿并载入歌词编辑器人工校对后写回。
