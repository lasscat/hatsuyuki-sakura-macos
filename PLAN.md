# Hatsuyuki Sakura (2024 FHD) — Native Apple Silicon macOS Port Plan

> **Target:** Pure `arm64` native macOS `.app` bundle for *Hatsuyuki Sakura* (2024 FHD, DRM-Free, Artemis Engine) built on [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) — **zero Wine, zero Rosetta 2**.
>
> **Game Data (Read-Only, User-Supplied):** `<GAME_DIR>` (never committed or modified)  
> **Status:** Planning complete; ready to begin **Phase 0**.

---

## Architecture & Engineering Principles

1. **Zero Commercial Assets in Repo:** The user's local game directory (`<GAME_DIR>`) is strictly **read-only**. Never modify, overwrite, or commit any `.pfs`, `.exe`, `.dll`, `.dat`, or extracted commercial files.
2. **Clean Upstream Isolation:** Clone `SIRENA-Core/artemis-compat` into `third_party/artemis-compat/`. Keep `origin/main` pristine; develop any required game-specific engine fixes on a dedicated local branch (`port/hatsuyuki-sakura`) and export clean patch series to `patches/` with accompanying synthetic regression tests so upstream pulls/rebases stay painless.
3. **Evidence-First Compatibility:** Do not assume script layouts, archive keys, shader subsets, movie codecs, or runtime compatibility until verified by `artc`, `ffprobe`, and actual `artemis-mac` runs against the local game folder.
4. **Pure ARM64 Native Stack:**
   - **Core:** `artemis::core` (C++17, vendored Lua 5.1.5, zlib, optional FFmpeg video decoding).
   - **Audio:** Native Apple `AudioUnit` / AUHAL backend (`-DARTC_AUDIO_BACKEND=APPLE`, linking `AVFoundation`, `CoreAudio`, `AudioToolbox`, `Foundation`). *Note: upstream `AUTO` selects `NULL` on macOS desktop, so `APPLE` must be passed explicitly.*
   - **Graphics:** Start with upstream `DESKTOP_GL` (`-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`, Cocoa + OpenGL 2.1 compatibility mapping in `artemis-mac` / `artemis::core`) for fast baseline bring-up; evaluate ANGLE (`-DARTC_GRAPHICS_BACKEND=GLES` + Metal-backed `libEGL`/`libGLESv2`, following the `amakano3-macos` pattern) in Phase 3/4 if OpenGL 2.1 on macOS exhibits shader, HiDPI, or driver issues.
   - **Host Shell (Phase 4):** Lightweight Objective-C++ / AppKit `.app` bundle embedding `artemis::core` via CMake `add_subdirectory`.

### Planned Workspace Directory Layout

```text
<WORKSPACE_ROOT>/
├── PLAN.md                      # This master porting plan
├── HANDOFF.md                   # Session continuation brief
├── project_state.json           # Machine-readable milestone & quirk state
├── README.md                    # Public repository overview
├── .gitignore                   # Excludes game files, builds, diagnostics, saves
├── third_party/
│   └── artemis-compat/          # Upstream SIRENA-Core/artemis-compat checkout
├── patches/                     # Isolated git-format-patch series vs upstream
├── diagnostics/                 # Phase 1–3 recon dumps, logs, PNG snapshots (gitignored)
├── app/                         # Phase 4 native Objective-C++/AppKit .app wrapper
│   ├── CMakeLists.txt
│   ├── Info.plist.in
│   ├── resources/               # Generated .icns (built locally from game exe, gitignored)
│   └── src/                     # AppDelegate, Metal/GL View, SavePath, Menus
└── build/                       # Out-of-source CMake build trees (gitignored)
    ├── artemis-test/            # Phase 0 headless + ctest + artc
    ├── artemis-mac/             # Phase 2 artemis-mac + FFmpeg + Apple AudioUnit
    └── app/                     # Phase 4 Hatsuyuki Sakura.app
```

---

## Target Prerequisites & Game Build Overview

