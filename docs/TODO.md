# BragiMint 开发计划与待办事项 (TODO)

> *序号并不代表优先级，按模块分类规划；下文列出的具体方案、设置分类与数据源均为示例，实际开发时随情况判断并采用最佳实践。*

---

## 一、 音频元数据 (Metadata) 读写与管理

### 1. 扩展标签物理读写升级（无 Rust 路线，待定选型）
> 现状：`audiotags` 仅暴露基础字段，无法物理写入扩展标签（如注释、作曲人等）；`audio_metadata_reader` 也存在 FLAC/OGG 标签字段映射缺陷（已加防线拦截）。未来可在以下两条无 Rust 路线中选型替换或补充：

- [ ] **方案 A：基于已有 FFmpeg 的流拷贝重写**
  - 利用项目现有的 `ffmpeg` 环境通过 `-c copy -metadata key=value` 结合 `file_service.dart` 的原子替换写回扩展标签，支持全格式且无需新增三方库。
- [ ] **方案 B：基于 TagLib C++ FFI 绑定（如 `dart_taglib`）**
  - 评估以 `dart_taglib` 统一替换 `audiotags` + `audio_metadata_reader`，一次性解决扩展标签读写、三方解析 Bug 与多格式读取一致性问题（需评估 Windows 打包产物体积）。

### 2. 单曲在线元数据匹配与封面管理
- [x] **单曲在线匹配元数据弹窗**：
  - 入口直接放在首页文件列表卡片右侧（与「编辑标签」并列，不在编辑弹窗内再叠加二级弹窗）。
  - 复用歌词手动搜索弹窗的分栏结构（关键词搜索 + 左侧候选列表 + 右侧结果预览），保持操作习惯统一。
  - 首期聚焦核心字段，只匹配并写回**标题**、**默认艺术家名（曲目艺术家）**与**专辑**，兼顾准确率与各平台字段差异；同时可按需拉取并预览对应封面，支持勾选一并写入标签。
  - 数据源复用网易云、QQ 音乐、酷狗音乐与酷我音乐检索链路，并补充**纯元数据与高清封面源**：iTunes Search API、Deezer Public API 与 MusicBrainz / Cover Art Archive（均免 Key、不含歌词，专门服务元数据与封面检索）。
- [x] **单曲封面管理（编辑标签内平滑双 Tab）**：在「编辑标签」弹窗内提供 `基本标签` / `封面` 平滑过渡切换，支持预览封面元信息（格式、分辨率、体积），以及单曲封面**更换、导出、快速压缩（重编码 JPEG + 限制最大边长，零新依赖）与移除**，与标签字段统一保存写回；压缩默认参数持久化并在「标签与重命名」设置页可配。
- [x] **扩充官方免登录元数据与封面源（咪咕音乐、千千音乐、JOOX）**：直连各平台官方公开检索接口，统一通过 `MetadataSourceDescriptor.lyricBacked` 与 `LyricBackedMetadataSource` 复用对应歌词源的检索与封面提取链路，一次实现同时服务元数据、封面与歌词；在在线匹配弹窗的就近来源筛选中作为按需勾选的补充源接入（汽水音乐因 2026-11 起检索强依赖客户端原生安全 SDK 签名，故以实测直连可用的千千音乐替代）。

### 3. 设置分类与入口对齐（随上述功能一并调整）
- [x] **设置页分类理顺**：
  - 将跨页面生效的「单文件 / 扫描目录添加方式（追加 / 替换）」以及语言切换等全局项抽入新增的 **「通用」** 分类，并统一应用到首页、转码与歌词三页（不再挂在“重命名设置”下）。
  - 将原「重命名设置」升级更名为 **「标签与重命名」**，承接多艺术家分隔/上限规则与封面快速压缩默认参数等持久化设置。
- [x] **就近交互原则**：单曲在线匹配元数据弹窗内就近提供轻量来源筛选（默认开启网易云、QQ、酷狗、iTunes、MusicBrainz；酷我、咪咕、千千、JOOX、Deezer 按需勾选），不把临时筛选开关堆进设置页。

