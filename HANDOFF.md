# Session Handoff Brief (`HANDOFF.md`)

> **Read this file + `project_state.json` first when resuming in a fresh session.**

## 1. Mission
Build a **native Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** on top of [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) with **zero Wine and zero Rosetta 2**.

## 2. Current Status
- **Active Phase:** `phase_4_ready` (Phases 0, 1, 2, and 3 complete; zero active blockers; ready to build the standalone native `.app` wrapper).
- **Completed:**
  - **Phase 0:** Verified `arm64` toolchain and Homebrew FFmpeg `pkg-config` discovery, scaffolded workspace, cloned `SIRENA-Core/artemis-compat` at pinned commit `f5b0c73ab23d8403294e73a4a35e0d4d8e3db026`, built `build/artemis-test` with `ARTC_HAS_FFMPEG=1` and `ARTC_AUDIO_BACKEND=APPLE`, and passed 37/37 `ctest` suites.
  - **Phase 1:** Verified all 6 `.pfs` volumes (`23,479` files, auto-derived `pf8` keys), confirmed `[WINDOWS]` is `1920x1080` UTF-8 with 4 languages (`ja`/`en`/`cn`/`tw`) and zero E-mote/PSB assets, probed all 42 `movie/*` files (unobfuscated Microsoft ASF `wmv3` + `wmav2`/`wmalossless`) plus 54 in-archive Ogg Theora `.ogv` effects, and audited DLL/shader/script hooks.
  - **Phase 2:** Built pure `arm64` `build/artemis-mac/artemis-mac` and `artc` linked against Homebrew FFmpeg, `AudioToolbox`/`CoreAudio`, `OpenGL`, and `Cocoa`. Ran `artc drive` headless smoke test and scripted `artemis-mac` baseline boot, confirming `Q002` (frame-1 exit via shadowed 0-byte `system/extend/auth.lua`), `Q006` (all 20 DX9 `.hlsl` shaders failing GLSL compilation), and discovering `Q007` (`EngineContext::StageInt` reading `[ANDROID]` `1280x720` instead of `[WINDOWS]` `1920x1080`). Confirmed fonts, Apple AudioUnit, and `iarsys64.dll` `callnative` fallback worked cleanly.
  - **Phase 3:** Created isolated branch `port/hatsuyuki-sakura` inside `third_party/artemis-compat/`, resolved all 5 confirmed runtime/visual defects (`Q002`, `Q006`, `Q007`, plus Chapter 1 dialogue defects `Q008` and `Q009`), added synthetic regression tests across `pf8_regressions`, `hlsl_glsl_regressions`, `glyph_atlas_regressions`, and `engine_context_regressions`, kept `ctest` at **37/37 (100%)**, exported 4 clean patches to `patches/`, and verified a full cold-boot run (2,020 frames, `exit_code=0`, zero `[ERROR]`/`[WARN]`) through Language Select, logos, Title Screen (with BGM), and Chapter 1 New Game dialogue (with voices, dynamic speaker-name underline, and crisp `/font` restoration).
- **Active Blockers:** None.

## 3. Target Environment & Paths
| Item | Value |
| :--- | :--- |
| Target Platform | macOS on Apple Silicon (`arm64`) |
| Game Folder (**Read-Only**) | `<GAME_DIR>` (user-supplied DRM-free 2024 FHD build; never committed) |
| Target Save Path | `~/Library/Application Support/HatsuyukiSakura/` |
| Required Toolchain | Xcode Command Line Tools, Homebrew (`/opt/homebrew`), `cmake` (≥ 3.16), `ninja`, `pkg-config`, `ffmpeg`, `zlib` |

## 4. Key Upstream `artemis-compat` CMake Facts
- **Audio backend default trap:** `ARTC_AUDIO_BACKEND=AUTO` selects `NULL` on macOS desktop. Always pass **`-DARTC_AUDIO_BACKEND=APPLE`** for both `artemis-mac` and embedded `artemis::core` to compile `src/platform/apple/audio_apple.mm` (AUHAL / AudioUnit).
- **Graphics backend default trap:** When embedding `artemis::core` via `add_subdirectory`, `ARTC_GRAPHICS_BACKEND=AUTO` selects `HEADLESS` on macOS. Explicitly pass **`-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`** (verified in Phase 2/3 with all 20 translated HLSL shaders compiling cleanly).
- **FFmpeg discovery:** Uses `pkg-config` (`libavformat libavcodec libavutil libswresample libswscale`). Always set `PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig"` and `-DCMAKE_PREFIX_PATH="/opt/homebrew"` and verify `ARTC_FFMPEG_FOUND=1` in `CMakeCache.txt`.
- **`artemis-mac` flags:** `artemis-mac <game-dir|pack.pfs> [--os windows|android] [--save-dir <dir>] [--tap x,y@frame] [--snapshot <out.png@frame>] [--frames N|--exit-at-frame N]`.