- **Host Requirements:** macOS on Apple Silicon (`arm64`), Xcode Command Line Tools, Homebrew (`/opt/homebrew`), CMake (≥ 3.16), Ninja, `pkg-config`, FFmpeg, and `zlib` (macOS SDK or Homebrew).
- **Expected DRM-Free 2024 FHD Game Layout (Read-Only):**
  - Executable & Windows runtime DLLs (`hatsuyuki.exe`, `artemissteam64.dll`, `steam_api64.dll`, `iarsys64.dll`, `d3dcompiler_47.dll`).
  - Archive chain (`hatsuyuki.pfs`, `.000`, `.001`, `.010`, `.011`, `.012` — note the non-contiguous gap `.001` → `.010`, which must be verified against `PackManager`).
  - Loose override (`system/extend/auth.lua`, 0 bytes — verify loose-file precedence for empty overrides).
  - External movies directory (`movie/*.dat`, multi-language variants — container/codec format uninspected until Phase 1).

---

## Phased Porting Plan

### Phase 0: Workspace & Toolchain Setup
**Goal:** Establish a reproducible, clean workspace, clone `SIRENA-Core/artemis-compat`, verify all toolchain dependencies (including Homebrew FFmpeg via `pkg-config`), and confirm upstream synthetic regression tests pass natively on `arm64`.

**Key Activities:**
1. Initialize workspace hygiene (`.gitignore`, `diagnostics/`, `patches/`, `third_party/`).
2. Confirm Xcode Command Line Tools, Homebrew `cmake`, `ninja`, `pkg-config`, `ffmpeg`, and `zlib` (macOS SDK or Homebrew).
3. Clone `https://github.com/SIRENA-Core/artemis-compat.git` into `third_party/artemis-compat` and record the pinned upstream commit SHA in `project_state.json`.
4. Configure and build the upstream test + CLI target (`ARTC_BUILD_TESTS=ON`, `ARTC_BUILD_CLI=ON`, `ARTC_ENABLE_FFMPEG=ON`, `ARTC_AUDIO_BACKEND=APPLE`, `PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`).
   - Verify during CMake configure & compile that `ARTC_HAS_FFMPEG=1` is enabled and all FFmpeg decoder sources compile cleanly against the installed Homebrew FFmpeg headers.
5. Run `ctest` on the test build tree and verify 100% pass rate plus `file` confirms `arm64` Mach-O binaries.

**Exit Criteria:**
- `third_party/artemis-compat` cloned and pinned SHA recorded.
- `artc` built as pure `arm64` Mach-O binary.
- `ARTC_HAS_FFMPEG=1` confirmed in CMake cache/configure output (or any FFmpeg API compatibility issue triaged).
- All upstream `ctest` suites pass (`100%`).

---

### Phase 1: Game Asset Reconnaissance (Read-Only)
**Goal:** Thoroughly inventory the game's archive structure, encryption/keys, config files, scripts, shaders, audio/video codecs, and Windows DLL hooks using `artc` and standard inspection tools without modifying any game file.

**Key Activities:**
1. **Archive & Patch Chain Inspection:**
   - Test `artc verify` and `artc list` on `hatsuyuki.pfs` and each patch volume (`.000`, `.001`, `.010`, `.011`, `.012`).
   - Confirm whether automatic `pf8` key derivation succeeds or whether a custom key/format is used.
   - Verify whether `PackManager` discovers non-contiguous patch volumes (`.010`, `.011`, `.012` after `.001`) or stops scanning at `.002`.
2. **Configuration & Startup Chain:**
   - Extract/print `system.ini` (and any platform sections: `[WINDOWS]`, `[ANDROID]`, etc.) via `artc ini`.
   - Inspect `system/init.lua`, `system/first.iet`, `system/extend/*`, and font configuration (TTF/OTF paths, encoding, language selector hooks).
   - Check the role of loose 0-byte `system/extend/auth.lua` vs any archived `system/extend/auth.lua`.
3. **Media & Asset Format Audit:**
   - Inspect `movie/*.dat` headers using `file`, `xxd`, and `ffprobe` (confirm container/codec or obfuscated header).
   - Inspect audio formats inside `.pfs` (Ogg Vorbis, Opus, WAV, etc.) and image/animation formats (PNG, JPG, IPT, E-mote PSB/MDF).