---

## 二、 专业歌词系统 (Lyrics)

### 1. 独立专业歌词编辑器
- [x] 提供离线本地歌词查看与内联编辑弹窗，支持直接修改内嵌/外挂歌词、切换导出格式写回与乱码编码告警。
- [x] 支持歌词时间轴整体提前/延后微调偏移量（Offset，同步支持逐字 LRC 与 TTML）。
- [x] 支持从本地 `.lrc` / `.ttml` 文件导入并内嵌写回，以及批量内嵌 ↔ 外挂歌词互转/提取。
- [ ] 从常规文本编辑演进为专属时间轴编辑界面：支持 LRC 时间轴毫秒级打点、逐字/逐句时间标签高亮。
- [ ] 支持与音频播放器联动试听与实时跟随校轴。

### 2. 自定义歌词翻译源
- [ ] 支持接入外部翻译源（如微软翻译、谷歌翻译及各类 AI 翻译），为缺少官方译文的歌词补全翻译。

### 3. 多源架构升级与补充歌词源接入
- [x] **接入酷我音乐歌词源（Kuwo）**：实现免登录歌曲检索与 `LRCX` 逐字 / 行级歌词解密解析（已同步更新设置页及 README 的第三方平台说明），与 **「源注册表收口（`LyricSourceRegistry`）及单源可用性诊断」** 一并完成。
- [x] **扩充官方免登录歌词源（咪咕音乐、千千音乐、JOOX）**：直连官方公开检索与歌词接口，解析咪咕、千千（含请求签名）及 JOOX（JSONP + Base64 与可选译文、兼容区域请求头与静默降级）的 `.lrc` 歌词，统一通过 `LyricSourceRegistry` 收口并标明 `defaultEnabled` 分层与单源可用性健康检查。

### 4. 无词曲目 AI 语音转写与初版打轴
- [ ] **基于 ASR 的本地音频转写制词**：针对在线平台检索不到歌词的冷门曲目、独立音乐、Live 录音或同人/有声内容，支持通过语音识别模型（如 Whisper 系列）直接从本地音频生成带时间轴的初版歌词草稿：
  - **插件化推理后端（零主包体积膨胀）**：延续外部工具按需接入的轻量策略，支持配置远端兼容接口（如 OpenAI 兼容的音频转写 API，与自定义 AI 翻译源复用配置体系）或调用本地离线推理工具/服务，不在安装包内捆绑重型模型权重。
  - **音频预处理复用现有 FFmpeg**：转写前可复用项目已有的 `ffmpeg` 能力，将高码率无损或多格式音频快速转封装/降采样为识别友好的轻量规格（如 `16kHz` 单声道音频），降低接口传输体积并保证全格式兼容。
  - **生成草稿与歌词编辑器闭环**：利用模型返回的句级（Segment）或词级（Word-level）时间戳直接组装为逐行 / 逐字 `.lrc`（或 `.ttml`）草稿，完成后直接载入内置专业歌词编辑器供人工校字与校轴微调，确认后再写回内嵌标签或外挂文件，避免未校验结果直接污染原文件。

---

## 三、 音频转码 (Transcode)

### 1. 规格转换与环境检查
- [x] 音频规格降采样与格式转换：基于原生 `ffprobe` / `ffmpeg` 进程驱动，支持 `FLAC` / `WAV` / `ALAC (.m4a)` / `MP3` 输出、无损预设（`48kHz/24bit`、`44.1kHz/24bit`、`44.1kHz/16bit`）与 MP3 固定码率档位（`128/192/256/320 kbps`）、自动跳过已达标与有损转无损文件、可选三角抖动、保留元数据与封面（`WAV` 输出除外）、并发队列与多种输出路径策略。
- [x] 缺少 FFmpeg 时在转码面板提供自动探测、下载引导、打开存放目录及“刷新检查”重检按钮。

