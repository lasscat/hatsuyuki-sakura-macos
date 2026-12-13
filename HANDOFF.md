# Session Handoff Brief (`HANDOFF.md`)

> **Read this file + `project_state.json` first when resuming in a fresh session.**

## 1. Mission
Build a **native Apple Silicon (`arm64`) macOS `.app` port** of **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** on top of [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) with **zero Wine and zero Rosetta 2**.

## 2. Current Status
- **Active Phase:** `completed` (Phases 0–6 complete; zero active blockers).
- **Completed:**
  - **Phase 0:** Verified `arm64` toolchain and Homebrew FFmpeg `pkg-config` discovery, scaffolded workspace, cloned `SIRENA-Core/artemis-compat` at pinned commit `f5b0c73ab23d8403294e73a4a35e0d4d8e3db026`, built `build/artemis-test` with `ARTC_HAS_FFMPEG=1` and `ARTC_AUDIO_BACKEND=APPLE`, and passed 37/37 `ctest` suites.
  - **Phase 1:** Verified all 6 `.pfs` volumes (`23,479` files, auto-derived `pf8` keys), confirmed `[WINDOWS]` is `1920x1080` UTF-8 with 4 languages (`ja`/`en`/`cn`/`tw`) and zero E-mote/PSB assets, probed all 42 `movie/*` files (unobfuscated Microsoft ASF `wmv3` + `wmav2`/`wmapro`/`wmalossless`, plus video-only ED segments) and 54 in-archive Ogg Theora `.ogv` effects, and audited DLL/shader/script hooks.
  - **Phase 2:** Built pure `arm64` `build/artemis-mac/artemis-mac` and `artc`, ran headless smoke + scripted boot tests, and triaged `Q002`, `Q006`, and `Q007`.
  - **Phase 3:** Created isolated branch `port/hatsuyuki-sakura` inside `third_party/artemis-compat/`, resolved `Q002`, `Q006`, `Q007`, `Q008`, and `Q009` with synthetic regression tests, kept `ctest` at **37/37 (100%)**, and exported patches `0001`–`0004`.
  - **Phase 4:** Created standalone native macOS wrapper under `app/`:
    - `app/CMakeLists.txt` embedding `../third_party/artemis-compat` (`DESKTOP_GL`, `APPLE` audio, FFmpeg `ON`, CLI/tests/mac-host `OFF`), producing `build/app/Hatsuyuki Sakura.app` (executable `HatsuyukiSakura`).
    - Objective-C++/AppKit host under `app/src/` (`main.mm`, `AppDelegate.mm`, `EngineHost.mm`, `GameView.mm`, `InputMap.mm`, `Paths.mm`): 16:9 aspect-locked resizable `NSWindow` (1280×720 default or fit-to-screen), Retina HiDPI (`wantsBestResolutionOpenGLSurface = YES` + `convertRectToBacking:`), aspect-preserving letterboxing + exact stage-space pointer unprojection, `CVDisplayLink` 60 Hz frame pacing with occlusion/minimize/hide/sleep pause, native `[dialog]` `NSAlert` support, full macOS menu bar, full keyboard/mouse/scroll-wheel mapping matching `csv.advkey.def`, read-only game data lookup (CLI/`HATSUYUKI_DATA_DIR` → `Contents/Resources/game` → saved bookmark/`NSOpenPanel`), and `0700` save persistence under `~/Library/Application Support/HatsuyukiSakura/`.
    - Build-time local icon extractor `app/scripts/make_icon.sh` (stock macOS `python3` + `sips` + `iconutil`, extracting all 8 32-bit PE icon frames from `hatsuyuki.exe` into gitignored `build/icon/AppIcon.icns`) and `app/Info.plist.in` (`NSHighResolutionCapable = true`, `LSApplicationCategoryType = public.app-category.games`).
    - Built in `Release` mode and ad-hoc codesigned (`codesign --force --deep --sign -` verified valid on disk).
  - **Phase 5:** Completed full QA checklist:
    - **Architecture purity:** `file` and `lipo -archs` confirm pure `arm64` Mach-O executable; all linked Homebrew FFmpeg dylibs confirmed `arm64`; live process verified running natively without Rosetta (`P_TRANSLATED` unset).
    - **Video playback (`Q004`):** Discovered and fixed FFmpeg `format_whitelist` rejecting ASF `.dat` movies via `patches/0005` + synthetic ASF regression in `video_decoder_regressions.cpp` (`37/37` `ctest` passing). Verified decoding of `hatuyuki_op_en.dat` (`wmv3` + `wmav2`), `ed_aya_en.dat` (`wmv3` + `wmapro`), `ed_Segment1.dat` (video-only `wmv3`), and `ef_merry01.dat` (`wmv3` + `wmalossless`).
    - **Gameplay, audio, input, and persistence:** Verified cold launch via `open` and scripted QA through Language Select, Logos, Title Screen (BGM), Chapter 1 dialogue (voices/SE/underlines), Quick Save (`F4`), Backlog (scroll-up `136`), Config (`F10`), and full quit + relaunch persistence (`system.dat`, `save0101.dat`, `save0101.png` in `0700` `~/Library/Application Support/HatsuyukiSakura/`, Load UI `QL` tab thumbnail, and restored Chapter 1 scene) with zero `[ERROR]`/`[WARN]` and zero crash reports.
    - **Hygiene:** Confirmed zero files modified in `<GAME_DIR>` and zero commercial assets or `.icns` tracked in git.
  - **Phase 6 (Polish, Portable Packaging & Broad QA):**
    - **Portable self-contained `.app` packaging (`app/scripts/bundle_dylibs.sh`):** Added idempotent post-build script copying all 16 transitive `arm64` Homebrew FFmpeg/codec dylibs into `Hatsuyuki Sakura.app/Contents/Frameworks/`, rewriting `LC_ID_DYLIB`/`LC_LOAD_DYLIB` to `@loader_path` / `@executable_path/../Frameworks`, stripping `/opt/homebrew`/`/usr/local` rpaths, verifying pure `arm64` + zero Homebrew references (`otool -L`), and deep ad-hoc re-signing (`codesign --verify --deep --strict`).
    - **Engine fixes & regressions (`patches/0006`–`0012`, `37/37` `ctest` passing):**
      - Fixed stacked Config numeric slider readouts (`Q010`, `patches/0006`).
      - Added paired `*_m.ogv` alpha-mask compositing, 0-byte Theora packet handling, extensionless `.ogv` lookup, and `[wait video=...]` (`Q011`, `patches/0007`), visually verified live on `hatuyuki_op_en.dat`, `ed_aya_en.dat`, `ef_ghost01a.ogv`+`_m.ogv`, `ef_scene_black.ogv`+`_m.ogv`, and `mov_avant_title_en`.
      - Added `lytween handler=calllua` natural completion callbacks (`Q012`, `patches/0008`), visually verified animated Config sample text across `en`/`ja`/`cn`/`tw`.
      - Implemented `[file command=delete]` confined to `save_dir_` (`Q013`, `patches/0009`) and omitted ephemeral save-directory thumbnails from checkpoint scenes (`Q014`, `patches/0010`), verified across full Manual Save / Overwrite / Delete / Cold Relaunch / Title Load lifecycle.
      - Cleared stale restored waits in `AsbRunner::Jump`/`JumpTo` (`Q015`, `patches/0011`), verified immediate `F5` Quick Load resume without a phantom click.
      - Implemented command Skip (`F3`, `[skip]`/`[exec command=skip]`) and Ctrl-hold Skip (`keyconfig role=14`) (`Q016`, `patches/0012`), verified live racing through 270+ Chapter 1 lines, 17 standing character sprite assets (`:fg/nm/*`, `:fg/sa/*`), 15 backgrounds, and snow effects with zero `[ERROR]`/`[WARN]`.
    - **macOS Shell QA:** Verified `open "build/app/Hatsuyuki Sakura.app"` launches native `arm64` (no Rosetta `P_TRANSLATED`), quits cleanly on `⌘Q`, and produces zero crash reports in `~/Library/Logs/DiagnosticReports/`.
