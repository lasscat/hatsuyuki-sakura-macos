# Session Handoff Brief (`HANDOFF.md`)

> **Read this file + `project_state.json` first when resuming in a fresh session.**

## 1. Mission
Build a **native Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** on top of [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) with **zero Wine and zero Rosetta 2**.

## 2. Current Status
- **Active Phase:** `phase_0_ready` (Planning deliverables generated; no upstream engine code cloned or built yet).
- **Completed:**
  - Verified upstream `SIRENA-Core/artemis-compat` CMake options (`ARTC_GRAPHICS_BACKEND`, `ARTC_AUDIO_BACKEND`, `ARTC_ENABLE_FFMPEG`, `ARTC_BUILD_MAC_HOST`) and CLI interfaces (`artc`, `artemis-mac`).
  - Authored `PLAN.md`, `project_state.json`, `HANDOFF.md`, and `.gitignore`.
- **Blockers:** None.

## 3. Target Environment & Paths
| Item | Value |
| :--- | :--- |
| Target Platform | macOS on Apple Silicon (`arm64`) |
| Game Folder (**Read-Only**) | `<GAME_DIR>` (user-supplied DRM-free 2024 FHD build; never committed) |
| Target Save Path | `~/Library/Application Support/HatsuyukiSakura/` |
| Required Toolchain | Xcode Command Line Tools, Homebrew (`/opt/homebrew`), `cmake` (≥ 3.16), `ninja`, `pkg-config`, `ffmpeg`, `zlib` |

## 4. Key Upstream `artemis-compat` CMake Facts
- **Audio backend default trap:** `ARTC_AUDIO_BACKEND=AUTO` selects `NULL` on macOS desktop. Always pass **`-DARTC_AUDIO_BACKEND=APPLE`** for both `artemis-mac` and embedded `artemis::core` to compile `src/platform/apple/audio_apple.mm` (AUHAL / AudioUnit).
- **Graphics backend default trap:** When embedding `artemis::core` via `add_subdirectory`, `ARTC_GRAPHICS_BACKEND=AUTO` selects `HEADLESS` on macOS. Explicitly pass **`-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`** (or `GLES` + ANGLE if switching to Metal later).
- **FFmpeg discovery:** Uses `pkg-config` (`libavformat libavcodec libavutil libswresample libswscale`). Always set `PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig"` and `-DCMAKE_PREFIX_PATH="/opt/homebrew"` and verify `ARTC_FFMPEG_FOUND=1` in `CMakeCache.txt`.
- **`artemis-mac` flags:** `artemis-mac <game-dir|pack.pfs> [--os windows|android] [--save-dir <dir>] [--tap x,y@frame] [--snapshot <out.png@frame>] [--frames N|--exit-at-frame N]`.

## 5. Early Items to Investigate (Do Not Assume Until Verified)
1. **Non-contiguous `.pfs` patch chain (`Q001`):** Build contains `hatsuyuki.pfs`, `.000`, `.001`, `.010`, `.011`, `.012` (gap at `.002`–`.009`). Verify `PackManager` discovery in Phase 1.
2. **Loose 0-byte `system/extend/auth.lua` (`Q002`):** Confirm loose-file override works when size is 0.
3. **Windows DLLs (`Q003`):** `artemissteam64.dll`, `steam_api64.dll`, `iarsys64.dll`, `d3dcompiler_47.dll` exist alongside `hatsuyuki.exe`. Audit Lua scripts for any calls into them in Phase 1.
4. **Movie format (`Q004`):** `movie/` contains `.dat` files (including multi-language variants). Probe headers with `file`/`xxd`/`ffprobe` in Phase 1.
5. **FFmpeg headers (`Q005`):** Verify clean compilation of `artemis-compat`'s FFmpeg video decoder against Homebrew FFmpeg in Phase 0.

## 6. Hard Rules for Next Session
- **Never** modify, move, or commit any commercial game files.
- Keep all engine modifications on a dedicated branch (`port/hatsuyuki-sakura`) inside `third_party/artemis-compat/` and export diffs to `patches/`.
- Update `project_state.json` and `HANDOFF.md` at the end of every phase (or whenever hitting a blocker).

## 7. Immediate Next Step (Resume Here)
Start **Phase 0** in `PLAN.md`:
1. Verify `pkg-config` FFmpeg discovery on `/opt/homebrew/lib/pkgconfig`.
2. Create workspace folders (`third_party/`, `patches/`, `diagnostics/`, `build/`, `app/`).
3. Clone `SIRENA-Core/artemis-compat` into `third_party/artemis-compat` and record `HEAD` SHA in `project_state.json`.
4. Configure/build `build/artemis-test` (`ARTC_BUILD_TESTS=ON`, `ARTC_BUILD_CLI=ON`, `ARTC_AUDIO_BACKEND=APPLE`, `ARTC_ENABLE_FFMPEG=ON`) and pass `ctest`.
