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

<p align="center">
  <a href="https://github.com/ChuwuYo/Re-Music/releases/latest"><img src="https://img.shields.io/github/v/release/ChuwuYo/Re-Music" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/Platform-Windows-blue" alt="Platform: Windows">
  <img src="https://img.shields.io/badge/Flutter-%3E%3D3.38.6-blue" alt="Flutter &gt;= 3.38.6">
</p>

---

## Introduction

**BragiMint** is a Windows desktop audio file management tool built with Flutter. It brings together metadata-based batch renaming, per-track tag and embedded/sidecar cover management, on-demand single-track online metadata matching, multi-source lyrics retrieval and offline editing (with verbatim and translation support), and FFmpeg-powered audio downsampling/transcoding in one clean Material 3 interface.

## Preview

<p align="center">
  <img src="assets/images/previews/preview01.png" width="100%" alt="BragiMint home page with an empty file list and naming-pattern bar">
</p>
<p align="center"><sub>Home page (empty list)</sub></p>
<p align="center">
  <img src="assets/images/previews/preview02.png" width="100%" alt="BragiMint settings page in dark theme with appearance and rename options">
</p>
<p align="center"><sub>Settings page (dark theme)</sub></p>

## Key Features

*   **Batch Renaming**: Reads audio metadata with customizable naming templates (`{artist}`, `{albumArtist}`, `{title}`, `{album}`, `{track}`, `{index}`), multi-artist splitting, preferred separators, and artist count limits
*   **Music Tag & Cover Management**:
    *   Per-track editing with separate Track Artist and Album Artist, plus album, track/disc numbers, year, genre, and BPM
    *   Embedded and sidecar cover management: replace, export, quick JPEG compression, remove, and sidecar naming options
    *   On-demand single-track online metadata & cover matching (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX, iTunes Search API, Deezer Public API, and MusicBrainz / Cover Art Archive)
*   **Lyrics Workbench**:
    *   Concurrent multi-source matching, manual search/download, and per-source availability diagnostics (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX, AMLL-TTML-DB, LRCLIB)
    *   Verbatim/Enhanced/line LRC and TTML export, with translation/romanization layouts
    *   Embedded or custom-folder sidecar saving, offline editing with offset shifting, and batch Embedded ↔ Sidecar conversion
*   **Audio Transcoding**: FFprobe/FFmpeg-based downsampling-only conversion (no upsampling) to FLAC, WAV, ALAC (`.m4a`), or MP3 (`128–320 kbps`) with lossless presets (`48kHz/24bit`, `44.1kHz/24bit`, `44.1kHz/16bit`), smart skip rules, optional triangular dither, artwork/metadata preservation, concurrent queues, and task cancellation/retry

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

## Download & Use

Download the latest portable build from [GitHub Releases](https://github.com/ChuwuYo/Re-Music/releases/latest): unzip it and run `bragimint.exe` directly — no installer required.

Transcoding relies on FFmpeg/FFprobe; if they are missing, the app detects this and guides you to download them.

## Getting Started

Requires Flutter ≥3.38.6 and Visual Studio C++ tools (Windows desktop).

```bash
git clone https://github.com/ChuwuYo/Re-Music.git
cd Re-Music
flutter pub get
flutter run -d windows
```

Release build (auto-increments the build number):

```powershell
.\build.ps1 -Version "0.3.1"
```

Or manually: `flutter build windows --release` — artifacts in `build/windows/x64/runner/Release/`, distribute as a zip.

## Acknowledgements

Online community lyric/metadata/artwork datasets and protocol/format compatibility conventions rely on or reference these open-source projects:

*   **[AMLL-TTML-DB](https://github.com/amll-dev/amll-ttml-db)** — Open-source community TTML synced lyric repository
*   **[LRCLIB](https://lrclib.net/)** ([tranxuanthang/lrclib](https://github.com/tranxuanthang/lrclib)) — Open community synced lyric database and public API
*   **[MusicBrainz](https://musicbrainz.org/)** & **[Cover Art Archive](https://coverartarchive.org/)** — Open community music encyclopedia and cover art archive
*   **[LDDC](https://github.com/chenmozhijin/LDDC)** — Reference for QRC 3DES decryption bit layout
*   **[WXRIW/QQMusicDecoder](https://github.com/WXRIW/QQMusicDecoder)** — Reference for QRC decryption tables and key schedule details
*   **[163MusicLyrics](https://github.com/jitwxs/163MusicLyrics)** & **[MusicPlayer2](https://github.com/zhongyang219/MusicPlayer2)** — Reference for translation line formatting conventions

## Disclaimer

*   **Third-Party Platforms & Copyright**: Third-party music platforms and public metadata endpoints (NetEase Cloud Music, QQ Music, Kugou Music, Kuwo Music, Migu Music, Qianqian Music, JOOX, iTunes Search API, Deezer Public API) and all lyric, translation, cover artwork, and metadata copyrights belong strictly to their respective authors, rights holders, and service providers. BragiMint has no official affiliation with any of these platforms. Lyrics, translations, metadata, and cover artwork shown in the app are retrieved from the public online endpoints above at your request and are created and provided by their respective authors and platforms — not produced by BragiMint — and are only written to your local files on request.
*   **No Hosting & Intended Use**: BragiMint acts solely as a local client querying public endpoints on demand. It does not host, store on any server, mirror, or redistribute any copyrighted lyrics, cover artwork, or music content. All online features are intended strictly for personal learning and managing audio files you locally own—commercial use, bulk scraping, or redistribution of retrieved third-party copyrighted content is prohibited (the [MIT License](LICENSE) below applies only to BragiMint's own source code).
*   **Warranty & Takedown**: Provided "AS IS" without any warranty regarding third-party API availability or accuracy. If any rights holder or upstream maintainer believes an integration infringes on their rights, please open an issue on GitHub and it will be addressed or removed promptly.

## License

[MIT License](LICENSE)

Copyright © 2026 ChuwuYo. All rights reserved.
