---
description: Install or repair quietshot (silent screenshots on Linux/Wayland), then run doctor.
---

Set up `quietshot` so screenshots on this machine are silent (no portal prompt,
no shutter sound, no flash). This is idempotent — safe to run repeatedly.

Do the following:

1. Confirm the environment: `echo "$XDG_SESSION_TYPE $XDG_CURRENT_DESKTOP"`. quietshot
   targets GNOME/Wayland; on other setups it installs what applies and says what it skipped.
2. Run the installer: `"${CLAUDE_PLUGIN_ROOT}/install.sh"` (pass `--consumer NAME` to
   wire just one consumer; omit to wire every detected one).
3. Run `quietshot doctor` and show the user the PASS/WARN/FAIL report.
4. Relay the installer's "what's active when" matrix, emphasizing the two delayed pieces:
   - **Flash suppression** activates only after the user **logs out and back in** (Wayland can't hot-reload GNOME Shell).
   - **Claude Desktop wiring** applies only after a **full restart**: `pkill -f claude-desktop`, then relaunch from the app menu (a tray reopen reuses the old process).
5. If `doctor` reports a FAIL, walk the user through the fix line it printed (most often a
   missing `python-gobject`/`gdk-pixbuf` package, or `~/.local/bin` not on PATH).
