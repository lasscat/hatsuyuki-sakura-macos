# Session Handoff Brief (`HANDOFF.md`)

> **Read this file + `project_state.json` first when resuming in a fresh session.**

## 1. Mission
Build a **native Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** on top of [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) with **zero Wine and zero Rosetta 2**.

## 2. Current Status
- **Active Phase:** `phase_2_ready` (Phase 0 and Phase 1 complete; ready to build and boot `artemis-mac`).
- **Completed:**
  - Verified upstream `SIRENA-Core/artemis-compat` CMake options (`ARTC_GRAPHICS_BACKEND`, `ARTC_AUDIO_BACKEND`, `ARTC_ENABLE_FFMPEG`, `ARTC_BUILD_MAC_HOST`) and CLI interfaces (`artc`, `artemis-mac`).
  - Authored `PLAN.md`, `project_state.json`, `HANDOFF.md`, and `.gitignore`.
  - **Phase 0 complete:** Verified `arm64` toolchain and Homebrew FFmpeg `pkg-config` discovery, scaffolded workspace directories, cloned `SIRENA-Core/artemis-compat` at pinned commit `f5b0c73ab23d8403294e73a4a35e0d4d8e3db026`, built pure `arm64` `build/artemis-test` with `ARTC_HAS_FFMPEG=1` and `ARTC_AUDIO_BACKEND=APPLE`, and passed 37/37 `ctest` suites.
  - **Phase 1 complete:** Verified all 6 `.pfs` volumes (`23,479` files, auto-derived `pf8` keys), confirmed `[WINDOWS]` is `1920x1080` UTF-8 with 4 languages (`ja`/`en`/`cn`/`tw`) and zero E-mote/PSB assets, probed all 42 `movie/*` files (unobfuscated Microsoft ASF `wmv3` + `wmav2`/`wmalossless`) plus 54 in-archive Ogg Theora `.ogv` effects, audited DLL/shader/script hooks, and wrote local `diagnostics/phase1/recon_report.md`.
- **Known Blockers (Queued for Phase 3):**
  - **`B001` / `Q002`:** Upstream `PackManager` checks `.pfs` packs *before* loose files on disk, shadowing the DRM-free 0-byte loose `system/extend/auth.lua` tombstone and causing archived Steam auth (`auth.lua` → `steam.lua`) to abort boot.
  - **`Q006` (verify in Phase 2):** 20 DX9 HLSL shaders (`system/shader/pc/*.hlsl`) use `void vs`, `void ps(..., out float4 result : COLOR0)`, `sampler_state`, and `technique technique0`, exceeding upstream `hlsl_glsl.cpp`.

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

## 5. Phase 0–1 Investigation Results
1. **Non-contiguous `.pfs` patch chain (`Q001`):** **Verified OK** — All 6 volumes (`hatsuyuki.pfs`, `.000`, `.001`, `.010`, `.011`, `.012`) verify cleanly with auto-derived `pf8` keys, and `PackManager::OpenChain` scans `.000`–`.063` skipping gaps.
2. **Loose 0-byte `system/extend/auth.lua` (`Q002`):** **Confirmed defect (`B001`)** — `hatsuyuki.pfs` ships `script.ini` (`steam = on`) and archived `auth.lua`/`steam.lua`. Upstream `PackManager` searches packs before loose files; Phase 3 must give loose files precedence and treat 0-byte loose files as tombstones (`Exists`/`Read` return `false`).
3. **Windows DLLs (`Q003`):** **Audited** — `artemissteam64.dll`/`steam_api64.dll` are only used by `steam.lua` (neutralized by `Q002` fix); `iarsys64.dll` is called via `callnative` in `boot.lua` with safe fallback when unhandled (`startup_fullscreen` is unset); `d3dcompiler_47.dll` is unused by Lua.
4. **Movie & media formats (`Q004`):** **Verified OK** — All 42 `movie/*` files are unobfuscated Microsoft ASF (`wmv3` + `wmav2`/`wmalossless`, up to 447 MB). In-archive effects are 54 Ogg Theora `.ogv` (+ `_m.ogv` masks); audio is Ogg Vorbis; zero E-mote/PSB assets.
5. **FFmpeg headers (`Q005`):** **Verified OK** — Compiles cleanly with `ARTC_HAS_FFMPEG=1` against Homebrew FFmpeg and passes `video_decoder_regressions`.
6. **DX9 HLSL shaders (`Q006`):** **Likely defect (verify in Phase 2)** — `shader_init()` loads 20 DX9 `.hlsl` files under `system/shader/pc/` (`void vs`, `void ps(..., out float4 result : COLOR0)`, `technique technique0`), which upstream `hlsl_glsl.cpp` does not fully translate.

## 6. Hard Rules for Next Session
- **Never** modify, move, or commit any commercial game files.
- Keep all engine modifications on a dedicated branch (`port/hatsuyuki-sakura`) inside `third_party/artemis-compat/` and export diffs to `patches/`.
- Update `project_state.json` and `HANDOFF.md` at the end of every phase (or whenever hitting a blocker).

## 7. Immediate Next Step (Resume Here)
Start **Phase 2** in `PLAN.md` (Baseline Boot via `artemis-mac`):
1. Configure and build `build/artemis-mac` with `-DARTC_BUILD_MAC_HOST=ON -DARTC_BUILD_CLI=ON -DARTC_AUDIO_BACKEND=APPLE -DARTC_ENABLE_FFMPEG=ON` and verify `arm64` + FFmpeg/AudioUnit linkage via `file` and `otool -L`.
2. Run `artc drive` headless smoke test (`--os windows --frames 300`) and scripted `artemis-mac` snapshot boot (`--os windows --save-dir diagnostics/phase2/saves`) to capture exact runtime logs (`B001`/`Q002`, `Q006`, fonts, etc.).
3. Finalize the Phase 3 defect matrix, create branch `port/hatsuyuki-sakura` inside `third_party/artemis-compat/`, and start applying fixes with synthetic regression tests.