### 2. 自定义 FFmpeg / FFprobe 路径
- [x] **允许用户手动指定 FFmpeg 与 FFprobe 的位置**（完整实现，而非仅改一个输入框）：
  - **配置与持久化**：在 `AppConfigs` 新增 `ffmpegPath` / `ffprobePath`（可空，空表示自动查找），按 AGENTS.md 流程补齐字段、安全解析（`_parseFoo`）、`defaults()` / `fromJson` / `toJson` / `==` / `hashCode`、`main.dart` 的 `applySettings` 与 `currentConfigsSnapshot()`，并在 `test/app_configs_test.dart` 补测试。
  - **解析优先级**：`FfmpegBinaryService.resolve()` 改为「用户指定路径 > 程序同级与 `tools/ffmpeg/windows/` > `%LOCALAPPDATA%` > 系统 `PATH`」；用户指定的路径无效时明确报错，不静默回退，避免用错版本。同时覆盖仅需 `ffmpeg` 的封面转换回退 `resolveFfmpeg()`。
  - **选择方式**：既可分别选择 `ffmpeg` 与 `ffprobe` 可执行文件，也可选择所在文件夹后自动匹配同目录下的两个文件；提供“恢复自动检测”。
  - **校验**：保存前检查文件存在且可执行，并运行 `-version` 验证确为 FFmpeg / FFprobe（超时与失败给出本地化提示）；路径变更后立即重新检测并刷新转码页红框与按钮状态。
  - **入口**：在「设置 → 转码设置」新增路径配置项（显示当前生效路径与来源：自定义 / 内置目录 / 系统 PATH），转码页缺失提示中也提供“指定路径”快捷入口；文件选择等 I/O 放在 provider / service 层，UI 层只做展示。
  - **跨平台就绪**：可执行文件名不再写死 `.exe`，按平台取名；下载页与打开文件夹入口按平台分支，为日后支持非 Windows 桌面端做准备。
  - **文案与测试**：补齐 `app_en.arb` / `app_zh.arb` 并执行 `flutter gen-l10n`；为解析优先级、无效路径、恢复自动检测与持久化补充单元与组件测试；完成后更新 README 的 FFmpeg 说明。

---

## 四、 外观与个性化 (Appearance)

### 1. 自定义界面字体
- [x] **外观设置允许自定义字体（系统已安装字体）**：在「外观」设置分类中支持枚举并选择当前系统已安装的字体（保留默认内置字体及回退机制），并将选择持久化至 `AppConfigs`。

---

## 五、 代码结构与重构 (Refactoring)

> 以行为不变为前提：先补齐/锁定现有测试，再移动代码；拆分过程中不删测试、不放宽断言。

### 1. 拆分超长 UI 与状态类