4. **Custom Extensions & Shaders Audit:**
   - Search inspected Lua scripts for `artemissteam64.dll`, `steam_api64.dll`, `iarsys64.dll`, `e:dll`, `lyshader`, HLSL files, custom Lua C modules, and Windows-only path or registry calls.
   - Save all reconnaissance summaries locally under `diagnostics/phase1/` (gitignored; never commit commercial scripts/assets).

**Exit Criteria:**
- Complete asset inventory recorded in `project_state.json` (`discovered_quirks`) and local `diagnostics/phase1/recon_report.md`.
- Every potential compatibility risk (patch numbering gap, Steam/iarsys DLL calls, movie `.dat` format, fonts, shaders, E-mote usage) is explicitly confirmed or ruled out with evidence.

---

### Phase 2: Baseline Boot via `artemis-mac`
**Goal:** Build and run the upstream Cocoa/OpenGL test host (`artemis-mac`) with FFmpeg + Apple AudioUnit enabled against `<GAME_DIR>`, capturing concrete runtime evidence (logs + PNG snapshots) of everything that works and everything that fails.

**Key Activities:**
1. Configure and build `artemis-mac` with:
   - `-DARTC_BUILD_MAC_HOST=ON`
   - `-DARTC_AUDIO_BACKEND=APPLE`
   - `-DARTC_ENABLE_FFMPEG=ON`
   - `PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`
   - Verify `otool -L` shows Homebrew FFmpeg dylibs linked and `file` shows pure `arm64`.
2. **Headless Smoke Test First (`artc drive`):**
   - Run `artc drive` against `hatsuyuki.pfs` (`--os windows`) to catch early Lua/pack/INI errors deterministically in stdout/stderr.
3. **Interactive & Scripted Visual Boot (`artemis-mac`):**
   - Launch `artemis-mac` pointing at `<GAME_DIR>` with `--os windows`, isolated `--save-dir`, and scripted `--snapshot` captures to `diagnostics/phase2/`.
   - Capture full stdout/stderr logs locally to `diagnostics/phase2/boot.log`.
4. **Bug Triage Matrix:**
   - Catalog every crash, missing Lua API, DLL stub requirement, missing patch volume, font/text rendering glitch, shader compilation error, movie decode failure, audio glitch, or input mismatch into `project_state.json` (`blockers` & `discovered_quirks`) with exact log line references and frame numbers.

**Exit Criteria:**
- `artemis-mac` built as pure `arm64` with FFmpeg + Apple AudioUnit active.
- Baseline boot logs and screenshots saved locally in `diagnostics/phase2/`.
- Prioritized, reproducible defect list established for Phase 3.

---

### Phase 3: Game-Specific Compatibility Fixes
**Goal:** Resolve all Phase 2 blockers cleanly on an isolated patch branch of `third_party/artemis-compat` until the game boots cleanly through logos, OP movie, title screen, new game, dialogue/voices, backlog, config, and save/load in `artemis-mac`.

**Key Activities:**
1. Create a dedicated local branch inside `third_party/artemis-compat` (`port/hatsuyuki-sakura`).
2. Fix defects iteratively in priority order (**only implementing what Phase 1/2 evidence requires**):
   - **Pack loading:** Patch chain discovery (if `.010/.011/.012` gap is skipped) and loose empty-file override semantics (`system/extend/auth.lua`).
   - **FFmpeg / Video:** FFmpeg API compatibility, `.dat` movie demuxing/extension resolution, or alpha-mask video compositing if present.
   - **Lua / DLL Bridges:** Graceful no-op stubs or native equivalents for `artemissteam64.dll` / `iarsys64.dll` calls if invoked by scripts.
   - **Fonts & Multi-Language Text:** Ensure CJK/Latin fallback fonts and FHD (1920x1080) glyph layout render accurately without clipping or mojibake.
   - **Rendering / Shaders:** Fix any GLSL desktop-GL translation issues, FBO/mask compositing glitches, or evaluate switching to ANGLE (`ARTC_GRAPHICS_BACKEND=GLES` over Metal) if macOS OpenGL 2.1 hits hard limits.
   - **Audio & Input:** Verify AudioUnit sample rate / channel mixing, mouse hover/click coordinates at FHD/Retina, scroll-wheel backlog, and keyboard shortcuts (`Ctrl` skip, `Space`/`Enter` advance, `Esc`/Right-click menu).