## 5. Exported Engine Patches (`patches/` on `port/hatsuyuki-sakura`)
1. [`0001-pack-honor-loose-file-precedence-and-0-byte-loose-to.patch`](patches/0001-pack-honor-loose-file-precedence-and-0-byte-loose-to.patch) (`Q002`): Checks loose files before `.pfs` packs and treats 0-byte loose files as tombstones (`Exists`/`Read` return `false`), neutralizing archived Steam `auth.lua` without touching commercial files.
2. [`0002-render-translate-DX9-FX-HLSL-shaders-to-GLSL.patch`](patches/0002-render-translate-DX9-FX-HLSL-shaders-to-GLSL.patch) (`Q006`): Translates DX9 FX `.hlsl` shaders (`texture`/`sampler_state` aliases, top-level uniform parameters and arrays, `void vs`/`technique` stripping, `void ps(..., out float4 result : COLOR0)`, `resultCoord0/1` varyings, and Shift-JIS line comment stripping). All 20 `system/shader/pc/*.hlsl` shaders compile and link cleanly on macOS OpenGL 2.1.
3. [`0003-core-select-system.ini-stage-section-matching-active.patch`](patches/0003-core-select-system.ini-stage-section-matching-active.patch) (`Q007`): `EngineContext::StageInt` selects the `system.ini` section matching `os_id_` (`[WINDOWS]` → `1920x1080`) before falling back to `[ANDROID]`/`[WINDOWS]`.
4. [`0004-text-add-get_message_layer_width-multi-font-glyph-ca.patch`](patches/0004-text-add-get_message_layer_width-multi-font-glyph-ca.patch) (`Q008` + `Q009`): Adds `Compositor::GetTextWidth` + `get_message_layer_width` for dynamic speaker-name underlines (`adv_mw.lua:175`), caches multiple fonts keyed by `font_id` in `GlyphAtlas::Key` so switching fonts never wipes other text layers' glyph UVs, and wires `"/font"` + a per-layer inline font override stack so inline `[font]...[/font]` restores the base font cleanly.

## 6. Hard Rules for Next Session
- **Never** modify, move, or commit any commercial game files.
- Keep all engine modifications on `port/hatsuyuki-sakura` inside `third_party/artemis-compat/` and keep `patches/` in sync.
- Keep `STEPS.md`, `diagnostics/`, `build/`, and `third_party/artemis-compat/` gitignored and scrub any personal/PC-specific paths, usernames, OS build numbers, or local tool versions before committing/pushing.
- Update `project_state.json` and `HANDOFF.md` at the end of every phase.

## 7. Immediate Next Step (Resume Here)
Start **Phase 4** in `PLAN.md` (Standalone Native macOS `.app` Wrapper):
1. Create `app/CMakeLists.txt` embedding `../third_party/artemis-compat` via `add_subdirectory` with `-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`, `-DARTC_AUDIO_BACKEND=APPLE`, `-DARTC_ENABLE_FFMPEG=ON`, `ARTC_BUILD_CLI=OFF`, `ARTC_BUILD_TESTS=OFF`, `ARTC_BUILD_MAC_HOST=OFF`.
2. Implement the Objective-C++/AppKit shell under `app/src/` (16:9 `NSWindow` with Retina HiDPI `convertRectToBacking:` scaling + aspect-ratio letterboxing & exact pointer unprojection, `CVDisplayLink`/vsync loop, native macOS menu bar, read-only game data lookup via CLI/env/`Contents/Resources/game`/bookmark/`NSOpenPanel`, and `~/Library/Application Support/HatsuyukiSakura/` save persistence).
3. Add build-time local icon extraction from `hatsuyuki.exe` → `AppIcon.icns` (gitignored) and `Info.plist.in`, build Release `Hatsuyuki Sakura.app`, ad-hoc codesign, and proceed into Phase 5 QA (including OP/ED `.dat` video playback, save/load, backlog, and pure `arm64` verification).
