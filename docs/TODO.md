# BragiMint 开发计划与待办事项 (TODO)

> *仅保留尚未完成且有明确收益的事项，已完成项与过度设计项已清理（P0 可靠性与安全修复见 PR #23，AMLL 国内镜像与 LrcApi 已接入）。产品原则：仅接入免 API Key / Token 且中国大陆可用的音源。*

---

## 一、 Bug 修复与细节完善

- [ ] **`LyricsIoService` 双载体 `both` 模式部分失败回滚**：内嵌成功但侧车替换失败时尽力回滚旧内嵌文本，避免双载体不一致。
- [ ] **`LyricsIoService._readSidecarText` 大小上限与 GB18030 复用**：读取前校验 `file.length()` 上限；复用 `KuwoLrcxDecryptor._decodeWindowsGb18030` 改善中文老曲库 GBK `.lrc` 兼容性。
- [ ] **解压上限与酷狗搜索 HTTPS 验证**：抽取公共 `boundedZlibDecode(bytes, maxOutputBytes: 4 * 1024 * 1024)` 替换 `qrc_decryptor.dart`、`krc_decryptor.dart`、`kuwo_lrcx_decryptor.dart` 中的无上限 `zlib.decode`；验证 `KugouLyricsSource._songSearchUri` 是否可直接切至 HTTPS。
- [ ] **边界与已知小 Bug 修复**：
  - `lib/services/http_source_support.dart`：`client.send(...).timeout(...)` 超时后挂接取消迟到响应流，避免底层连接泄漏。
  - `lib/services/metadata_service.dart`：`getTagDetails` 对已有结构化多值艺术家避免再按分隔符二次拆分（防止含 `/`、`&` 等符号的艺人名被误拆）。
  - `lib/widgets/lyrics/lyrics_editor_dialog.dart`：检查/读取失败时保持只读并提供重试，避免盲写覆盖原歌词；为 `_importFromFile` 补齐防重入锁。
  - `lib/widgets/metadata/metadata_edit_dialog.dart`：补充未保存丢弃确认；在 `_confirmSharedSidecarMutation` 弹窗前加锁防重入。
  - `lib/widgets/lyrics/lyrics_search_dialog.dart`：`applyDocumentToItem` 返回 `false` 时给出错误提示，不再静默返回。
  - `lib/widgets/settings/rename_settings.dart`：最后一项锁定分隔符时传 `onTap: null`，触发 `SelectableCard` 既有锁定样式。
  - `lib/providers/audio_provider_files.dart`：`renameAll` 统一「已正确文件」在全成功与部分失败分支的移除规则。
  - `lib/services/transcode_task_queue.dart`：`replaceOriginal` 跨格式输出（`finalOutputPath != inputPath`）在获取文件锁后也应重检目标文件是否存在并重算冲突后缀，避免覆盖等锁期间新建的同名目标文件。
- [ ] **转码控制栏按需刷新**：将 `TranscodeControlPanel` 由整块 `context.watch` 改为 `context.select`，避免转码进度高频更新时控制栏全量重建。

---

## 二、 功能规划

### 1. 扩展标签物理读写升级（无 Rust 路线，待选型）
> 现状：`audiotags` 仅暴露基础字段，无法物理写入扩展标签（注释、作曲人等）；`audio_metadata_reader` 存在 FLAC/OGG 字段映射缺陷（已拦截）。

- [ ] **方案 A：基于已有 FFmpeg 的流拷贝重写**：通过 `-c copy -metadata key=value` 结合 `file_service.dart` 原子替换写回扩展标签，全格式支持且零新依赖。
- [ ] **方案 B：基于 TagLib C++ FFI 绑定（如 `dart_taglib`）**：待其成熟且与本项目 Dart SDK 约束对齐后再评估统一替换 `audiotags` + `audio_metadata_reader` 并核对 Windows 产物体积。

### 2. 专业歌词编辑器进阶（远期）
- [ ] 从文本编辑演进为专属时间轴编辑界面：支持 LRC 毫秒级打点、逐字/逐句时间标签高亮，并与音频试听联动校轴。
