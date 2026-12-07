# BragiMint

<p align="center">
  <img src="../../assets/images/Logos/1024.png" width="128" alt="BragiMint Logo">
</p>

<p align="center">
  <b>一款现代化的音频文件管理工具，支持批量重命名、标签编辑与音频降采样</b>
</p>

<p align="center">
  <a href="../../README.md">English</a> | <b>简体中文</b>
</p>

---

## 项目简介

**BragiMint**是基于Flutter的原生桌面端音频文件管理工具。它支持读取 metadata 对音频文件进行批量重命名、编辑音频元数据（音乐标签）、在线获取元数据（开发中），以及音频降采样与格式转换。

## 界面预览

<p align="center">
  <img src="../../assets/images/previews/preview01.png" width="100%" alt="Preview 01">
</p>
<p align="center">
  <img src="../../assets/images/previews/preview02.png" width="100%" alt="Preview 02">
</p>

## 主要功能

*   **批量重命名**: 支持读取音频元数据，提供灵活的重命名规则配置，支持 `{artist}` 与 `{albumArtist}` 占位符
*   **音乐标签编辑**: 支持区分编辑曲目艺术家与专辑艺术家，支持批量修改与保存
*   **在线获取元数据（开发中）**: 从在线数据源获取歌曲标签与封面图片
*   **音频降采样**: 支持降采样与格式转换，提供无损规格目标与 MP3 输出选项
*   **文件管理**: 支持拖拽导入文件夹或文件，文件列表筛选与排序
*   **个性化**: 内置亮色与暗色模式，支持 Hue 滑块调色（MD3），支持中英文多语言
*   **响应式布局**: 左侧边栏，窗口较窄时自动收起

## 常量管理

应用程序中使用的所有常量都集中在 `lib/constants.dart` 中管理，便于维护和保持一致性

## 支持格式

**BragiMint** 支持多种常见的音频文件格式：

*   **MP3** (`.mp3`)
*   **FLAC** (`.flac`)
*   **M4A / AAC** (`.m4a`, `.aac`)
*   **OGG / Opus** (`.ogg`, `.opus`)
*   **WMA** (`.wma`)
*   **WavPack** (`.wv`)
*   **DSD** (`.dsf`, `.dff`)

## 命名模板 (Naming Patterns)

应用使用基于占位符的命名模板：

*   `{artist}`：曲目艺术家（回退顺序：参与创作艺术家 -> 专辑艺术家 -> 未知艺术家）
*   `{albumArtist}`：专辑艺术家
*   `{title}`：曲目标题
*   `{album}`：专辑名
*   `{track}`：音轨号
*   `{index}`：顺序编号

示例：`{albumArtist} - {track} - {title}` -> `Album Artist - 01 - Track Title.mp3`

## 技术栈

本项目基于 **Flutter** 构建，主要使用了以下技术与库：

*   **Framework**: [Flutter](https://flutter.dev/) (Windows Desktop)
*   **Language**: Dart
*   **State Management**: `provider`
*   **Core Dependencies**:
    *   `audio_metadata_reader`: 跨格式音频元数据快速解析
    *   `audiotags`: 细粒度音频标签读取与写入（例如曲目艺术家、专辑艺术家）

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

构建产物位于 `build/windows/runner/Release/` 目录下
直接压缩该文件夹即可分发

#### 3. 安装版 (Installer)
如需生成 `.exe` 等安装包，需使用第三方工具（如 NSIS / Inno Setup）对上述便携版文件进行打包
*注：本项目暂未集成自动打包脚本，请手动配置打包工具*

## 免责声明与开源致谢 (Disclaimer & Acknowledgements)

*   **社区数据源与上游开源参考**：在线歌词库数据及部分协议/格式兼容规范源于或参考自以下开源项目：
    *   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)**：开源社区维护的 TTML 逐字歌词数据库
    *   **[LRCLIB](https://lrclib.net/)**（[tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)）：开放社区歌词库与公共检索接口
    *   **[LDDC](https://github.com/chenmozhijin/LDDC)**：参考 QRC 3DES 解密精确位布局、多源聚合匹配及逐字歌词处理思路
    *   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)**：参考 QRC 解密细节与密钥布局
    *   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** 与 **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)**：参考歌词源接口约定与翻译排版（同时间戳 / 同行 `/`）兼容规范
*   **第三方平台与版权归属**：第三方商业音乐平台接口（网易云音乐、QQ 音乐、酷狗音乐）及相关歌词、译文、音频元数据的著作权均归原词曲作者、版权方与对应平台所有；本软件与上述开源项目及商业平台均无任何官方隶属或合作关系。
*   **不托管与使用范围限制**：本软件仅作为用户本地桌面客户端按需发起单次检索，**不自建、不托管、不存储亦不分发**任何受版权保护的歌词或音乐内容。在线检索功能仅限个人学习交流及整理本地自有音频文件使用，禁止用于任何商业用途、批量爬取或公开分发。
*   **免责与处理联系**：本软件按“现状”开源提供（[MIT License](../../LICENSE) 仅适用于本项目自有代码），不对第三方接口的持续可用性、稳定性或返回结果准确性作任何担保。若版权方或上游维护者认为涉及权益问题，请通过 GitHub Issue 联系，我们将在核实后第一时间下架或移除对应接入。

## 许可证

MIT LICENSE

Copyright © 2026 ChuwuYo. All rights reserved.