- [ ] **拆分 `lib/widgets/metadata/metadata_search_dialog.dart`（单文件约 1,100 行）**：当前由单个 `State` 类同时承担候选列表、字段勾选、封面加载与保存提交，任何一处调整都要通读全文件。按职责拆为候选面板、字段表单、封面预览与提交控制器等子组件，弹窗本身只保留装配与生命周期管理。
- [ ] **拆分 `lib/widgets/lyrics/lyrics_editor_dialog.dart`（约 30 KB）**：抽取独立 Controller/ViewModel 承载编辑与预览逻辑，UI 保持无状态子组件装配。
- [ ] **拆分 `lib/providers/lyrics_provider.dart`（约 1,680 行、40+ 方法）**：批量抓取、单曲预览/保存、本地歌词状态混在同一 provider 中。优先将批量任务编排与本地 IO 状态抽为独立服务/控制器，provider 只保留对外状态与命令入口，避免后续新增源或流程继续堆叠。
- [ ] **拆分 `lib/providers/audio_provider.dart` 与 `lib/providers/transcode_provider.dart`**：与 `lyrics_provider.dart` 一致，按 Preferences Store + 纯任务编排 UseCase + 薄 ViewModel 拆层；用内部 `_writeMetadataUnlocked()` + 重入计数替代 `Zone` 可重入标志；统一使用 `_safeNotifyListeners()` 与 `_finishBusy()` 刷出挂起协调器事件。
- [ ] **拆分单体配置模型 `lib/models/app_configs.dart`**：按领域拆为 `NamingConfig`、`MetadataConfig`、`TranscodeConfig`、`LyricsConfig`、`UiConfig`，评估引入 `freezed` + `json_serializable`（保留安全解析）并增加 `schemaVersion` 迁移管线。
- [ ] **拆分 `lib/services/file_task_coordinator.dart`**：将当前职责解耦为纯 `FileLockManager`、强类型 `Stream<WorkspaceEvent>` 事件总线与 `SharedWorkspacePreferences`；并为音频条目引入内存期唯一 `TrackId` 替代可变 `filePath` 作为跨页追踪主键。
- [ ] **拆分 `lib/constants.dart`**：分离 UI Design Tokens、平台判断与各领域业务常量；对外错误状态尽量直接传递强类型枚举而非字符串常量。
- [ ] **新代码约束**：新增弹窗/页面时按区块拆分子组件，单个 `State` 类超过约 400 行即评估拆分；新增业务编排优先落到 `services/`，不在 provider 中继续追加独立流程。
- [ ] **对齐 Flutter 官方架构模式（`Command` + `Result`）**：参考 `docs.flutter.dev/app-architecture` 与 `.agents/skills/flutter-apply-architecture-best-practices`，抽象轻量化 `Command0` / `Command1` 封装异步状态机（消除散落的 `_isBusy` / `_isValidatingBinary` 手写锁），并在 `lib/core/result.dart` 统一 `sealed class Result<T, E>` 跨越 Service → Repository → ViewModel。

### 2. 评估以现成包替换自研实现

> 准入条件：候选包维护活跃、许可证兼容，且行为与现有测试完全等价、不增加可感知的产物体积或平台限制；达不到「完美符合」就保留自研，不为替换而替换。

- [x] **手写 MD5（`lib/services/lyrics/md5_digest.dart`，约 150 行）→ `package:crypto`**：官方包标准实现，与现用途完全等价，优先处理。
- [ ] **元数据读写 → `dart_taglib`（交叉引用「一、1」方案 B）**：该包现为 0.1.x 且要求 Dart ≥3.11（本项目为 `^3.10.8`），等其成熟并满足 SDK 约束后再评估替换 `audiotags` + `audio_metadata_reader` 及手写 MP3/Vorbis 解析器。
- [ ] **封面 JPEG 压缩 → 评估 `image` 包**：纯 Dart 编解码成熟，但与当前 GDI+ 原生编码在速度、质量参数和体积上有差异，大概率保留原生实现，评估留结论即可。
- [ ] **重试策略 → 评估 `retry` 包**：需核对现有分类/抖动/超时语义能否等价表达，不能等价则保留 `retry_policy.dart`。
- 歌词解析/格式化、QRC/KRC/LRCX 解密、匹配评分、艺术家拆分：均为本项目领域格式与算法，pub.dev 现有包（`lrc_parser` 0.0.1、`lyric_xx` 仅 LRC、`flutter_lyric` 面向播放 UI）覆盖不了 TTML 逐字/背景声部、增强 LRC、多轨合并与导出矩阵，保留自研，随上游成熟度后续复评。

---

## 六、 可靠性、安全与工程质量 (Reliability, UX & Engineering)

> 以下条目来源于全局架构审查，与近期单点功能开发解耦，按 P0 → P1 → P2 逐步推进。

