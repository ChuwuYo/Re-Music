# BragiMint

<p align="center">
  <img src="assets/images/Logos/1024.png" width="128" alt="BragiMint Logo">
</p>

<p align="center">
  <b>A Windows desktop audio management tool for batch renaming, tag & cover management, online metadata/lyrics workflows, and audio transcoding</b>
</p>

<p align="center">
  <b>English</b> | <a href="docs/README/README.zh-CN.md">简体中文</a>
</p>

---

## Introduction

**BragiMint** is a Windows desktop audio file management tool built with Flutter. It brings together metadata-based batch renaming, per-track tag and embedded cover management, on-demand single-track online metadata matching, multi-source lyrics retrieval and offline editing (with verbatim and translation support), and FFmpeg-powered audio downsampling/transcoding in one clean Material 3 interface.

## Preview

<p align="center">
  <img src="assets/images/previews/preview01.png" width="100%" alt="Preview 01">
</p>
<p align="center">
  <img src="assets/images/previews/preview02.png" width="100%" alt="Preview 02">
</p>

## Key Features

*   **Batch Renaming**: Reads audio metadata with customizable naming templates (`{artist}`, `{albumArtist}`, `{title}`, `{album}`, `{track}`, `{index}`), multi-artist splitting, preferred separators, and artist count limits
*   **Music Tag & Cover Management**: Edits track metadata per file (separate Track Artist and Album Artist, album, track/disc numbers, year, genre, BPM), manages embedded single-track covers (replace, export, quick JPEG compression, remove), and supports on-demand single-track online metadata & cover matching (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, iTunes Search API, Deezer Public API, MusicBrainz / Cover Art Archive, and opt-in GD Studio Open API)
*   **Lyrics Workbench**: Concurrent multi-source matching, manual search/download, and per-source availability diagnostics (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, AMLL-TTML-DB, LRCLIB), verbatim/Enhanced/line LRC and TTML export, translation/romanization layouts, embedded or custom-folder sidecar saving, offline editing with offset shifting, and batch Embedded ↔ Sidecar conversion
*   **Audio Transcoding**: FFprobe/FFmpeg-based downsampling and conversion to FLAC, WAV, ALAC (`.m4a`), or MP3 (`128–320 kbps`) with lossless presets (`48kHz/24bit`, `44.1kHz/24bit`, `44.1kHz/16bit`), smart skip rules, optional triangular dither, artwork/metadata preservation, concurrent queues, and task cancellation/retry
*   **File Management**: Supports single-file picking and recursive folder scanning (global append or replace mode across all pages), per-item removal, plus list filtering and sorting
*   **Personalization & Settings**: Built-in light, dark, and system themes with Material 3 hue tuning, English/Chinese localization, and categorized settings (General, Appearance, Tags & Rename, Transcode, Lyrics)
*   **Responsive Layout**: Left sidebar that auto-collapses on narrow windows

## Constants Management

All constants used in the application are centrally managed in `lib/constants.dart` for easy maintenance and consistency

## Supported Formats

**BragiMint** supports various common audio file formats:

*   **MP3** (`.mp3`)
*   **FLAC** (`.flac`)
*   **WAV** (`.wav`, transcode input & output)
*   **M4A / AAC** (`.m4a`, `.aac`)
*   **OGG / Opus** (`.ogg`, `.opus`)
*   **WMA** (`.wma`)
*   **WavPack** (`.wv`)
*   **DSD** (`.dsf`, `.dff`)
*   **Lyrics** (`.lrc`, `.ttml` sidecar & import)
*   **Cover Artwork** (`.jpg`/`.jpeg`, `.png`, `.bmp`, `.gif`, `.tiff`, `.webp` import with JPEG quick compression and export)

## Tech Stack

This project is built with **Flutter** and primarily uses the following technologies and libraries:

*   **Framework**: [Flutter](https://flutter.dev/) (Windows Desktop)
*   **Language**: Dart
*   **State Management**: `provider`
*   **Core Dependencies & Native Tooling**:
    *   `audio_metadata_reader`: Fast cross-format metadata parsing
    *   `audiotags`: Detailed metadata & cover artwork reading and writing (e.g., separate track/album artists, embedded covers)
    *   `http`: Online lyrics, metadata, and on-demand cover retrieval
    *   Windows GDI+ (`dart:ffi`) & `FFmpeg` / `FFprobe`: Zero-dependency cover JPEG compression and audio transcoding/resampling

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

The build artifacts are located in the `build/windows/x64/runner/Release/` directory
Distribute this folder directly as a zip file

#### 3. Installer
To generate an installer like `.exe`, you need to use third-party tools (such as NSIS / Inno Setup) to package the portable build files
*Note: This project currently does not integrate an automatic packaging script*

## Disclaimer & Acknowledgements

*   **Community Databases & Upstream References**: Online community lyric/metadata/artwork datasets and protocol/format compatibility conventions rely on or reference these open-source projects:
    *   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)** — Open-source community TTML synced lyric repository
    *   **[LRCLIB](https://lrclib.net/)** ([tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)) — Open community synced lyric database and public API
    *   **[MusicBrainz](https://musicbrainz.org/)** & **[Cover Art Archive](https://coverartarchive.org/)** — Open community music encyclopedia and cover art archive
    *   **[GD Studio Open Music API](https://music.gdstudio.xyz)** ([gdstudio-org/Embeat](https://github.com/gdstudio-org/Embeat)) — Optional on-demand single-track metadata/cover supplement (disabled by default to respect rate limits; never used for batch scraping)
    *   **[LDDC](https://github.com/chenmozhijin/LDDC)** — Reference for QRC 3DES decryption bit layout
    *   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)** — Reference for QRC decryption tables and key schedule details
    *   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** & **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)** — Reference for translation line formatting conventions
*   **Third-Party Platforms & Copyright**: Third-party music platforms and public metadata endpoints (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, iTunes Search API, Deezer Public API, GD Studio) and all lyric, translation, cover artwork, and metadata copyrights belong strictly to their respective authors, rights holders, and service providers. BragiMint has no official affiliation with any of these platforms.
*   **No Hosting & Intended Use**: BragiMint acts solely as a local client querying public endpoints on demand. It does not host, store, mirror, or redistribute any copyrighted lyrics, cover artwork, or music content. All online features are intended strictly for personal learning and managing audio files you locally own—commercial use, bulk scraping, or redistribution is prohibited.
*   **Warranty & Takedown**: Provided "AS IS" without any warranty regarding third-party API availability or accuracy. If any rights holder or upstream maintainer believes an integration infringes on their rights, please open an issue on GitHub and it will be addressed or removed promptly.

## License

MIT LICENSE

Copyright © 2026 ChuwuYo. All rights reserved.

---

<p><sub>Note: BragiMint was built for personal audio library workflows. Once planned features are complete, the project will enter a feature-frozen state with no ongoing feature updates or long-term maintenance, aside from occasional critical fixes as time permits.</sub></p>
