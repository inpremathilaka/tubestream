# TubeStream

**A lightweight, distraction-free desktop app for streaming YouTube and YouTube Music outside the browser — built natively in Swift for macOS, with an Electron edition for Windows and Linux.**

> **Hybrid Architecture:**
> - **macOS (Apple Silicon):** 100% Native Swift + AppKit + WKWebView + MediaPlayer + Carbon + ServiceManagement (low RAM, battery-friendly, hardware media keys, Control Center Now Playing).
> - **Windows & Linux:** Cross-platform Electron edition with full feature parity and automatic updates.

---

## Features

### Dual Streaming & Background Playback
- **Instant YouTube ↔ YouTube Music Switcher:** Dual persistent web views let you jump between YouTube and YouTube Music without reloading or losing your queue or scroll position.
- **Google Account Persistence:** Standard browser user-agent and dedicated OAuth popup handling keep your Google sign-in, playlists, watch history, and preferences saved across launches.
- **Menu Bar / System Tray Mini-Player & Background Mode:** Closing the window hides it to the background so music keeps playing. Control Play/Pause, Next, Previous, Sleep Timer, and Downloads directly from the Menu Bar / Tray.
- **Hardware Media Keys & Now Playing (macOS):** Native `MediaPlayer` integration connects MacBook media keys, AirPods tap controls, and macOS Control Center / Lock Screen Now Playing with live song title, artist, and artwork.
- **Smart Auto-Pause:** Automatically pauses YouTube Music when you start a YouTube video (and vice versa) so tabs never play over each other.
- **Sleep Timer:** Built-in 15 / 30 / 45 / 60-minute timer that automatically pauses playback when time is up.

### Audio Engine & Playback Power Tools
- **Built-in Audio Equalizer & Volume Booster (up to 300%):** Real-time Web Audio API 3-band EQ (`Flat`, `Bass Boost`, `Vocal Clarity`, `Acoustic`, `Late Night`) plus a `100% – 300%` Gain Booster for quiet videos.
- **A–B Section Looper (`⌥⌘1` / `⌥⌘2` / `⌥⌘0`):** Mark start point **A** and end point **B** to seamlessly repeat any music solo, tutorial step, or language clip.
- **Default Video Quality Lock & Custom Speed:** Lock preferred playback quality (`Auto`, `4K`, `1440p`, `1080p`, `720p`) and adjust speed (`0.5x – 3x`).
- **Picture-in-Picture, Compact Mini-Player & Always on Top:** Pop videos into floating PiP, shrink the window into a compact corner widget, or pin TubeStream above other apps.

### YouTube UI Customizer & Distraction-Free Viewing
- **4 Live UI Themes + Dynamic Album Art Tint (macOS):** Switch instantly between **Default Dark**, **True OLED Black**, **Midnight Glass** (frosted glass top bar), and **Cinema Crimson** — or enable **Dynamic Album Art Tint** to subtly match the window accent to the currently playing track.
- **Audio-Only Mode (Battery Saver):** Turns regular YouTube videos into a minimalist audio-only card when listening to podcasts or lectures.
- **Custom CSS Editor:** Write and save your own live CSS rules injected directly into YouTube and YouTube Music (`View → Customize YouTube UI → Edit Custom CSS...`).
- **Focus / Zen Mode (`⇧⌘F` / `Ctrl+Shift+F`):** Hides recommended sidebar, comments, live chat, and end-screen cards, centers the player, and **automatically switches YouTube into Theater Mode**.
- **Hide Recommended Sidebar → Auto Theater Mode:** Hiding the recommended sidebar automatically engages Theater Mode and centers the video view while keeping comments accessible.
- **Clean Feed Controls:** Individual toggles to **Hide YouTube Shorts**, **Hide Comments**, and remove homepage promo banners and ad slots.
- **Auto-Skip Ads (`⇧⌘A`):** Toggleable helper that auto-clicks skip buttons, mutes/fast-forwards ad segments, and dismisses YouTube Music's *"Continue watching?"* prompt.

### Built-in Video, Playlist & Audio Download Manager
- **Quality, Playlist & Metadata Selector (`⌘D` / `Ctrl+D`):** Choose exact resolution or audio format, toggle **Download entire playlist**, and **Embed cover art & ID3 metadata**:
  - `Best Available Video (MP4)`, `4K (2160p)`, `2K (1440p)`, `Full HD (1080p)`, `HD (720p)`, `SD (480p)`
  - `Audio Only — MP3 (320kbps)` and `Audio Only — M4A (Best Audio)`
- **Live Downloads Manager (`⌥⌘L` / `Ctrl+Alt+L`):** View multiple **ongoing downloads** with real-time progress bars, percentage, speed, ETA, and cancel controls, plus a persistent **completed downloads** list (`~/Downloads/TubeStream/`) with one-click Reveal in Finder / File Explorer and double-click playback.

### Productivity, Bookmarks & Auto-Updates
- **Spotlight-Style Quick Search (`⌘K` / `Ctrl+K`):** Floating search bar to search YouTube or YouTube Music—or jump straight to a pasted URL—without leaving your keyboard.
- **Timestamped Bookmarks & Notes (`⌘B` / `⇧⌘B`):** Save exact video timestamps with custom notes and double-click any bookmark to jump straight back to that second.
- **Clean Video Frame Snapshot (`⇧⌘S` / `Ctrl+Shift+S`):** Capture native-resolution PNG screenshots directly from the video stream (zero UI overlays) saved to `~/Downloads/TubeStream/Snapshots/`.
- **Launch at Login:** Start TubeStream automatically with your OS via macOS `ServiceManagement` or Windows/Linux login item settings.
- **Global Hotkeys (Work from any app):** Control playback or show/hide TubeStream while working in other apps.
- **Open Link from Clipboard (`⇧⌘V` / `Ctrl+Shift+V`):** Instantly open copied YouTube or YouTube Music links directly in the right tab.
- **Automatic GitHub Releases Updates:** Both the native macOS Swift app and the Windows/Linux Electron app automatically check for new releases and prompt to download and install updates.