3. For every engine fix:
   - Add a minimal synthetic unit/regression test under `third_party/artemis-compat/tests/` where practical.
   - Re-run `ctest` to guarantee zero upstream regressions.
   - Export clean patch files to `patches/0001-*.patch` via `git format-patch`.

**Exit Criteria:**
- Game reaches title screen, plays OP movie + BGM/voice/SE, starts New Game, advances dialogue, opens backlog/config, and saves/loads reliably in `artemis-mac`.
- `ctest` passes 100%.
- All engine modifications are committed cleanly on `port/hatsuyuki-sakura` and exported to `patches/`.

---

### Phase 4: Standalone Native macOS `.app` Wrapper
**Goal:** Build a self-contained, polished native macOS application bundle (`Hatsuyuki Sakura.app`) embedding `artemis::core` via CMake `add_subdirectory`, following the clean `amakano3-macos` architecture without shipping any commercial assets in source control.

**Key Activities:**
1. **CMake Project (`app/CMakeLists.txt`):**
   - Embed `../third_party/artemis-compat` via `add_subdirectory` with:
     - `ARTC_BUILD_CLI=OFF`
     - `ARTC_BUILD_TESTS=OFF`
     - `ARTC_BUILD_MAC_HOST=OFF`
     - `ARTC_GRAPHICS_BACKEND=DESKTOP_GL` (or `GLES` + ANGLE if selected in Phase 3)
     - `ARTC_AUDIO_BACKEND=APPLE`
     - `ARTC_ENABLE_FFMPEG=ON`
   - Define `MACOSX_BUNDLE` target `HatsuyukiSakura` linking `artemis::core` + Cocoa / OpenGL (or Metal/ANGLE) / QuartzCore.
   - Configure `@rpath` / FFmpeg dylib resolution and ad-hoc codesign (`codesign --force --deep --sign -`) for Apple Silicon execution.
2. **Native Objective-C++ / AppKit Shell (`app/src/`):**
   - **Window & Retina (HiDPI) Scaling:** `NSWindow` sized to 16:9 (1280x720 default or 1920x1080 fit-to-screen) with `wantsBestResolutionOpenGLSurface = YES` (or Metal layer `contentsScale`), accurate backing-store viewport sizing (`convertRectToBacking:`), and aspect-ratio-preserving letterboxing (`SIDECUT`/pillarbox) with exact pointer coordinate unprojection.
   - **Frame Pacing:** `CVDisplayLink` / `CADisplayLink` or high-precision vsync-aligned frame loop pausing cleanly when occluded/backgrounded.
   - **Native macOS Menu Bar:** Standard macOS application menu (`About`, `Hide`, `Quit` `⌘Q`), `View` menu (`Toggle Full Screen` `⌃⌘F`, window size presets `720p`/`1080p`), `File` menu (`Open Save Folder in Finder`, `Select Game Data Folder…`), and `Help` menu.
   - **Game Data Resolution:** Locate read-only game data cleanly without forcing copies into git — support (in precedence order): (a) CLI arg / `HATSUYUKI_DATA_DIR` env var, (b) `Contents/Resources/game` symlink or local bundled folder, (c) saved user bookmark / `NSOpenPanel` prompt on first launch.
   - **Native macOS Save Path:** Direct all Artemis saves, global config (`BOWG`/ARCV), and screenshots to `~/Library/Application Support/HatsuyukiSakura/` (auto-created with `0700` permissions), never writing into the read-only game folder or `.app` bundle.
3. **App Identity & Icon:**
   - Extract the application icon locally from `hatsuyuki.exe` and build `AppIcon.icns` via `iconutil` at build time (gitignored).
   - Configure `Info.plist` (`CFBundleIdentifier`, `CFBundleDisplayName` = `Hatsuyuki Sakura`, `NSHighResolutionCapable` = `YES`, `LSMinimumSystemVersion`, `LSApplicationCategoryType` = `public.app-category.games`).

