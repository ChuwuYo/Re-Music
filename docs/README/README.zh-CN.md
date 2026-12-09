# BragiMint

<p align="center">
  <img src="../../assets/images/Logos/1024.png" width="128" alt="BragiMint Logo">
</p>

<p align="center">
  <b>一款适用于 Windows 桌面的音频文件管理工具，集批量重命名、标签与封面管理、在线元数据/歌词匹配及音频转码于一体</b>
</p>

<p align="center">
  <a href="../../README.md">English</a> | <b>简体中文</b>
</p>

---

## 项目简介

**BragiMint** 是一款基于 Flutter 的 Windows 桌面端音频文件管理工具，围绕本地曲库整理场景提供基于元数据的批量重命名、单曲标签与内嵌封面管理、按需单曲在线元数据匹配、多源歌词匹配与离线编辑（支持逐字与翻译排版），以及基于 FFmpeg 的音频降采样与格式转码。

## 界面预览

<p align="center">
  <img src="../../assets/images/previews/preview01.png" width="100%" alt="Preview 01">
</p>
<p align="center">
  <img src="../../assets/images/previews/preview02.png" width="100%" alt="Preview 02">
</p>

## 主要功能

*   **批量重命名**: 基于音频元数据与自定义模板（`{artist}`、`{albumArtist}`、`{title}`、`{album}`、`{track}`、`{index}`）生成新文件名，支持多艺术家拆分规则、首选连接符与上限控制
*   **音乐标签与封面管理**: 支持单曲标签物理写回（区分曲目艺术家与专辑艺术家、专辑、音轨/光盘编号、年份、流派与 BPM）、单曲内嵌封面管理（更换、导出、快速 JPEG 压缩与移除），以及单曲手动在线匹配元数据与封面（支持网易云、QQ、酷狗、酷我、iTunes、Deezer、MusicBrainz / Cover Art Archive 及可选按需勾选的 GD 音乐台）
*   **歌词匹配与编辑**: 集成网易云音乐、QQ 音乐、酷狗音乐、酷我音乐、AMLL-TTML-DB 与 LRCLIB 多源并发匹配、手动搜词预览下载与单源可用性诊断；支持方括号逐字 LRC、尖括号增强 LRC、标准行级 LRC 与 TTML 导出，支持同时间戳多行与同行斜杠分隔翻译排版、内嵌与自定义外挂目录保存、离线编辑与毫秒级时间偏移调整，以及批量内嵌 ↔ 外挂互转
*   **音频转码与降采样**: 基于 FFprobe / FFmpeg 实现只降不升的规格降采样与格式转换，支持 FLAC、WAV、ALAC (`.m4a`) 与 MP3（`128–320 kbps`）输出、无损预设档位（`48kHz/24bit`、`44.1kHz/24bit`、`44.1kHz/16bit`）、智能跳过已达标与有损转无损文件、可选三角抖动、保留封面元数据、并发队列与任务取消/失败重试
*   **文件管理**: 支持单文件选择与目录递归扫描（三页统一的全局追加/替换模式）、单曲移除，以及按状态和元数据多维度筛选与排序
*   **个性化与设置**: 内置亮色、暗色与跟随系统主题，支持 Material 3 Hue 滑块调色、中英文双语切换，以及清晰分类的设置页（通用、外观、标签与重命名、音频转码、歌词）
*   **响应式布局**: 左侧边栏在窗口较窄时自动收起

## 常量管理

应用程序中使用的所有常量都集中在 `lib/constants.dart` 中管理，便于维护和保持一致性

## 支持格式

**BragiMint** 支持多种常见的音频文件格式：

*   **MP3** (`.mp3`)
*   **FLAC** (`.flac`)
*   **WAV** (`.wav`，支持转码输入与输出)
*   **M4A / AAC** (`.m4a`, `.aac`)
*   **OGG / Opus** (`.ogg`, `.opus`)
*   **WMA** (`.wma`)
*   **WavPack** (`.wv`)
*   **DSD** (`.dsf`, `.dff`)
*   **歌词** (`.lrc`, `.ttml` 外挂读取与导出)
*   **封面图片** (`.jpg`/`.jpeg`, `.png`, `.bmp`, `.gif`, `.tiff`, `.webp` 导入，支持快速 JPEG 压缩与导出)

## 技术栈

本项目基于 **Flutter** 构建，主要使用了以下技术与库：

