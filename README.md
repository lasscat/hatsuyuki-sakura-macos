# Hatsuyuki Sakura — Native Apple Silicon macOS Port

A native **Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** built on [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) — with **zero Wine** and **zero Rosetta 2**.

> **Legal / Asset Notice:** This repository contains **zero** commercial game assets, scripts, executables, icons, keys, or extracted media. You must supply your own legally obtained DRM-free 2024 FHD Windows copy of *Hatsuyuki Sakura* locally. Your game folder is treated as strictly **read-only**.

## Features

- **Pure `arm64` Apple Silicon binary** (`Mach-O 64-bit executable arm64`) linked directly against macOS frameworks (`Cocoa`, `OpenGL`, `QuartzCore`, `CoreAudio`, `AudioToolbox`, `AVFoundation`) and Homebrew `arm64` FFmpeg.
- **Native AppKit shell (`app/`):**
  - 16:9 aspect-locked resizable window (1280×720 default, fit-to-screen, native macOS Full Screen `⌃⌘F`, `720p`/`1080p` presets) with Retina HiDPI rendering and aspect-preserving letterboxing.
  - Vsync-aligned 60 Hz `CVDisplayLink` frame pacing that pauses cleanly when minimized, hidden, occluded, or asleep.
  - Native macOS menu bar (`About`, `Hide`, `Quit ⌘Q`, `File → Open Save Folder in Finder`, `File → Select Game Data Folder…`, `View`, `Window`, `Help`).
  - Native `[dialog]` alerts and full mouse/trackpad/keyboard input mapping.
- **Native macOS save persistence:** Writes all saves, thumbnails, and global config exclusively to `~/Library/Application Support/HatsuyukiSakura/` (`0700` permissions), never modifying the game folder or `.app` bundle.
- **Clean upstream isolation:** All 5 compatibility fixes for *Hatsuyuki Sakura* live as numbered patches in [`patches/`](patches/) with synthetic regression tests.

## Prerequisites

- macOS on Apple Silicon (`arm64`)
- Xcode Command Line Tools (`xcode-select --install`)
- [Homebrew](https://brew.sh/) packages:

```zsh
brew install cmake ninja pkgconf ffmpeg
```

## Build Instructions

### 1. Clone `SIRENA-Core/artemis-compat` and Apply Patches

```zsh
git clone https://github.com/SIRENA-Core/artemis-compat.git third_party/artemis-compat
git -C third_party/artemis-compat checkout -b port/hatsuyuki-sakura f5b0c73ab23d8403294e73a4a35e0d4d8e3db026
git -C third_party/artemis-compat am ../../patches/*.patch
```

### 2. (Optional) Extract the App Icon Locally

Extract the Windows icon from your local read-only `hatsuyuki.exe` into `build/icon/AppIcon.icns` (gitignored; requires only stock macOS `python3`, `sips`, and `iconutil`):

```zsh
./app/scripts/make_icon.sh "/path/to/Hatsuyuki Sakura"
```

### 3. Configure, Build, and Ad-Hoc Codesign `Hatsuyuki Sakura.app`

```zsh
PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig" \
cmake -G Ninja \
  -S app \
  -B build/app \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_PREFIX_PATH="/opt/homebrew" \
  -DARTC_GRAPHICS_BACKEND=DESKTOP_GL \
  -DARTC_AUDIO_BACKEND=APPLE \
  -DARTC_ENABLE_FFMPEG=ON \
  -DARTC_BUILD_CLI=OFF \
  -DARTC_BUILD_TESTS=OFF \
  -DARTC_BUILD_MAC_HOST=OFF

cmake --build build/app -j"$(sysctl -n hw.ncpu)"
codesign --force --deep --sign - "build/app/Hatsuyuki Sakura.app"
```

## Running the App

Launch `build/app/Hatsuyuki Sakura.app` from Finder or Terminal:

```zsh
open "build/app/Hatsuyuki Sakura.app"
```

The app resolves your read-only game data directory (containing `hatsuyuki.pfs`) in the following precedence order:
1. CLI path argument or `HATSUYUKI_DATA_DIR` environment variable (`open --env HATSUYUKI_DATA_DIR="/path/to/Hatsuyuki Sakura" "build/app/Hatsuyuki Sakura.app"`).
2. `Contents/Resources/game` (folder or symlink inside the `.app` bundle).
3. Saved user bookmark from a previous launch, or an interactive folder picker (`NSOpenPanel`) on first launch. You can change the folder anytime via **File → Select Game Data Folder… (`⌘O`)**.

Save files and config (`system.dat`, `save*.dat`, `save*.png`) are stored in:

```text
~/Library/Application Support/HatsuyukiSakura/
```

## Controls

| Input | Action |
| :--- | :--- |
| Left Click / `Enter` / `Z` / Scroll Down / `Page Down` | Advance / Select |
| Right Click / `Esc` | Menu / Cancel / Back |
| `Space` / `Backspace` / `X` | Hide Message Box / Back |
| Scroll Up / `Up Arrow` / `Page Up` / `F8` | Open Backlog |
| Hold `Control` | Fast Skip |
| `F1` – `F12` | Voice Replay, Auto, Skip, Q.Save, Q.Load, Save, Load, Backlog, Prev Choice, Config, Hide UI, Title |
| `⌃⌘F` / `⌘1` / `⌘2` / `⌘Q` | Full Screen / 720p / 1080p / Quit |

## Engine Patches (`patches/`)

1. **`0001`** — Loose-file precedence over `.pfs` archives and 0-byte loose tombstone support (`system/extend/auth.lua`).
2. **`0002`** — DX9 FX `.hlsl` to GLSL translation for all 20 `system/shader/pc/*.hlsl` shaders on macOS OpenGL 2.1.
3. **`0003`** — `EngineContext::StageInt` selects the `system.ini` resolution section matching active `os_id` (`[WINDOWS]` → `1920x1080`).
4. **`0004`** — `get_message_layer_width` for dynamic speaker-name underlines, multi-font `GlyphAtlas` caching keyed by `font_id`, and inline `[font]...[/font]` stack restoration.
5. **`0005`** — Adds `asf` to `VideoDecoder`'s FFmpeg `format_whitelist` so Microsoft ASF (`wmv3` + `wmav2`/`wmapro`/`wmalossless`) `movie/*.dat` OP/ED movies decode natively.

## Running Upstream Regression Tests

```zsh
PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig" \
cmake -G Ninja \
  -S third_party/artemis-compat \
  -B build/artemis-test \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_PREFIX_PATH="/opt/homebrew" \
  -DARTC_BUILD_TESTS=ON \
  -DARTC_BUILD_CLI=ON \
  -DARTC_BUILD_MAC_HOST=OFF \
  -DARTC_AUDIO_BACKEND=APPLE \
  -DARTC_ENABLE_FFMPEG=ON

cmake --build build/artemis-test -j"$(sysctl -n hw.ncpu)"
ctest --test-dir build/artemis-test --output-on-failure
```

## Project Documents

- **[PLAN.md](PLAN.md)** — Phased engineering plan, architecture principles, and verification checklist.
- **[HANDOFF.md](HANDOFF.md)** — Session summary and technical notes.
- **[project_state.json](project_state.json)** — Machine-readable milestone and quirk tracker.
