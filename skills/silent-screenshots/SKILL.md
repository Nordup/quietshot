---
name: silent-screenshots
description: >-
  Use on Linux / GNOME / Wayland when capturing the desktop screen unattended —
  taking a screenshot without a "Share Screen" portal prompt, a camera-shutter
  sound, or a screen flash (e.g. for computer-use or automation). Provides the
  tool-agnostic `quietshot` CLI (`quietshot OUT.png [X Y W H]`) plus a one-time
  setup. Triggers: a permission/Share-Screen dialog on every capture, a shutter
  sound when capturing, the screen flashing when capturing, or "can't take
  screenshots unattended/headless on Wayland".
---

# Silent screenshots on Linux/Wayland (quietshot)

`quietshot` takes a desktop screenshot on GNOME/Wayland with **no portal prompt,
no shutter sound, and no screen flash** — the three things that otherwise break
unattended/automated capture. It's a tool-agnostic CLI; Claude Desktop, the
Claude CLI, and other AI tools are all just consumers of it.

## 1. Gate — is this the right environment?

```bash
echo "$XDG_SESSION_TYPE $XDG_CURRENT_DESKTOP"
```
quietshot targets **GNOME / Wayland**. On other Wayland desktops it still removes
the prompt + sound but not the flash; on X11 captures don't prompt anyway. If
this isn't GNOME/Wayland, say so and stop.

## 2. Is it installed? If not, install it.

```bash
command -v quietshot && quietshot doctor
```
If `quietshot` is missing, run the installer (idempotent) and re-check:
```bash
"${CLAUDE_PLUGIN_ROOT:-.}/install.sh"     # or: /quietshot-setup
quietshot doctor
```
`doctor` prints PASS/WARN/FAIL per piece and ends with a live capture self-test.

## 3. Capture

```bash
quietshot shot.png             # full desktop (all monitors)
quietshot shot.png 1920 0 1920 1080   # a region: X Y W H in full-desktop pixels
```
Then read the PNG back. Exit 0 = success; errors go to stderr.

## 4. Wiring Claude Desktop (computer-use) — and the gotcha that wastes time

Claude Desktop's computer-use reads `COWORK_SCREENSHOT_CMD`; the installer points
it at `quietshot` via a `~/.local/bin/claude-desktop` **shim** (a systemd scope
inherits the *caller's* env, so `environment.d` does NOT reach the app — the shim
is the reliable delivery). After installing, **fully restart** the app:
```bash
pkill -f claude-desktop   # then relaunch from the app menu
```
A tray "reopen" reuses the old process and won't pick it up.

Named profiles (`--profile=NAME`) launch from their own `.desktop` entry that
bypasses the shim, so they aren't wired — note this if the user runs a named
profile.

**Do not** verify the wiring by reading `/proc/<pid>/environ` — Electron scrambles
that memory, so it will falsely show the var missing. Verify with `quietshot
doctor`, the app's own log line `captured via COWORK_SCREENSHOT_CMD`, or just take
a shot.

## 5. Add another AI tool as a consumer

```bash
quietshot grant <app-id>      # let that tool's portal identity capture silently
```
Then point that tool's screenshot-command override at
`quietshot {FILE} {X} {Y} {W} {H}`. (Copy `share/consumers/generic.sh.template`
to add it permanently.)

## When a capture misbehaves

Run `quietshot doctor` — it pinpoints which piece is off (PATH, permission,
extension not yet loaded, app not restarted) and how to fix it. After installing
the flash extension, it only takes effect once you **log out and back in**
(Wayland can't hot-reload the shell).