**Exit Criteria:**
- `build/app/Hatsuyuki Sakura.app` builds cleanly in Release mode via CMake/Ninja.
- Launches directly from Finder / `open` with custom icon, macOS menu bar, Retina crispness, and native `~/Library/Application Support/HatsuyukiSakura/` persistence.

---

### Phase 5: Verification & QA Checklist
**Goal:** Perform structured end-to-end verification of functionality, performance, audio/video fidelity, persistence, and pure Apple Silicon (`arm64`) binary compliance.

**Verification Matrix:**
- [ ] **Architecture Purity:**
  - `file "build/app/Hatsuyuki Sakura.app/Contents/MacOS/HatsuyukiSakura"` reports `Mach-O 64-bit executable arm64` (no `x86_64` slice).
  - `otool -L` confirms all linked dylibs are `arm64` (`/usr/lib`, `/System/Library`, `/opt/homebrew`, or `@executable_path/../Frameworks`).
  - Activity Monitor shows **Kind: Apple** (zero Rosetta 2, zero Wine).
- [ ] **Boot & Title Screen:** Clean cold launch, studio logos, title screen animation, menu hover/click hitboxes, language switch (if supported by the FHD build).
- [ ] **Video Playback:** OP movie and at least one ED movie from `movie/*.dat` play with audio/video sync, smooth framerate, and clean skip/interrupt handling.
- [ ] **Audio Subsystem:** BGM looping/crossfade, voice playback & lip-sync/cut-off on advance, UI & scene SE, volume sliders, mute on app hide/minimize (verify expected behavior), zero AudioUnit crackles/underruns.
- [ ] **Gameplay & UI Systems:** New Game dialogue progression, text rendering/line wrapping/ruby/outlines, auto-mode, skip-mode, backlog scroll & voice replay, CG/Music/Scene gallery (if accessible).
- [ ] **Save / Load Persistence:** Quick Save / Quick Load and manual Save slots write atomically to `~/Library/Application Support/HatsuyukiSakura/`, survive full app quit & relaunch, and include valid thumbnails.
- [ ] **Windowing & macOS Integration:** Native fullscreen toggle (`⌃⌘F`), window resize with aspect ratio lock, Retina HiDPI scaling on built-in/external display, sleep/wake & app focus switching without audio hang or black screen, clean `⌘Q` exit without crash reports.
- [ ] **Repository Cleanliness:** `git status` confirms zero commercial game files, extracted assets, saves, or large binaries are tracked.

---

## Risk Register & Mitigation Strategy

| Risk | Likelihood | Impact | Mitigation |
| :--- | :---: | :---: | :--- |
| Non-contiguous `.pfs` patch numbering (`.000, .001, .010, .011, .012`) skipped by `PackManager` | High | High | Verify in Phase 1/2 immediately; patch `PackManager` to scan directory for all matching `<base>.pfs.<digits>` sorted numerically. |
| Modern Homebrew FFmpeg API breaking changes vs `artemis-compat` | Medium | High | Test compile in Phase 0; apply minimal `#if LIBAVCODEC_VERSION_MAJOR` compatibility patch if needed. |
| `movie/*.dat` uses obfuscated header or non-standard codec | Medium | Medium | Inspect headers via `xxd`/`ffprobe` in Phase 1 before guessing; handle header unmasking or demuxing cleanly in Phase 3. |
| Lua calls into `artemissteam64.dll` / `iarsys64.dll` | Medium | Medium | Audit Lua scripts in Phase 1; provide clean no-op/compat Lua stubs if required. |
| Empty loose `system/extend/auth.lua` ignored or mishandled | Medium | Medium | Confirm loose-file precedence in `PackManager` (0-byte loose file must override packed file rather than falling back). |
| macOS deprecated OpenGL 2.1 driver quirks / shader failures | Medium | Medium | Start with `DESKTOP_GL` for fast iteration; keep ANGLE (`GLES` over Metal) as clean Phase 3/4 fallback architecture. |
