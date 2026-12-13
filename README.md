# Hatsuyuki Sakura — Native Apple Silicon macOS Port

A native **Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** built on [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) — with **zero Wine** and **zero Rosetta 2**.

> **Legal / Asset Notice:** This repository contains **zero** commercial game assets, scripts, executables, icons, keys, or extracted media. You must supply your own legally obtained DRM-free 2024 FHD Windows copy of *Hatsuyuki Sakura* locally. Your game folder is treated as strictly **read-only**.

---

## Current Status & Playability

**Status:** **Playable (Phases 0–5 complete; full start-to-finish route playtest in progress)**

| Subsystem | Status | Notes |
| :--- | :---: | :--- |
| **Apple Silicon Native (`arm64`)** | Verified | Pure `arm64` Mach-O executable + `arm64` Homebrew FFmpeg; zero Rosetta 2, zero Wine |
| **Boot, Logos & Language Select** | Verified | All 6 `.pfs` volumes (`23,479` files), `ja`/`en`/`cn`/`tw` selector, `1920×1080` FHD stage |
| **Graphics & Shaders** | Verified | All 20 DX9 FX `.hlsl` shaders compile cleanly on macOS OpenGL 2.1; Retina HiDPI + 16:9 letterboxing |
| **Dialogue & Typography** | Verified | Crisp FHD text, dynamic speaker-name underlines, multi-font caching & inline `[font]` restore |
| **Audio (BGM / Voices / SE)** | Verified | Native Apple AudioUnit (48 kHz stereo); pauses cleanly on minimize, hide, and sleep |
| **Backlog, Config & Input** | Verified | Full mouse/trackpad scroll, keyboard shortcuts (`F1`–`F12`, `Ctrl` skip, `Esc`, `Space`, arrows) |
| **Save / Load Persistence** | Verified | Saves, thumbnails, and `system.dat` persist in `~/Library/Application Support/HatsuyukiSakura/` (`0700`) |
| **OP / ED / Effect Movies (`.dat`)** | Decodes cleanly | ASF (`wmv3` + `wmav2`/`wmapro`/`wmalossless`) decoding fixed (`patches/0005`); full real-time watch-through still needs human playtesting |
| **Full-Game Completion** | Needs playtesting | Verified through boot, title, Chapter 1, UI, and save/load; later chapters, map/branching UI, extra galleries, and in-archive `.ogv` mask effects have not yet been played end-to-end |

### Known Minor Issues
- **Config screen numeric readouts:** The small speed-value numbers (`0.07` / `0.30` / `1.00`) currently render stacked in the top-left corner instead of next to their sliders (cosmetic only; sliders remain usable).
- **Homebrew FFmpeg runtime dependency:** The built `.app` links dynamically to `/opt/homebrew/opt/ffmpeg/lib/libav*.dylib`, so Homebrew `ffmpeg` must be installed on the Mac running the app.

---

## Step-by-Step Setup Guide (macOS Apple Silicon)