- **Active Blockers:** None.

## 3. Target Environment & Paths
| Item | Value |
| :--- | :--- |
| Target Platform | macOS on Apple Silicon (`arm64`) |
| Game Folder (**Read-Only**) | `<GAME_DIR>` (user-supplied DRM-free 2024 FHD build; never committed) |
| Target Save Path | `~/Library/Application Support/HatsuyukiSakura/` |
| Required Toolchain | Xcode Command Line Tools, Homebrew (`/opt/homebrew`), `cmake` (≥ 3.16), `ninja`, `pkg-config`, `ffmpeg`, `zlib` |

## 4. Key Upstream `artemis-compat` CMake Facts
- **Audio backend default trap:** `ARTC_AUDIO_BACKEND=AUTO` selects `NULL` on macOS desktop. Always pass **`-DARTC_AUDIO_BACKEND=APPLE`**.
- **Graphics backend default trap:** When embedding `artemis::core` via `add_subdirectory`, `ARTC_GRAPHICS_BACKEND=AUTO` selects `HEADLESS` on macOS. Always pass **`-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`**.
- **FFmpeg discovery:** Uses `pkg-config` (`libavformat libavcodec libavutil libswresample libswscale`). Always set `PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig"` and `-DCMAKE_PREFIX_PATH="/opt/homebrew"`.

