# BragiMint

<p align="center">
  <img src="assets/images/Logos/1024.png" width="128" alt="BragiMint Logo">
</p>

<p align="center">
  <b>A modern audio file management tool with batch renaming, tag editing, and audio resampling</b>
</p>

<p align="center">
  <b>English</b> | <a href="docs/README/README.zh-CN.md">简体中文</a>
</p>

---

## Introduction

**BragiMint** is a native desktop audio file management tool built with Flutter. It supports batch renaming based on audio metadata, music tag editing, online metadata retrieval (WIP), and audio resampling with format conversion.

## Preview

<p align="center">
  <img src="assets/images/previews/preview01.png" width="100%" alt="Preview 01">
</p>
<p align="center">
  <img src="assets/images/previews/preview02.png" width="100%" alt="Preview 02">
</p>

## Key Features

*   **Batch Renaming**: Supports reading audio metadata and provides flexible renaming rule configuration, including `{artist}` and `{albumArtist}` placeholders
*   **Music Tag Editing**: Supports separate editing of track artist and album artist, with batch modification and saving capabilities
*   **Online Metadata Retrieval (WIP)**: Fetch song tags and cover art from online sources
*   **Audio Resampling**: Audio resampling with format conversion, including lossless profile targets and MP3 output options
*   **File Management**: Supports drag-and-drop import of folders or files, file list filtering, and sorting
*   **Personalization**: Built-in light and dark modes, hue slider theme tuning (MD3), and support for Chinese and English
*   **Responsive Layout**: Left sidebar that auto-collapses when the window is narrow

## Constants Management

All constants used in the application are centrally managed in `lib/constants.dart` for easy maintenance and consistency

## Supported Formats

**BragiMint** supports various common audio file formats:

*   **MP3** (`.mp3`)
*   **FLAC** (`.flac`)
*   **M4A / AAC** (`.m4a`, `.aac`)
*   **OGG / Opus** (`.ogg`, `.opus`)
*   **WMA** (`.wma`)
*   **WavPack** (`.wv`)
*   **DSD** (`.dsf`, `.dff`)

## Naming Patterns

The app uses pattern-based file renaming with placeholders:

*   `{artist}`: Track artist (fallback: performers -> album artist -> unknown artist)
*   `{albumArtist}`: Album artist
*   `{title}`: Track title
*   `{album}`: Album name
*   `{track}`: Track number
*   `{index}`: Sequential index

Example: `{albumArtist} - {track} - {title}` -> `Album Artist - 01 - Track Title.mp3`

## Tech Stack

This project is built with **Flutter** and primarily uses the following technologies and libraries:

*   **Framework**: [Flutter](https://flutter.dev/) (Windows Desktop)
*   **Language**: Dart
*   **State Management**: `provider`
*   **Core Dependencies**:
    *   `audio_metadata_reader`: Fast cross-format metadata parsing
    *   `audiotags`: Detailed metadata reading and writing (e.g., track artist and album artist)

## Getting Started

### Prerequisites

Ensure your development environment has:
*   Flutter SDK (3.38.6+)
*   Visual Studio C++ Tools

### Running and Development

1.  **Clone the project**
    
    ```bash
    git clone https://github.com/ChuwuYo/Re-Music.git
    cd Re-Music
    ```

2.  **Manage Dependencies**
    *   Install dependencies: `flutter pub get`
    *   Update dependencies: `flutter pub upgrade`

3.  **Run**
    
    ```bash
    flutter run -d windows
    ```

### Common Commands

#### Validation

```bash
dart format .
flutter analyze
flutter test
```

#### Dependencies and Localization

```bash
flutter pub get
flutter pub outdated
flutter gen-l10n
```

#### Agent Skills

The skills in `.agents/skills/` come from [flutter/agent-plugins](https://github.com/flutter/agent-plugins) (pinned in `skills-lock.json`). To update them:

```bash
npx skills update
```

### Build and Release

#### 1. Automated Build (Recommended)
This project provides a PowerShell script that automatically increments the build number and completes the Release compilation:

```powershell
.\build.ps1 -Version "0.0.1"
```

#### 2. Manual Portable Build

```bash
flutter build windows --release
```

The build artifacts are located in the `build/windows/runner/Release/` directory
Distribute this folder directly as a zip file

#### 3. Installer
To generate an installer like `.exe`, you need to use third-party tools (such as NSIS / Inno Setup) to package the portable build files
*Note: This project currently does not integrate an automatic packaging script*

## Disclaimer & Acknowledgements

*   **Community Databases & Upstream References**: Online community lyric datasets and protocol/format compatibility conventions rely on or reference these open-source projects:
    *   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)** — Open-source community TTML synced lyric repository
    *   **[LRCLIB](https://lrclib.net/)** ([tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)) — Open community synced lyric database and public API
    *   **[LDDC](https://github.com/chenmozhijin/LDDC)** — Reference for QRC 3DES decryption bit layout, multi-source matching, and verbatim lyric workflow
    *   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)** — Reference for QRC decryption tables and key schedule details
    *   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** & **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)** — Reference for online lyric API behavior and translation line formatting conventions
*   **Third-Party Platforms & Copyright**: Third-party music platforms (NetEase Cloud Music, QQ Music, Kugou Music) and all lyric, translation, and metadata copyrights belong strictly to their respective authors, rights holders, and service providers. BragiMint has no official affiliation with any of these platforms.
*   **No Hosting & Intended Use**: BragiMint acts solely as a local client querying public endpoints on demand. It does not host, store, mirror, or redistribute any copyrighted lyrics. All online features are intended strictly for personal learning and managing audio files you locally own—commercial use, bulk scraping, or redistribution is prohibited.
*   **Warranty & Takedown**: Provided "AS IS" without any warranty regarding third-party API availability or accuracy. If any rights holder or upstream maintainer believes an integration infringes on their rights, please open an issue on GitHub and it will be addressed or removed promptly.

## License

MIT LICENSE

Copyright © 2026 ChuwuYo. All rights reserved.