### Requirements
- A Mac with **Apple Silicon** (`M1` / `M2` / `M3` / `M4` / `arm64`, macOS 12 or newer)
- Your own legally purchased **DRM-free 2024 FHD Windows** copy of *Hatsuyuki Sakura* (the folder containing `hatsuyuki.exe`, `hatsuyuki.pfs`, `hatsuyuki.pfs.000`–`.012`, and `movie/`)
- **Xcode Command Line Tools** and **[Homebrew](https://brew.sh/)**

### Step 1 — Install Build Dependencies

Open **Terminal** and install Xcode Command Line Tools (skip if already installed) and the required Homebrew packages:

```zsh
xcode-select --install
brew install git cmake ninja pkgconf ffmpeg
```

### Step 2 — Clone This Repo & Apply the Engine Patches

```zsh
git clone https://github.com/lasscat/hatsuyuki-sakura-macos.git
cd hatsuyuki-sakura-macos

git clone https://github.com/SIRENA-Core/artemis-compat.git third_party/artemis-compat
git -C third_party/artemis-compat checkout -b port/hatsuyuki-sakura f5b0c73ab23d8403294e73a4a35e0d4d8e3db026
git -C third_party/artemis-compat am ../../patches/*.patch
```

### Step 3 — (Optional) Extract the Game Icon

Extract the application icon locally from your read-only `hatsuyuki.exe` (uses only built-in macOS `python3`, `sips`, and `iconutil`; never modifies the game folder):

```zsh
./app/scripts/make_icon.sh "/path/to/your/Hatsuyuki Sakura"
```

### Step 4 — Build & Sign `Hatsuyuki Sakura.app`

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

### Step 5 — Launch & Play

Launch the app directly from Terminal or Finder:

```zsh
open "build/app/Hatsuyuki Sakura.app"
```

- **First launch:** A macOS folder picker will appear. Select your read-only *Hatsuyuki Sakura* game folder (the folder containing `hatsuyuki.pfs`). The app remembers your choice via a macOS bookmark for future launches.
- **Optional install:** You can drag `build/app/Hatsuyuki Sakura.app` into `/Applications` (it remains linked to your read-only game folder via the saved bookmark).
- **Alternative ways to point at game data (precedence order):**
  1. CLI argument or `HATSUYUKI_DATA_DIR` environment variable (`open --env HATSUYUKI_DATA_DIR="/path/to/Hatsuyuki Sakura" "build/app/Hatsuyuki Sakura.app"`).
  2. A `game` folder or symlink placed at `Hatsuyuki Sakura.app/Contents/Resources/game`.
  3. Saved bookmark / first-launch folder picker (change anytime via **File → Select Game Data Folder… (`⌘O`)**).

### Where Saves Are Stored

All save slots, thumbnails, and global settings (`system.dat`, `save*.dat`, `save*.png`) are written exclusively to:

```text
~/Library/Application Support/HatsuyukiSakura/
```

You can open this folder anytime from the menu bar via **File → Open Save Folder in Finder**. Your original game folder is never modified.

---

## Controls & Shortcuts

| Input | Action |
| :--- | :--- |
| Left Click / `Enter` / `Z` / Scroll Down / `Page Down` | Advance / Select |
| Right Click / `Esc` | Menu / Cancel / Back |
| `Space` / `Backspace` / `X` | Hide Message Box / Back |
| Scroll Up / `Up Arrow` / `Page Up` / `F8` | Open Backlog |
| Hold `Control` | Fast Skip |
| `F1` – `F12` | Voice Replay, Auto, Skip, Q.Save, Q.Load, Save, Load, Backlog, Prev Choice, Config, Hide UI, Title |
| `⌃⌘F` / `⌘1` / `⌘2` / `⌘Q` | Full Screen / 720p / 1080p / Quit |

---

## Troubleshooting

- **`FFmpeg was not found by pkg-config` during CMake configure:** Make sure `brew install pkgconf ffmpeg` succeeded and that you passed `PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig"` and `-DCMAKE_PREFIX_PATH="/opt/homebrew"` on the `cmake` command.
- **No sound:** Ensure `-DARTC_AUDIO_BACKEND=APPLE` was passed (upstream `AUTO` defaults to silent `NULL` on macOS desktop).
- **Moved or renamed your game folder:** Open **File → Select Game Data Folder… (`⌘O`)** to re-select it.
- **macOS blocks opening a copied `.app`:** Re-run `codesign --force --deep --sign - "/path/to/Hatsuyuki Sakura.app"`.

---

## Engine Patches (`patches/`)

All game-specific fixes are kept cleanly isolated from upstream `SIRENA-Core/artemis-compat`:

1. **`0001`** — Loose-file precedence over `.pfs` archives and 0-byte loose tombstone support (`system/extend/auth.lua`).
2. **`0002`** — DX9 FX `.hlsl` to GLSL translation for all 20 `system/shader/pc/*.hlsl` shaders on macOS OpenGL 2.1.
3. **`0003`** — `EngineContext::StageInt` selects the `system.ini` resolution section matching active `os_id` (`[WINDOWS]` → `1920×1080`).
4. **`0004`** — `get_message_layer_width` for dynamic speaker-name underlines, multi-font `GlyphAtlas` caching keyed by `font_id`, and inline `[font]...[/font]` stack restoration.
5. **`0005`** — Adds `asf` to `VideoDecoder`'s FFmpeg `format_whitelist` so Microsoft ASF (`wmv3` + `wmav2`/`wmapro`/`wmalossless`) `movie/*.dat` OP/ED movies decode natively.

### Running Upstream Regression Tests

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