## 5. Exported Engine Patches (`patches/` on `port/hatsuyuki-sakura`)
1. [`0001-pack-honor-loose-file-precedence-and-0-byte-loose-to.patch`](patches/0001-pack-honor-loose-file-precedence-and-0-byte-loose-to.patch) (`Q002`): Loose-file precedence before `.pfs` packs + 0-byte loose tombstone semantics neutralizing archived Steam `auth.lua`.
2. [`0002-render-translate-DX9-FX-HLSL-shaders-to-GLSL.patch`](patches/0002-render-translate-DX9-FX-HLSL-shaders-to-GLSL.patch) (`Q006`): Translates all 20 DX9 FX `.hlsl` shaders cleanly for macOS OpenGL 2.1.
3. [`0003-core-select-system.ini-stage-section-matching-active.patch`](patches/0003-core-select-system.ini-stage-section-matching-active.patch) (`Q007`): Selects `[WINDOWS]` `1920x1080` stage dimensions matching `os_id_`.
4. [`0004-text-add-get_message_layer_width-multi-font-glyph-ca.patch`](patches/0004-text-add-get_message_layer_width-multi-font-glyph-ca.patch) (`Q008` + `Q009`): Adds `get_message_layer_width`, multi-font `GlyphAtlas` caching keyed by `font_id`, and inline `[font]...[/font]` restoration.
5. [`0005-video-allow-ASF-demuxer-in-FFmpeg-format_whitelist-f.patch`](patches/0005-video-allow-ASF-demuxer-in-FFmpeg-format_whitelist-f.patch) (`Q004`): Adds `asf` to `VideoDecoder`'s FFmpeg `format_whitelist` for WMV3/WMA `.dat` OP/ED movies + synthetic ASF regression test.
6. [`0006-text-skip-rasterizing-unconfigured-fontinit-font-lay.patch`](patches/0006-text-skip-rasterizing-unconfigured-fontinit-font-lay.patch) (`Q010`): Skips rasterizing unconfigured `fontinit`+`font` layers (`500.ct.tx01`–`03` Config readouts).
7. [`0007-video-support-paired-_m.ogv-alpha-masks-0-byte-Theor.patch`](patches/0007-video-support-paired-_m.ogv-alpha-masks-0-byte-Theor.patch) (`Q011`): Paired `*_m.ogv` alpha-mask compositing, 0-byte Theora packet handling, extensionless `.ogv` resolution, and `[wait video=...]`.
8. [`0008-render-fire-lytween-handler-calllua-callbacks-on-nat.patch`](patches/0008-render-fire-lytween-handler-calllua-callbacks-on-nat.patch) (`Q012`): Fires `lytween handler=calllua` callbacks on natural completion without blocking UI waits.
9. [`0009-save-implement-file-command-delete-confined-to-save-.patch`](patches/0009-save-implement-file-command-delete-confined-to-save-.patch) (`Q013`): Confined `[file command=delete]` inside `save_dir_` for save-slot deletion.
10. [`0010-save-omit-ephemeral-save-directory-thumbnails-from-c.patch`](patches/0010-save-omit-ephemeral-save-directory-thumbnails-from-c.patch) (`Q014`): Omits ephemeral save-directory thumbnail layers from `CaptureScene()` checkpoints.
11. [`0011-script-clear-stale-waits-when-AsbRunner-Jump-transfe.patch`](patches/0011-script-clear-stale-waits-when-AsbRunner-Jump-transfe.patch) (`Q015`): Clears stale restored waits on `AsbRunner::Jump`/`JumpTo` so Quick Load resumes immediately.
12. [`0012-input-implement-command-skip-skip-exec-command-skip-.patch`](patches/0012-input-implement-command-skip-skip-exec-command-skip-.patch) (`Q016`): Implements command Skip (`[skip]`/`[exec command=skip]`) and Ctrl-hold Skip (`role=14`).

## 6. Hard Rules
- **Never** modify, move, or commit any commercial game files or generated `.icns`.
- Keep all engine modifications on `port/hatsuyuki-sakura` inside `third_party/artemis-compat/`, keep `ctest` at 100%, and keep `patches/` in sync (`git format-patch --no-signature`).
- Keep `STEPS.md`, `diagnostics/`, `build/`, `*.icns`, and `third_party/artemis-compat/` gitignored and scrub any personal/host-specific paths or metadata before committing.
