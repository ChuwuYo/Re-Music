# BragiMint 开发计划与待办事项 (TODO)

> *仅保留尚未完成且有明确收益的事项，已完成项与过度设计项已清理（P0 可靠性与安全修复见 PR #23，AMLL 国内镜像与 LrcApi 见 PR #24，第一阶段 Bug 修复与细节完善已完成）。产品原则：仅接入免 API Key / Token 且中国大陆可用的音源。*

---

## 一、 功能规划

### 1. 扩展标签物理读写升级（无 Rust 路线，待选型）
> 现状：`audiotags` 仅暴露基础字段，无法物理写入扩展标签（注释、作曲人等）；`audio_metadata_reader` 存在 FLAC/OGG 字段映射缺陷（已拦截）。

- [ ] **方案 A：基于已有 FFmpeg 的流拷贝重写**：通过 `-c copy -metadata key=value` 结合 `file_service.dart` 原子替换写回扩展标签，全格式支持且零新依赖。
- [ ] **方案 B：基于 TagLib C++ FFI 绑定（如 `dart_taglib`）**：待其成熟且与本项目 Dart SDK 约束对齐后再评估统一替换 `audiotags` + `audio_metadata_reader` 并核对 Windows 产物体积。

### 2. 专业歌词编辑器进阶（远期）
- [ ] 从文本编辑演进为专属时间轴编辑界面：支持 LRC 毫秒级打点、逐字/逐句时间标签高亮，并与音频试听联动校轴。
