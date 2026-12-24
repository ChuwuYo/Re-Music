# BragiMint

<p align="center">
  <img src="assets/images/Logos/1024.png" width="128" alt="BragiMint Logo">
</p>

<p align="center">
  <b>A Windows desktop audio management tool for batch renaming, tag & cover management, online metadata/lyrics, and audio transcoding</b>
</p>

<p align="center">
  <b>English</b> | <a href="docs/README/README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="https://github.com/ChuwuYo/BragiMint/releases/latest"><img src="https://img.shields.io/github/v/release/ChuwuYo/BragiMint" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/Platform-Windows-blue" alt="Platform: Windows">
  <img src="https://img.shields.io/badge/Flutter-%3E%3D3.38.6-blue" alt="Flutter &gt;= 3.38.6">
</p>

---

## Introduction

**BragiMint** is a Windows desktop app built with Flutter for tidying a local music library: metadata-based batch renaming, tag and cover editing, on-demand online metadata and lyrics matching, and FFmpeg-powered transcoding, all in one Material 3 interface.

## Preview

<p align="center">
  <img src="assets/images/previews/preview01.png" width="100%" alt="BragiMint home page with an empty file list and naming-pattern bar">
</p>
<p align="center"><sub>Home page (empty list)</sub></p>
<p align="center">
  <img src="assets/images/previews/preview02.png" width="100%" alt="BragiMint settings page in dark theme with appearance and rename options">
</p>
<p align="center"><sub>Settings page (dark theme)</sub></p>

## Features

*   **Batch renaming**: custom templates (`{artist}`, `{albumArtist}`, `{title}`, `{album}`, `{track}`, `{index}`) with multi-artist splitting rules
*   **Tags & covers**: edit tags per track; manage embedded and sidecar covers (replace, export, compress, remove); match metadata and covers online from multiple public sources
*   **Lyrics**: multi-source matching and manual search; LRC (line, enhanced, verbatim) and TTML output with translation layouts; embedded or sidecar saving, offline editing with offset shifting, and batch Embedded ↔ Sidecar conversion
*   **Transcoding**: downsampling-only conversion (no upsampling) to FLAC, WAV, ALAC, or MP3, with smart skip rules, concurrent queues, and cancel/retry

## Supported Formats

*   **Audio**: MP3, FLAC, WAV, M4A/AAC, OGG/Opus, WMA, WavPack (`.wv`), DSD (`.dsf`, `.dff`)
*   **Lyrics**: `.lrc`, `.ttml`
*   **Cover images**: JPEG, PNG, BMP, GIF, TIFF, WebP

## Download & Use

Download the latest portable build from [GitHub Releases](https://github.com/ChuwuYo/BragiMint/releases/latest), unzip it, and run `bragimint.exe`. No installer required.

Transcoding needs `ffmpeg.exe` and `ffprobe.exe`. If both `ffmpeg.exe` and `ffprobe.exe` are already on your `PATH`, nothing else is required. Otherwise the transcoding page tells you what is missing and links to the download page and the folder to put the two files in.

## Getting Started

Requires Flutter ≥3.38.6 and the Visual Studio C++ tools (Windows desktop).

```bash
git clone https://github.com/ChuwuYo/BragiMint.git
cd BragiMint
flutter pub get
flutter run -d windows
```

Release build (see the header of [build.ps1](build.ps1) for all options):

```powershell
.\build.ps1 -Version "<version>" -PackageZip
```

Contributors: please read [AGENTS.md](AGENTS.md) for architecture rules and the required checks (`dart format .`, `flutter analyze`, `flutter test`).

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

> **Author's Note (No Claude):** While this repository remains under the standard MIT License for ecosystem compatibility—and the license governs legal permissions—existing open-source licenses do not explicitly address AI scraping or training. To state the author's personal stance clearly: Anthropic and its products (including Claude, Claude Code, and ClaudeBot) are not welcome to scrape, train on, or use this codebase.