### 1. 可靠性与安全（P0）
- [ ] **默认开启 `MetadataRepository` SSRF DNS 校验**：默认构造器在传入共享 `http.Client` 时应始终启用 `InternetAddress.lookup`，仅允许测试通过显式具名参数（如 `skipDnsValidation = true`）关闭；同步评估代理场景（环境变量代理绕过）与 DNS Rebinding TOCTOU 防护。
- [ ] **子进程超时与强杀升级**：为 `ProbeService._defaultRunner`、`TranscodeTaskQueue` 与 `CoverImageService._encodeJpeg`（FFmpeg 回退）增加壁钟/无输出超时，并封装统一的 `terminateProcess`（SIGTERM → 等待 2–3 秒 → SIGKILL → 等待退出后再释放文件锁与清理临时文件）；同步加固 `SystemFontService.loadFamilies` 超时后的 `SIGKILL` 与 `exitCode`/`stdout`/`stderr` `.ignore()`。
- [ ] **`FfmpegBinaryService` 路径解析异步化**：消除 `refreshBinaryStatus()` 同步链路上的 `FileSystemEntity.typeSync` 与无超时 `Process.runSync('where'|'which')`，避免网络盘或杀软扫描阻塞 Flutter UI 线程；持久化自定义路径启动加载后补充异步可执行性校验。
- [x] **并发重命名后事件与索引一致性**：修复 `LyricsProvider._processSingleItem` / `_transferSingleItem` 在 `await` 后使用旧 `filePath` 查找 `_indexOfPath` 的问题（改为 `_resolveTrackedPath`）；补齐 `AudioProvider` 在 `addFiles` / `renameAll` / `pickAndScanDirectory` `finally` 块中的 `_flushPendingCoordinatorEvents()`，并将 `_ingestPaths` 等路径统一改为 `_safeNotifyListeners()`。

### 2. 原子 I/O 与服务一致性（P1）
- [ ] **结构化并发与分层 `CancellationToken`（`CancelScope`）**：支持父子级联取消与截止时间（`deadline`），同步贯穿 HTTP 请求、FFmpeg 子进程（`SIGTERM → SIGKILL`）与 `FileTaskCoordinator` 锁释放。
- [ ] **`FileService.replaceFileAtomically` 真正原子替换**：POSIX 平台单步 `rename(temp, target)`；Windows 平台通过 Win32 FFI（或 Dart Native Assets + `ffigen`）调用 `MoveFileExW`（`MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH`）或 `ReplaceFileW`，并在启动时扫描残留 `.bak` 提供恢复提示。
- [ ] **`LyricsIoService` 双载体 `both` 模式部分失败恢复**：写入内嵌标签成功但侧车文件替换失败时，尽力回滚旧内嵌文本或在 UI 提供一键重试侧车写入。
- [ ] **`TranscodeTaskQueue` 锁内重算冲突后缀**：避免在获取文件锁之前计算输出 `plan` 导致的并发同名文件冲突（含等待锁期间源文件被重命名导致执行过期计划）。
- [ ] **解压炸弹防护与歌词源限长**：抽取公共 `boundedZlibDecode(bytes, maxOutputBytes: 4 * 1024 * 1024)` 替换 `qrc_decryptor.dart`、`krc_decryptor.dart`、`kuwo_lrcx_decryptor.dart` 中的无上限 `zlib.decode`；评估将 `KugouLyricsSource._songSearchUri` 从明文 HTTP 切至 HTTPS，并逐步为各歌词/元数据源的响应读取加字节上限。
- [ ] **`LyricsIoService._readSidecarText` 大小上限与 GB18030 复用**：读取前校验 `file.length()` 上限；复用 `KuwoLrcxDecryptor._decodeWindowsGb18030` 改善中文老曲库 GBK `.lrc` 兼容性。
- [ ] **边界与防泄漏加固**：为 `lyrics_source.dart` 的 `client.send(...).timeout(...)` 补充迟到响应流取消；`MusicBrainzMetadataSource._throttle` 出队前校验超时预算；`lyrics_editor_dialog.dart` 检查失败时保持只读/提供重试，并为 `_importFromFile` 补齐防重入锁；`metadata_edit_dialog.dart` 补充未保存丢弃确认与 `_applyChanges` 防重入锁、封面读取失败时避免覆盖已有侧车封面；`lyrics_search_dialog.dart` 的 `applyDocumentToItem` 返回 `false` 时给出错误提示；`audio_provider.dart` 的 `renameAll` 统一「已正确文件」在全成功/部分失败分支的移除规则。
- [ ] **`RetryPolicy` 加入 ±20% 随机抖动（Jitter）**：削弱多源并发扇出时的同步重试波峰。
- [ ] **结构化分级日志**：逐步替换 `CoverImageService`、`MetadataService` 等处的静默 `catch (_)`，便于定位 GDI+/WebP/解析异常。

