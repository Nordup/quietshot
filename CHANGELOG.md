# Changelog

All notable changes to quietshot are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/); this project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Multi-monitor computer-use capture: `quietshot cu-capture FILE X Y W H` promotes a
  whole-monitor-at-origin grab (Claude Desktop's default full-screen request) to the
  full multi-monitor desktop, while passing `zoom`/sub-region requests through
  unchanged. The Claude Desktop recipe now wires `COWORK_SCREENSHOT_CMD` through
  `cu-capture`, so computer-use screenshots span every monitor.

## [1.0.0] - 2026-07-01

### Added
- Tool-agnostic `quietshot` CLI: silent desktop capture on GNOME/Wayland via the
  freedesktop Screenshot portal + GdkPixbuf crop, with atomic PNG writes.
  `quietshot OUT.png [X Y W H]` plus `doctor`, `grant`, `install`, `uninstall`.
- Idempotent installer with `doctor` (PASS/WARN/FAIL + live self-test) and clean
  `uninstall`. One engine behind `./install.sh`, `quietshot install`, and
  `/quietshot-setup`.
- Silence the shutter sound (user sound-theme override) and the screen flash
  (GNOME Shell extension `noscreenshotflash@quietshot.local`).
- Pre-seed the Screenshot portal permission so even the first capture is silent.
- Consumer recipes (recipes-as-data): Claude Desktop (`COWORK_SCREENSHOT_CMD`
  shim + `.desktop` override), Claude CLI, and a generic template.
- Claude Code plugin: the `silent-screenshots` skill + `/quietshot-setup` command.
- Ships the proven 4 KB silent Ogg/Vorbis (with an embedded base64 fallback), so
  installation needs no audio-generation toolchain.