*   **Framework**: [Flutter](https://flutter.dev/) (Windows Desktop)
*   **Language**: Dart
*   **State Management**: `provider`
*   **核心依赖与原生能力**:
    *   `audio_metadata_reader`: 跨格式音频元数据快速解析
    *   `audiotags`: 细粒度音频标签与内嵌封面读写（例如区分曲目艺术家与专辑艺术家）
    *   `http`: 在线歌词、元数据与按需封面检索
    *   Windows GDI+ (`dart:ffi`) 与 `FFmpeg` / `FFprobe`: 零新增依赖的封面 JPEG 快速压缩与音频转码降采样

## 快速开始 (Getting Started)

### 环境准备

确保你的开发环境已安装：
*   Flutter SDK (3.38.6+)
*   Visual Studio C++ Tools

### 运行与开发

1.  **克隆项目**
    
    ```bash
    git clone https://github.com/ChuwuYo/Re-Music.git
    cd Re-Music
    ```

2.  **管理依赖**
    *   安装依赖：`flutter pub get`
    *   更新依赖：`flutter pub upgrade`

3.  **运行**
    
    ```bash
    flutter run -d windows
    ```

### 常用命令

#### 校验

```bash
dart format .
flutter analyze
flutter test
```

#### 依赖与本地化

```bash
flutter pub get
flutter pub outdated
flutter gen-l10n
```

#### Agent Skills

`.agents/skills/` 中的技能来自 [flutter/agent-plugins](https://github.com/flutter/agent-plugins)（版本锁定在 `skills-lock.json`）。更新命令：

```bash
npx skills update
```

### 构建发布 (Build)

#### 1. 使用自动化脚本构建 (推荐)
本项目提供了一个 PowerShell 脚本，可自动递增构建号并完成 Release 编译：

```powershell
.\build.ps1 -Version "0.0.1"
```

#### 2. 手动构建便携版 (Portable)

```bash
flutter build windows --release
```

构建产物位于 `build/windows/x64/runner/Release/` 目录下
直接压缩该文件夹即可分发

#### 3. 安装版 (Installer)
如需生成 `.exe` 等安装包，需使用第三方工具（如 NSIS / Inno Setup）对上述便携版文件进行打包
*注：本项目暂未集成自动打包脚本，请手动配置打包工具*

## 免责声明与开源致谢 (Disclaimer & Acknowledgements)

*   **社区数据源与上游开源参考**：在线歌词、元数据与专辑封面数据及部分协议/格式兼容规范源于或参考自以下开源项目：
    *   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)**：开源社区维护的 TTML 逐字歌词数据库
    *   **[LRCLIB](https://lrclib.net/)**（[tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)）：开放社区歌词库与公共检索接口
    *   **[MusicBrainz](https://musicbrainz.org/)** 与 **[Cover Art Archive](https://coverartarchive.org/)**：开放社区音乐元数据与专辑封面库
    *   **[GD 音乐台开放 API](https://music.gdstudio.xyz)**（[gdstudio-org/Embeat](https://github.com/gdstudio-org/Embeat)）：单曲手动按需检索的可选补充源（默认关闭以遵守限流，不参与任何批量扫库）
    *   **[LDDC](https://github.com/chenmozhijin/LDDC)**：参考 QRC 3DES 解密精确位布局
    *   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)**：参考 QRC 解密细节与密钥布局
    *   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** 与 **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)**：参考翻译排版兼容规范
*   **第三方平台与版权归属**：第三方商业音乐平台与公开元数据接口（网易云音乐、QQ 音乐、酷狗音乐、酷我音乐、iTunes Search API、Deezer Public API、GD 音乐台）及相关歌词、译文、专辑封面与音频元数据的著作权均归原词曲作者、版权方与对应平台所有；本软件与上述开源项目及商业平台均无任何官方隶属或合作关系。
*   **不托管与使用范围限制**：本软件仅作为用户本地桌面客户端按需发起单次检索，**不自建、不托管、不存储亦不分发**任何受版权保护的歌词、专辑封面或音乐内容。在线检索功能仅限个人学习交流及整理本地自有音频文件使用，禁止用于任何商业用途、批量爬取或公开分发。
*   **免责与处理联系**：本软件按“现状”开源提供（[MIT License](../../LICENSE) 仅适用于本项目自有代码），不对第三方接口的持续可用性、稳定性或返回结果准确性作任何担保。若版权方或上游维护者认为涉及权益问题，请通过 GitHub Issue 联系，我们将在核实后第一时间下架或移除对应接入。

## 许可证

MIT LICENSE

Copyright © 2026 ChuwuYo. All rights reserved.

---

<p><sub>注：本项目源于个人音频整理需求。既定功能全部完成后项目即视为阶段性完工，后续不会进行持续性的功能更新与长期维护，仅视情况酌情修复严重问题。</sub></p>
