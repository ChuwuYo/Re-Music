# BragiMint 开发计划与待办事项 (TODO)

> *仅保留尚未完成且有明确收益的事项，已完成项与过度设计项已清理（P0 可靠性与安全修复见 PR #23，AMLL 国内镜像与 LrcApi 已接入）。序号不代表绝对优先级，按模块分类；产品原则：仅接入免 API Key / Token 且中国大陆可用的音源。*

---

## 一、 可靠性、安全与 Bug 修复（P1）

- [ ] **`FileService.replaceFileAtomically` 真正原子替换**：POSIX 单步 `rename(temp, target)`；Windows 直接通过 `dart:ffi` 调用 `MoveFileExW` 或 `ReplaceFileW`，启动时扫描残留 `.bak` 提供清理/恢复提示。
- [ ] **`LyricsIoService` 双载体 `both` 模式部分失败恢复**：内嵌成功但侧车替换失败时尽力回滚旧内嵌文本，或在 UI 提供一键重试侧车写入。
- [ ] **解压炸弹防护与歌词源限长**：抽取公共 `boundedZlibDecode(bytes, maxOutputBytes: 4 * 1024 * 1024)` 替换 `qrc_decryptor.dart`、`krc_decryptor.dart`、`kuwo_lrcx_decryptor.dart` 中的无上限 `zlib.decode`；评估将 `KugouLyricsSource._songSearchUri` 从明文 HTTP 切至 HTTPS，并逐步为各源响应读取加字节上限。
- [ ] **`LyricsIoService._readSidecarText` 大小上限与 GB18030 复用**：读取前校验 `file.length()` 上限；复用 `KuwoLrcxDecryptor._decodeWindowsGb18030` 改善中文老曲库 GBK `.lrc` 兼容性。
- [ ] **边界与已知小 Bug 修复**：
  - `lib/services/http_source_support.dart`：`client.send(...).timeout(...)` 超时后挂接取消迟到响应流，避免底层连接泄漏。
  - `lib/services/metadata_service.dart`：`getTagDetails` 对已有结构化多值艺术家避免再按分隔符二次拆分（防止含 `/`、`&` 等符号的艺人名被误拆）。
  - `lib/widgets/lyrics/lyrics_editor_dialog.dart`：检查/读取失败时保持只读并提供重试，避免盲写覆盖原歌词；为 `_importFromFile` 补齐防重入锁。
  - `lib/widgets/metadata/metadata_edit_dialog.dart`：补充未保存丢弃确认；在 `_confirmSharedSidecarMutation` 弹窗前加锁防重入。
  - `lib/widgets/lyrics/lyrics_search_dialog.dart`：`applyDocumentToItem` 返回 `false` 时给出错误提示，不再静默返回。
  - `lib/widgets/settings/rename_settings.dart`：最后一项锁定分隔符时传 `onTap: null`，触发 `SelectableCard` 既有锁定样式。
  - `lib/providers/audio_provider_files.dart`：`renameAll` 统一「已正确文件」在全成功与部分失败分支的移除规则。

---

## 二、 体验与工程打磨（P2）

- [ ] **高频 UI 刷新与悬浮提示对齐**：将 `TranscodeControlPanel` 由整块 `context.watch` 改为 `context.select`（避免转码进度高频刷新导致控制面板全量重建）；`BragiMintSnackBar` 监听 `NavigationController`，在侧边栏展开/收起时实时更新左偏移。
- [ ] **桌面端快捷键与无障碍语义**：补充 `Ctrl+Enter` 应用、`Esc` 关闭、`F5` 刷新、候选列表方向键切换，以及纯图标按钮的 `Semantics` 标签。
- [ ] **严格静态分析**：在 `analysis_options.yaml` 逐步开启 `strict-casts`、`strict-inference`、`strict-raw-types`。

---

## 三、 功能规划

### 1. 扩展标签物理读写升级（无 Rust 路线，待选型）
> 现状：`audiotags` 仅暴露基础字段，无法物理写入扩展标签（注释、作曲人等）；`audio_metadata_reader` 存在 FLAC/OGG 字段映射缺陷（已拦截）。

- [ ] **方案 A：基于已有 FFmpeg 的流拷贝重写**：通过 `-c copy -metadata key=value` 结合 `file_service.dart` 原子替换写回扩展标签，全格式支持且零新依赖。
- [ ] **方案 B：基于 TagLib C++ FFI 绑定（如 `dart_taglib`）**：待其成熟且与本项目 Dart SDK 约束对齐后再评估统一替换 `audiotags` + `audio_metadata_reader` 并核对 Windows 产物体积。

### 2. 专业歌词编辑器进阶
- [ ] 从文本编辑演进为专属时间轴编辑界面：支持 LRC 毫秒级打点、逐字/逐句时间标签高亮。
- [ ] 支持与音频播放器联动试听与实时跟随校轴。

### 3. 免 Key 歌词翻译补全
- [ ] 仅评估免 API Key / Token 的公共翻译途径，为缺少官方译文的歌词补全翻译（不引入需用户自备 API Key 的翻译服务）。

### 4. 无词曲目本地离线语音转写与初版打轴
- [ ] **基于本地离线 ASR 的音频转写制词**：针对冷门曲目、独立音乐、Live 录音等生成带时间轴的初版歌词草稿（不引入需 API Key 的云端转写 API）。
  - **外置本地离线推理（零主包体积膨胀）**：调用用户本机离线推理工具/服务。
  - **音频预处理复用现有 FFmpeg**：快速转封装/降采样为识别友好的轻量规格（如 `16kHz` 单声道）。
  - **草稿闭环**：按句级/词级时间戳组装为 `.lrc` / `.ttml` 草稿并载入歌词编辑器人工校对后写回。