### 3. 表现层性能、无障碍与工程化（P2）
- [ ] **精准状态订阅与高频缓存**：将 `TranscodeSettings`、`TranscodeControlPanel`、`TranscodeItemCard`、`LeftSidebar` 等由整块 `context.watch` 逐步改为 `context.select` 或 `Selector`（高频进度可独立 `ValueNotifier`）；`MetadataSearchDialog._visibleCandidates` 改为缓存字段避免单次 `build()` 重复拷贝排序；`BragiMintSnackBar` 监听 `widget.navigation` 随侧边栏展开/收起实时对齐。
- [ ] **Windows 原生体验与性能打磨**：`SystemFontService.loadFamilies` 评估从 `powershell.exe` 切换为 Windows Registry / DirectWrite FFI 枚举；`CoverImageService._encodeGdiplus` 评估改为内存流减少临时文件与 GDI+ 反复启停；`MetadataService.repairFlacLastMetadataBlockFlag` 评估在文件锁内用 `RandomAccessFile` 原地写 1 字节避免大文件整份拷贝（并注明 `audiotags` 单字符串 API 会扁平化多值艺术家的限制）。
- [ ] **UI 细节与一致性**：`list_state.dart` 空/无匹配态恢复 `NeverScrollableScrollPhysics`；`selectable_card.dart` 新增显式锁定标志替代从 `onTap == null` 推断；`rename_settings.dart` 最后一项锁定分隔符时 `onTap` 传 `null`；`theme_color_selector.dart` 移除 3 位长度限制（避免 `1000` 被截断为 `100`）；`metadata_service.dart` 的 `getTagDetails` 避免对结构化多值艺术家再做分隔符拆分。
- [ ] **导航目标状态多消费者安全**：将 `NavigationController.navigateToSettings` 从单消费者 `consumeRequestedSettingsCategory()` 演进为带目标分类的路由状态或独立事件流；并补充「转码控制面板点击『指定路径』→ 跳转到设置页转码分类」的 Widget 联动测试。
- [ ] **桌面端快捷键与无障碍语义**：补充 `Ctrl+Enter` 应用、`Esc` 关闭、`F5` 刷新、候选列表方向键切换，以及纯图标按钮的 `Semantics` 标签。
- [ ] **严格静态分析与现代验证工具**：在 `analysis_options.yaml` 逐步开启 `strict-casts`、`strict-inference` 与 `strict-raw-types`；评估为复杂弹窗补充 Widget Preview 入口（参考 `flutter-add-widget-preview`）；评估 `package:checks` 语义化断言。
- [ ] **测试目录与断言加固**：拆分平铺在 `test/` 根目录的测试文件（`models/`、`services/`、`providers/`、`widgets/`），将 `step2/3/4_ux_fixes_test.dart` 归并到对应功能测试；加固 `test/transcode_provider_test.dart`（断言 `expectedTool`）、`test/theme_color_selector_test.dart`（精确断言原色相值与本地化错误文案），并为 `Mp3ArtistTagParser.readStructuredArtists` 优先级补充单测。
- [ ] **CI、第三方风控与跨平台工程细节**：（已完成：`.github/workflows/reuse_ffmpeg.yml` 补齐 `--paginate`）`ci-windows.yml` 的 `publish-rolling` 生成 `release_notes.md` 时改用 `printf '%s\n'` 避免 commit subject 中的特殊 Markdown 字符破坏格式；后续接入 macOS/Linux CI 以验证非 Windows 分支；在 README 显著说明 `Re-Music` / `BragiMint` / `package:bragimint` 的命名历史；评估 `AppConstants.jooxForwardedForIp` 静态公网 IP 的风控失效降级或可配置开关。
