#!/usr/bin/env bash
# quietshot consumer recipe — Claude Desktop (Electron computer-use).
#
# Verbs: name | app-ids | detect | install | uninstall
# Env from the installer: QS_QUIETSHOT_BIN, QS_REAL_LAUNCHER, QS_BINDIR, MARKER,
# QS_BIN_AHEAD.
#
# Why a PATH shim (the hard-won bit): the launcher does
#   exec systemd-run --user --scope -- <electron>
# and a systemd scope inherits the *caller's* env, NOT the systemd-manager env —
# so environment.d / set-environment / ~/.profile do NOT reach the app. A shim
# on ~/.local/bin (ahead of /usr/bin on PATH) that exports COWORK_SCREENSHOT_CMD
# and execs the real launcher is the reliable delivery.
set -euo pipefail

QS_BINDIR="${QS_BINDIR:-$HOME/.local/bin}"
SHIM="$QS_BINDIR/claude-desktop"
DESKTOP="${XDG_DATA_HOME:-$HOME/.local/share}/applications/claude.desktop"
MARKER="${MARKER:-quietshot-managed}"

_real_launcher() {
  if [ -n "${QS_REAL_LAUNCHER:-}" ]; then echo "$QS_REAL_LAUNCHER"; return 0; fi
  local c
  c="$(PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -vxF "$QS_BINDIR" | paste -sd:)" \
       command -v claude-desktop 2>/dev/null || true)"
  if [ -n "$c" ] && [ "$c" != "$SHIM" ]; then echo "$c"; return 0; fi
  for c in /usr/bin/claude-desktop /usr/local/bin/claude-desktop; do
    [ -x "$c" ] && [ "$c" != "$SHIM" ] && { echo "$c"; return 0; }
  done
  return 1
}

_write_desktop_override() {
  local shim="$1" sys="" c
  for c in /usr/share/applications/claude.desktop /usr/local/share/applications/claude.desktop; do
    [ -f "$c" ] && { sys="$c"; break; }
  done
  if [ -e "$DESKTOP" ] && ! grep -q '^X-Quietshot=true' "$DESKTOP" 2>/dev/null; then
    cp -f "$DESKTOP" "$DESKTOP.quietshot-bak"
  fi
  mkdir -p "$(dirname "$DESKTOP")"
  if [ -n "$sys" ]; then
    # Preserve Icon/StartupWMClass/MimeType; rewrite only Exec=, add our marker.
    awk -v ex="Exec=$shim %u" '
      /^Exec=/        { print ex; next }
      /^X-Quietshot=/ { next }
                      { print }
      END             { print "X-Quietshot=true" }
    ' "$sys" > "$DESKTOP"
  else
    cat > "$DESKTOP" <<EOF
[Desktop Entry]
Name=Claude
Comment=Claude AI Desktop Application
Exec=$shim %u
Icon=claude-desktop
Type=Application
Terminal=false
Categories=Network;
MimeType=x-scheme-handler/claude;
StartupWMClass=claude-desktop
X-Quietshot=true
EOF
  fi
  command -v update-desktop-database >/dev/null 2>&1 \
    && update-desktop-database "$(dirname "$DESKTOP")" 2>/dev/null || true
}

case "${1:-}" in
  name)    echo "claude-desktop" ;;
  app-ids) printf '%s\n' claude claude-desktop ;;   # plus '' which the installer always seeds
  detect)  _real_launcher >/dev/null 2>&1 ;;

  install)
    QS_BIN="${QS_QUIETSHOT_BIN:?QS_QUIETSHOT_BIN not set}"
    REAL="$(_real_launcher)" || { echo "  claude-desktop: real launcher not found" >&2; exit 1; }
    [ "$REAL" = "$SHIM" ] && { echo "  claude-desktop: refusing shim->shim loop" >&2; exit 1; }
    mkdir -p "$QS_BINDIR"
    if [ -e "$SHIM" ] && ! grep -q "$MARKER" "$SHIM" 2>/dev/null; then
      cp -f "$SHIM" "$SHIM.quietshot-bak"
      echo "  backed up your existing $SHIM -> $SHIM.quietshot-bak" >&2
    fi
    cat > "$SHIM" <<EOF
#!/usr/bin/env bash
# $MARKER — makes Claude Desktop computer-use captures go through quietshot
# (silent: no prompt/flash/sound). Remove with: quietshot uninstall
export COWORK_SCREENSHOT_CMD="$QS_BIN cu-capture {FILE} {X} {Y} {W} {H}"
exec "$REAL" "\$@"
EOF
    chmod +x "$SHIM"
    _write_desktop_override "$SHIM"
    echo "  shim: $SHIM -> $REAL"
    [ "${QS_BIN_AHEAD:-0}" = 1 ] || \
      echo "  note: $QS_BINDIR isn't ahead of /usr/bin on PATH; relying on the .desktop override" >&2
    echo "  → fully restart Claude Desktop to apply: pkill -f claude-desktop ; then relaunch"
    ;;

  uninstall)
    if [ -f "$SHIM" ] && grep -q "$MARKER" "$SHIM" 2>/dev/null; then rm -f "$SHIM"; fi
    [ -f "$SHIM.quietshot-bak" ] && mv -f "$SHIM.quietshot-bak" "$SHIM" || true
    if [ -f "$DESKTOP" ] && grep -q '^X-Quietshot=true' "$DESKTOP" 2>/dev/null; then rm -f "$DESKTOP"; fi
    [ -f "$DESKTOP.quietshot-bak" ] && mv -f "$DESKTOP.quietshot-bak" "$DESKTOP" || true
    command -v update-desktop-database >/dev/null 2>&1 \
      && update-desktop-database "$(dirname "$DESKTOP")" 2>/dev/null || true
    ;;

  *) echo "usage: claude-desktop.sh {name|app-ids|detect|install|uninstall}" >&2; exit 2 ;;
esac