---

## Keyboard Shortcuts

| Action | macOS | Windows / Linux |
| :--- | :--- | :--- |
| Spotlight Quick Search | `⌘K` | `Ctrl+K` |
| Switch to YouTube / YouTube Music | `⌘1` / `⌘2` | `Ctrl+1` / `Ctrl+2` |
| Download Current Video / Playlist / Audio | `⌘D` | `Ctrl+D` |
| Open Downloads Manager | `⌥⌘L` | `Ctrl+Alt+L` |
| Save Clean Video Snapshot (PNG) | `⇧⌘S` | `Ctrl+Shift+S` |
| Add Timestamped Bookmark / Open Bookmarks | `⌘B` / `⇧⌘B` | `Ctrl+B` / `Ctrl+Shift+B` |
| A–B Loop Start (A) / End (B) / Clear | `⌥⌘1` / `⌥⌘2` / `⌥⌘0` | `Ctrl+Alt+1` / `2` / `0` |
| Open YouTube Link from Clipboard | `⇧⌘V` | `Ctrl+Shift+V` |
| Focus / Zen Mode (Auto Theater) | `⇧⌘F` | `Ctrl+Shift+F` |
| Compact Mini-Player Mode | `⇧⌘M` | `Ctrl+Shift+M` |
| Always on Top | `⇧⌘T` | `Ctrl+Shift+T` |
| Picture in Picture | `⇧⌘P` | *(Browser PiP)* |
| Toggle Auto-Skip Ads | `⇧⌘A` | Playback Menu |
| Playback Speed (+0.25x / -0.25x / 1x) | `⌥⌘]` / `⌥⌘[` / `⌥⌘\` | Playback Menu |
| **Global:** Play / Pause | `⌃⌥Space` | `Ctrl+Alt+Space` |
| **Global:** Next / Previous Track | `⌃⌥→` / `⌃⌥←` | `Ctrl+Alt+Right` / `Left` |
| **Global:** Show / Hide TubeStream | `⌃⌥T` | `Ctrl+Alt+T` |

---

## Installation

Download the latest release for your OS from the **Releases** section of this repository:

- **macOS (Apple Silicon):** Download `TubeStream-Installer.pkg` → Right-Click → **Open** (first launch only) → **Continue → Install** to `/Applications`.
- **Windows (x64):** Download and run `TubeStream-Windows-Setup-*.exe`.
- **Linux (x64):** Download `TubeStream-Linux-*.AppImage` (chmod +x) or install the `.deb` package.

### Optional Setup for Downloads
TubeStream's built-in Download Manager uses `yt-dlp` and `ffmpeg` locally:
- **macOS (Homebrew):** `brew install yt-dlp ffmpeg`
- **Windows (winget):** `winget install yt-dlp.yt-dlp Gyan.FFmpeg`
- **Linux (Ubuntu/Debian):** `sudo apt install yt-dlp ffmpeg`

---

## Building from Source & Releasing Updates

### Local macOS Native Swift Build
```bash
chmod +x build.sh
./build.sh
```
Produces `TubeStream.app` and `TubeStream-Installer.pkg`.

### Local Windows / Linux Electron Run
```bash
cd desktop-win-linux
npm install
npm start
```

### Push an Auto-Update to All 3 Platforms
Tagging and pushing via `release.sh` triggers GitHub Actions to build macOS (Native Swift), Windows (`.exe`), and Linux (`.AppImage` / `.deb`) in parallel and publish them to GitHub Releases:
```bash
./release.sh 3.1.0 "Release notes here"
```

---

## Project Structure

```text
├── Package.swift               # SwiftPM manifest (TubeStream, TubeStreamCore, TubeStreamWebScript, tests)
├── shared/                     # Single-source YouTube JS/CSS injection shared by macOS & Electron
│   ├── web-inject.js
│   └── TubeStreamWebScript.swift
├── macos/
│   ├── Sources/
│   │   ├── TubeStreamCore/     # Testable models, URLValidator, AppSettings, BookmarkStore, UpdateVerifier, YtdlpOutputParser
│   │   └── TubeStream/         # Modular AppKit/WebKit/MediaPlayer/Carbon controllers & entry point
│   └── Tests/
│       └── TubeStreamCoreTests/ # XCTest unit test suite
├── desktop-win-linux/          # Windows & Linux Electron edition (WebContentsView + electron-updater)
│   ├── assets/                 # App & tray PNG icons
│   ├── src/
│   │   ├── main/               # Main process, menu, settings store, shared script loader, downloader, validators
│   │   ├── preload/            # Strict allowlisted IPC preload bridge
│   │   └── renderer/           # CSP-enforced UI pages & scripts (no inline scripts/handlers)
│   └── tests/                  # Node built-in unit test suite (npm test)
├── scripts/
│   └── make_icon.swift         # Programmatic .icns and PNG icon generator
├── .github/workflows/
│   ├── ci.yml                  # PR / main test & build verification
│   └── release.yml             # Multi-OS release & SHA-256 checksum pipeline
├── build.sh                    # Local SwiftPM macOS app, .pkg & .sha256 builder
├── set_github_repo.sh          # Configures GitHub repo for macOS + Electron auto-updaters
└── release.sh                  # Single-command version bump, tag, and cloud release push
```
