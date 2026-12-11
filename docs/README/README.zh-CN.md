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

<p align="center">
  <a href="https://github.com/ChuwuYo/Re-Music/releases/latest"><img src="https://img.shields.io/github/v/release/ChuwuYo/Re-Music" alt="最新版本"></a>
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="许可证：MIT"></a>
  <img src="https://img.shields.io/badge/Platform-Windows-blue" alt="平台：Windows">
  <img src="https://img.shields.io/badge/Flutter-%3E%3D3.38.6-blue" alt="Flutter &gt;= 3.38.6">
</p>

---

## 项目简介

**BragiMint** 是一款基于 Flutter 的 Windows 桌面端音频文件管理工具，围绕本地曲库整理场景提供基于元数据的批量重命名、单曲标签与内嵌/外挂封面管理、按需单曲在线元数据匹配、多源歌词匹配与离线编辑（支持逐字与翻译排版），以及基于 FFmpeg 的音频降采样与格式转码。

## 界面预览

<p align="center">
  <img src="../../assets/images/previews/preview01.png" width="100%" alt="BragiMint 主页（空文件列表与命名模板栏）">
</p>
<p align="center"><sub>主页（空列表）</sub></p>
<p align="center">
  <img src="../../assets/images/previews/preview02.png" width="100%" alt="BragiMint 设置页深色主题（外观与重命名设置）">
</p>
<p align="center"><sub>设置页（深色主题）</sub></p>

## 主要功能

*   **批量重命名**: 基于音频元数据与自定义模板（`{artist}`、`{albumArtist}`、`{title}`、`{album}`、`{track}`、`{index}`）生成新文件名，支持多艺术家拆分规则、首选连接符与上限控制
*   **音乐标签与封面管理**:
    *   单曲标签物理写回（区分曲目艺术家与专辑艺术家、专辑、音轨/光盘编号、年份、流派与 BPM）
    *   单曲内嵌与外挂封面管理（更换、导出、快速 JPEG 压缩、移除及外挂命名规则）
    *   单曲手动在线匹配元数据与封面（支持网易云、QQ、酷狗、酷我、咪咕、千千、JOOX、iTunes、Deezer 与 MusicBrainz / Cover Art Archive）
*   **歌词匹配与编辑**:
    *   网易云音乐、QQ 音乐、酷狗音乐、酷我音乐、咪咕音乐、千千音乐、JOOX、AMLL-TTML-DB 与 LRCLIB 多源并发匹配，支持手动搜词预览下载与单源可用性诊断
    *   支持方括号逐字 LRC、尖括号增强 LRC、标准行级 LRC 与 TTML 导出，支持同时间戳多行与同行斜杠分隔翻译排版
    *   支持内嵌与自定义外挂目录保存、离线编辑与毫秒级时间偏移调整，以及批量内嵌 ↔ 外挂互转
*   **音频转码与降采样**: 基于 FFprobe / FFmpeg 实现只降不升的规格降采样与格式转换，支持 FLAC、WAV、ALAC (`.m4a`) 与 MP3（`128–320 kbps`）输出、无损预设档位（`48kHz/24bit`、`44.1kHz/24bit`、`44.1kHz/16bit`）、智能跳过已达标与有损转无损文件、可选三角抖动、保留封面元数据、并发队列与任务取消/失败重试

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

## 下载与使用

从 [GitHub Releases](https://github.com/ChuwuYo/Re-Music/releases/latest) 下载最新便携版：解压后直接运行 `bragimint.exe`，无需安装。

转码功能依赖 FFmpeg/FFprobe；未检测到时应用会引导下载它们的可执行文件压缩包。

## 快速开始 (Getting Started)

需要 Flutter ≥3.38.6 与 Visual Studio C++ 工具（Windows 桌面）。

```bash
git clone https://github.com/ChuwuYo/Re-Music.git
cd Re-Music
flutter pub get
flutter run -d windows
```

发布构建（自动递增构建号）：

```powershell
.\build.ps1 -Version "0.3.1"
```

或手动：`flutter build windows --release`，产物在 `build/windows/x64/runner/Release/`，压缩即可分发。

## 开源致谢 (Acknowledgements)

在线歌词、元数据与专辑封面数据及部分协议/格式兼容规范源于或参考自以下开源项目：

*   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)**：开源社区维护的 TTML 逐字歌词数据库
*   **[LRCLIB](https://lrclib.net/)**（[tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)）：开放社区歌词库与公共检索接口
*   **[MusicBrainz](https://musicbrainz.org/)** 与 **[Cover Art Archive](https://coverartarchive.org/)**：开放社区音乐元数据与专辑封面库
*   **[LDDC](https://github.com/chenmozhijin/LDDC)**：参考 QRC 3DES 解密精确位布局
*   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)**：参考 QRC 解密细节与密钥布局
*   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** 与 **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)**：参考翻译排版兼容规范

## 免责声明 (Disclaimer)

*   **第三方平台与版权归属**：第三方商业音乐平台与公开元数据接口（网易云音乐、QQ 音乐、酷狗音乐、酷我音乐、咪咕音乐、千千音乐、JOOX、iTunes Search API、Deezer Public API）及相关歌词、译文、专辑封面与音频元数据的著作权均归原词曲作者、版权方与对应平台所有；本软件与上述开源项目及商业平台均无任何官方隶属或合作关系。软件内呈现的歌词、译文、元数据与封面均为用户主动操作时从上述公开在线接口获取，由原作者与对应平台制作提供，并非本软件生成或创作，相关内容仅按用户请求写入本地文件。
*   **不托管与使用范围限制**：本软件仅作为用户本地桌面客户端按需发起单次检索，**不自建、不托管、不在任何服务器存储亦不分发**任何受版权保护的歌词、专辑封面或音乐内容。在线检索功能仅限个人学习交流及整理本地自有音频文件使用，禁止将获取的第三方受版权保护内容用于任何商业用途、批量爬取或公开分发。
*   **免责与处理联系**：本软件按“现状”开源提供（[MIT License](../../LICENSE) 仅适用于本项目自有代码），不对第三方接口的持续可用性、稳定性或返回结果准确性作任何担保。若版权方或上游维护者认为涉及权益问题，请通过 GitHub Issue 联系，我们将在核实后第一时间下架或移除对应接入。

## 许可证

[MIT 许可证](../../LICENSE)

Copyright © 2026 ChuwuYo. All rights reserved.
