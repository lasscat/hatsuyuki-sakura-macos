# Hatsuyuki Sakura — Native Apple Silicon macOS Port

A native **Apple Silicon (`arm64`) macOS `.app` port** project for **Hatsuyuki Sakura (2024 FHD, DRM-Free, Artemis Engine)** built on [`SIRENA-Core/artemis-compat`](https://github.com/SIRENA-Core/artemis-compat) (`artemis::core`) — with **zero Wine** and **zero Rosetta 2**.

> **Legal / Asset Notice:** This repository contains **zero** commercial game assets, scripts, executables, keys, or extracted media. You must supply your own legally obtained DRM-free 2024 FHD Windows copy of the game locally.

## Project Documents

- **[PLAN.md](PLAN.md)** — Phased engineering plan (Phases 0–5), architecture principles, upstream patch isolation strategy, risk register, and verification checklist.
- **[HANDOFF.md](HANDOFF.md)** — Concise continuation brief for resuming work across sessions.
- **[project_state.json](project_state.json)** — Machine-readable milestone, quirk, and blocker tracker.

## Target Architecture

- **Engine Core:** `artemis::core` (`SIRENA-Core/artemis-compat`, C++17, vendored Lua 5.1.5, zlib, optional FFmpeg video decoding).
- **Audio:** Native Apple `AudioUnit` / AUHAL backend (`-DARTC_AUDIO_BACKEND=APPLE`).
- **Graphics:** Upstream `DESKTOP_GL` (`-DARTC_GRAPHICS_BACKEND=DESKTOP_GL`) for baseline bring-up, with ANGLE (`GLES` over Metal) as an optional fallback if required.
- **Native Shell:** Lightweight Objective-C++ / AppKit `.app` bundle embedding `artemis::core` via CMake `add_subdirectory`, with Retina scaling, native menu bar, and save persistence in `~/Library/Application Support/HatsuyukiSakura/`.
