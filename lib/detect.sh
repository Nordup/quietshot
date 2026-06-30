#!/usr/bin/env bash
# quietshot — environment detection (sourced by installer.sh). Sets QS_* globals;
# never crashes, never assumes — every consequential fact is probed per-machine.

qs_detect_session() {
  QS_SESSION="${XDG_SESSION_TYPE:-}"
  if [ -z "$QS_SESSION" ]; then
    if [ -n "${WAYLAND_DISPLAY:-}" ]; then QS_SESSION=wayland
    elif [ -n "${DISPLAY:-}" ]; then QS_SESSION=x11; fi
  fi
  QS_DESKTOP="${XDG_CURRENT_DESKTOP:-}"
  case "${QS_DESKTOP^^}" in *GNOME*) QS_IS_GNOME=1 ;; *) QS_IS_GNOME=0 ;; esac
  [ "$QS_SESSION" = wayland ] && QS_IS_WAYLAND=1 || QS_IS_WAYLAND=0
}

qs_detect_deps() {
  QS_PY_OK=0
  if command -v python3 >/dev/null 2>&1 && python3 - <<'PY' >/dev/null 2>&1
import gi
gi.require_version("Gio", "2.0"); gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gio, GdkPixbuf  # noqa
PY
  then QS_PY_OK=1; fi
  command -v gdbus            >/dev/null 2>&1 && QS_HAS_GDBUS=1    || QS_HAS_GDBUS=0
  command -v gsettings        >/dev/null 2>&1 && QS_HAS_GSETTINGS=1 || QS_HAS_GSETTINGS=0
  command -v gnome-extensions >/dev/null 2>&1 && QS_HAS_GNOMEEXT=1  || QS_HAS_GNOMEEXT=0
}

qs_detect_theme() {
  QS_THEME="$(gsettings get org.gnome.desktop.sound theme-name 2>/dev/null | tr -d "'\"")"
  [ -z "$QS_THEME" ] && QS_THEME=freedesktop
}

qs_detect_shell_major() {
  QS_SHELL_MAJOR="$(gnome-shell --version 2>/dev/null | grep -oE '[0-9]+' | head -1)"
  [ -z "$QS_SHELL_MAJOR" ] && QS_SHELL_MAJOR=0
}

# 1 if ~/.local/bin appears in $PATH strictly before /usr/bin (the shim's
# interception depends on this; it is the #1 silent-failure mode, so we check).
qs_detect_path_ahead() {
  QS_BIN_AHEAD=0
  local p IFS=:
  for p in $PATH; do
    [ "$p" = "$HOME/.local/bin" ] && { QS_BIN_AHEAD=1; break; }
    [ "$p" = "/usr/bin" ] && break
  done
}

# Resolve the GENUINE claude-desktop launcher, never our own shim (loop guard).
# Prints the path on stdout; returns non-zero if Claude Desktop isn't installed.
qs_real_claude_desktop() {
  local shim="$HOME/.local/bin/claude-desktop" c
  # PATH lookup with our bin dir removed, so we can't resolve to the shim.
  c="$(PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -vxF "$HOME/.local/bin" | paste -sd:)" \
       command -v claude-desktop 2>/dev/null || true)"
  if [ -n "$c" ] && [ "$c" != "$shim" ] && [ -x "$c" ]; then echo "$c"; return 0; fi
  for c in /usr/bin/claude-desktop /usr/local/bin/claude-desktop; do
    [ -x "$c" ] && [ "$c" != "$shim" ] && { echo "$c"; return 0; }
  done
  return 1
}
