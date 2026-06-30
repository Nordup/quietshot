#!/usr/bin/env bash
# quietshot — the single install engine behind ./install.sh, `quietshot install`,
# and /quietshot-setup. Verbs: install | uninstall | doctor.
#
# Sourceable: when SOURCED it only defines functions (so consumer recipes can
# reuse helpers); when EXECUTED it runs qs_main "$@".
set -euo pipefail

QS_SELF="$(readlink -f "${BASH_SOURCE[0]}")"
QS_LIB="$(dirname "$QS_SELF")"
QS_SRCROOT="$(dirname "$QS_LIB")"          # checkout or installed prefix (has bin/src/lib/share)

QS_PREFIX="${QS_PREFIX:-${XDG_DATA_HOME:-$HOME/.local/share}/quietshot}"
QS_BINDIR="${QS_BINDIR:-$HOME/.local/bin}"
QS_EXT_UUID="noscreenshotflash@quietshot.local"
QS_EXT_DIR="${QS_EXT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$QS_EXT_UUID}"
MARKER="quietshot-managed"

# ---------- logging ----------
_qs_c() { [ -t 1 ] && printf '\033[%sm' "$1" || true; }
qs_head() { printf '\n%s%s%s\n' "$(_qs_c 1)" "$*" "$(_qs_c 0)"; }
qs_pass() { printf '  %s✓%s %s\n' "$(_qs_c 32)" "$(_qs_c 0)" "$*"; }
qs_info() { printf '    %s\n' "$*"; }
qs_warn() { printf '  %s!%s %s\n' "$(_qs_c 33)" "$(_qs_c 0)" "$*" >&2; }
qs_err()  { printf '  %s✗%s %s\n' "$(_qs_c 31)" "$(_qs_c 0)" "$*" >&2; }

# shellcheck source=detect.sh
source "$QS_LIB/detect.sh"
# shellcheck source=manifest.sh
source "$QS_LIB/manifest.sh"

# ---------- install steps ----------

# Resolve a src/ helper by name: installed prefix first, then the checkout — so
# uninstall still works from a partial install or a fresh checkout.
qs_pyhelper() {
  if [ -f "$QS_PREFIX/src/$1" ]; then echo "$QS_PREFIX/src/$1"
  elif [ -f "$QS_SRCROOT/src/$1" ]; then echo "$QS_SRCROOT/src/$1"
  else return 1; fi
}

qs_copy_runtime() {
  if [ "$QS_SRCROOT" = "$QS_PREFIX" ]; then qs_pass "running from install prefix"; return 0; fi
  mkdir -p "$QS_PREFIX"
  local d
  for d in bin src lib share; do
    [ -d "$QS_SRCROOT/$d" ] || continue
    command rm -rf "$QS_PREFIX/$d.new" "$QS_PREFIX/$d"
    command cp -a "$QS_SRCROOT/$d" "$QS_PREFIX/$d.new"
    command mv "$QS_PREFIX/$d.new" "$QS_PREFIX/$d"
  done
  chmod +x "$QS_PREFIX/bin/quietshot" "$QS_PREFIX/lib/installer.sh" 2>/dev/null || true
  qs_pass "runtime installed at $QS_PREFIX"
}

qs_link_cli() {
  mkdir -p "$QS_BINDIR"
  local link="$QS_BINDIR/quietshot" tgt="$QS_PREFIX/bin/quietshot"
  if [ -L "$link" ] || [ ! -e "$link" ]; then
    ln -sfn "$tgt" "$link"; qs_pass "CLI: $link -> $tgt"
  elif grep -q "$MARKER" "$link" 2>/dev/null; then
    command cp -f "$tgt" "$link"; qs_pass "CLI: refreshed $link"
  else
    qs_warn "$link exists and isn't ours — leaving it; put $tgt on your PATH manually."
  fi
  [ "${QS_BIN_AHEAD:-0}" = 1 ] || qs_warn "$QS_BINDIR is not ahead of /usr/bin on PATH — the Claude Desktop shim may not intercept (doctor will flag it)."
}

qs_install_sound() {
  local out p n=0
  out="$(python3 "$QS_PREFIX/src/soundtheme.py" install 2>/dev/null || true)"
  if [ -n "$out" ]; then
    # record each written path so uninstall removes exactly these, even if the
    # user later switches sound theme (re-deriving the theme would miss them).
    while IFS= read -r p; do [ -n "$p" ] && { qs_manifest_add sound "$p"; n=$((n + 1)); }; done <<< "$out"
  fi
  qs_pass "silent shutter override installed (theme: $(python3 "$QS_PREFIX/src/soundtheme.py" theme 2>/dev/null))"
  [ "$n" -gt 0 ] && qs_info "$n sound file(s) written" || true
  return 0
}

qs_write_ext_metadata() {
  local maj="${QS_SHELL_MAJOR:-45}" lo=45 hi v list=""
  hi=$(( maj + 2 )); [ "$hi" -lt 52 ] && hi=52
  for ((v = lo; v <= hi; v++)); do list="${list}${list:+, }\"$v\""; done
  cat > "$QS_EXT_DIR/metadata.json" <<JSON
{
  "uuid": "$QS_EXT_UUID",
  "name": "No Screenshot Flash (quietshot)",
  "description": "Suppresses the white screen flash GNOME shows when a screenshot is taken, so automated/unattended captures are visually silent. Installed by quietshot.",
  "shell-version": [$list],
  "version": 1
}
JSON
}

qs_ext_enable() {
  if [ "${QS_HAS_GNOMEEXT:-0}" = 1 ] && gnome-extensions enable "$QS_EXT_UUID" 2>/dev/null; then return 0; fi
  [ "${QS_HAS_GSETTINGS:-0}" = 1 ] || { qs_warn "no gsettings/gnome-extensions — enable $QS_EXT_UUID manually"; return 0; }
  local cur newlist
  cur="$(gsettings get org.gnome.shell enabled-extensions 2>/dev/null || echo "@as []")"
  case "$cur" in *"$QS_EXT_UUID"*) return 0 ;; esac
  newlist="$(QS_CUR="$cur" QS_UUID="$QS_EXT_UUID" python3 - <<'PY'
import ast, os
cur, uuid = os.environ["QS_CUR"], os.environ["QS_UUID"]
cur = cur[4:] if cur.startswith("@as ") else cur
try: lst = ast.literal_eval(cur)
except Exception: lst = []
if not isinstance(lst, list): lst = []
if uuid not in lst: lst.append(uuid)
print("[" + ", ".join("'%s'" % x for x in lst) + "]")
PY
)"
  gsettings set org.gnome.shell enabled-extensions "$newlist" 2>/dev/null \
    || qs_warn "couldn't enable $QS_EXT_UUID via gsettings — enable it manually"
}

qs_install_extension() {
  if [ "${QS_IS_GNOME:-0}" != 1 ]; then qs_info "non-GNOME session: flash extension N/A (captures still silent)"; return 0; fi
  if [ "${QS_SHELL_MAJOR:-0}" -lt 45 ] 2>/dev/null; then
    qs_warn "GNOME Shell ${QS_SHELL_MAJOR} < 45 (needs ESM extensions) — skipping flash suppression; captures still silent."
    return 0
  fi
  mkdir -p "$QS_EXT_DIR"
  command cp -f "$QS_SRCROOT/share/gnome-extension/$QS_EXT_UUID/extension.js" "$QS_EXT_DIR/extension.js"
  qs_write_ext_metadata
  qs_ext_enable
  qs_pass "flash extension installed + enabled (activates after you log out and back in)"
}

qs_ext_remove() {
  [ "${QS_HAS_GNOMEEXT:-0}" = 1 ] && gnome-extensions disable "$QS_EXT_UUID" 2>/dev/null || true
  if [ "${QS_HAS_GSETTINGS:-0}" = 1 ]; then
    local cur newlist
    cur="$(gsettings get org.gnome.shell enabled-extensions 2>/dev/null || echo "@as []")"
    newlist="$(QS_CUR="$cur" QS_UUID="$QS_EXT_UUID" python3 - <<'PY'
import ast, os
cur, uuid = os.environ["QS_CUR"], os.environ["QS_UUID"]
cur = cur[4:] if cur.startswith("@as ") else cur
try: lst = ast.literal_eval(cur)
except Exception: lst = []
print("[" + ", ".join("'%s'" % x for x in lst if x != uuid) + "]")
PY
)"
    gsettings set org.gnome.shell enabled-extensions "$newlist" 2>/dev/null || true
  fi
  command rm -rf "$QS_EXT_DIR"
}

# qs_seed_perms "" claude claude-desktop ...   records "<id>\t<prior-json>" per
# changed id (so uninstall restores each exactly) and reports a REAL failure
# instead of a false success.
qs_seed_perms() {
  local line tmp="$QS_PREFIX/.qs-seed.$$"
  if python3 "$QS_PREFIX/src/permstore.py" seed "$@" > "$tmp" 2>"$tmp.err"; then
    # split with parameter expansion, not `IFS=$'\t' read` — read collapses a
    # leading empty field (tab is IFS-whitespace), which would lose the '' id.
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      qs_manifest_add permstore "${line%%$'\t'*}" "${line#*$'\t'}"
    done < "$tmp"
    qs_pass "screenshot permission granted for: $(printf "'%s' " "$@")"
  else
    qs_err "could not pre-seed the Screenshot permission: $(head -1 "$tmp.err" 2>/dev/null)"
    qs_warn "the first capture may show a one-time Share-Screen dialog"
  fi
  command rm -f "$tmp" "$tmp.err"
  return 0
}

qs_run_consumers() {
  local recipe name a real
  local -A seen=()
  local nonempty=()
  real="$(qs_real_claude_desktop 2>/dev/null || true)"
  shopt -s nullglob
  for recipe in "$QS_SRCROOT"/share/consumers/*.sh; do
    name="$(bash "$recipe" name 2>/dev/null || true)"
    [ -n "$name" ] || continue
    if [ -n "${QS_FORCE_CONSUMER:-}" ]; then
      [ "$name" = "$QS_FORCE_CONSUMER" ] || continue
    else
      bash "$recipe" detect >/dev/null 2>&1 || { qs_info "consumer '$name': not present"; continue; }
    fi
    while IFS= read -r a; do
      [ -n "$a" ] && [ -z "${seen[$a]:-}" ] && { nonempty+=("$a"); seen[$a]=1; }
    done < <(bash "$recipe" app-ids 2>/dev/null || true)
    if QS_QUIETSHOT_BIN="$QS_BINDIR/quietshot" QS_REAL_LAUNCHER="$real" MARKER="$MARKER" \
       QS_BINDIR="$QS_BINDIR" QS_BIN_AHEAD="${QS_BIN_AHEAD:-0}" bash "$recipe" install; then
      qs_manifest_add consumer "$name"
    else
      qs_warn "consumer '$name': wiring failed"
    fi
  done
  shopt -u nullglob
  # Always seed the unsandboxed '' fallback plus every consumer's app-ids.
  qs_seed_perms "" ${nonempty[@]+"${nonempty[@]}"}
}

qs_print_restart_matrix() {
  qs_head "what's active when"
  cat <<'EOF'
    quietshot CLI + portal capture .......... now
    silent shutter sound .................... now
    screenshot permission pre-seed .......... now (next capture is silent)
    flash suppression (extension) ........... after you LOG OUT and back in (Wayland)
    Claude Desktop wiring ................... after you FULLY restart Claude Desktop:
        pkill -f claude-desktop   # then relaunch from your app menu
        (a tray "reopen" reuses the old process and won't pick it up)
EOF
}

# ---------- verbs ----------

qs_do_install() {
  qs_head "quietshot install"
  qs_detect_session || true; qs_detect_deps || true; qs_detect_theme || true
  qs_detect_shell_major || true; qs_detect_path_ahead || true
  if [ "${QS_PY_OK:-0}" != 1 ]; then
    qs_err "Required dependency missing: python3 + python-gobject with Gio AND GdkPixbuf."
    qs_err "  Arch:          sudo pacman -S python-gobject gdk-pixbuf2"
    qs_err "  Fedora:        sudo dnf install python3-gobject gdk-pixbuf2"
    qs_err "  Debian/Ubuntu: sudo apt install python3-gi gir1.2-gdkpixbuf-2.0"
    qs_err "  Nix:           add python3.withPackages (ps: [ps.pygobject3]) + gdk-pixbuf"
    return 1
  fi
  if [ "${QS_IS_WAYLAND:-0}" = 1 ] && [ "${QS_IS_GNOME:-0}" = 1 ]; then
    qs_pass "GNOME / Wayland detected"
  else
    qs_warn "Best on GNOME/Wayland; detected '${QS_SESSION:-?}' / '${QS_DESKTOP:-?}'. Installing what applies."
  fi
  qs_copy_runtime
  qs_manifest_init
  qs_link_cli
  qs_install_sound
  qs_install_extension
  qs_run_consumers
  qs_head "done — verifying"
  python3 "$QS_PREFIX/src/doctor.py" || true
  qs_print_restart_matrix
}

qs_do_uninstall() {
  qs_head "quietshot uninstall"
  qs_detect_deps || true
  qs_manifest_init
  local recipe name line t a b permstore_py soundtheme_py had_sound=0 cli
  permstore_py="$(qs_pyhelper permstore.py || true)"
  soundtheme_py="$(qs_pyhelper soundtheme.py || true)"
  # consumers (run each wired recipe's uninstall)
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    recipe="$QS_PREFIX/share/consumers/$name.sh"
    [ -f "$recipe" ] || recipe="$QS_SRCROOT/share/consumers/$name.sh"
    [ -f "$recipe" ] && MARKER="$MARKER" QS_BINDIR="$QS_BINDIR" bash "$recipe" uninstall || true
  done < <(qs_manifest_get consumer)
  # restore each grant we changed to its PRIOR value (delete only if it had none)
  if [ -n "$permstore_py" ]; then
    # whole-line read + param-expansion split so an empty '' app-id survives
    while IFS= read -r line; do
      case "$line" in permstore$'\t'*) ;; *) continue ;; esac
      a="${line#permstore$'\t'}"; b="${a#*$'\t'}"; a="${a%%$'\t'*}"
      if [ -z "$b" ] || [ "$b" = "null" ]; then
        python3 "$permstore_py" revoke "$a" >/dev/null 2>&1 || true
      else
        python3 "$permstore_py" restore "$a" "$b" >/dev/null 2>&1 || true
      fi
    done < "$QS_MANIFEST"
  else
    qs_warn "permstore helper not found — Screenshot grants were NOT reverted"
  fi
  # remove exactly the sound files we recorded (restoring any backup), theme-agnostic
  while IFS=$'\t' read -r t a; do
    [ "$t" = sound ] || continue
    had_sound=1
    [ -f "$a" ] && command rm -f "$a"
    [ -f "$a.quietshot-bak" ] && command mv -f "$a.quietshot-bak" "$a" || true
  done < "$QS_MANIFEST"
  [ "$had_sound" = 0 ] && [ -n "$soundtheme_py" ] && python3 "$soundtheme_py" uninstall >/dev/null 2>&1 || true
  qs_ext_remove
  # remove our CLI whether a symlink or a marker-bearing regular file
  cli="$QS_BINDIR/quietshot"
  if [ -L "$cli" ] || { [ -f "$cli" ] && grep -q "$MARKER" "$cli" 2>/dev/null; }; then
    command rm -f "$cli"
  fi
  command rm -rf "$QS_PREFIX"
  qs_pass "quietshot removed (your own screenshot grants and files were left untouched)"
  qs_info "Flash-extension removal fully applies after your next log out/in."
}

qs_main() {
  local verb="${1:-}"; [ $# -gt 0 ] && shift || true
  while [ $# -gt 0 ]; do
    case "$1" in
      --consumer) QS_FORCE_CONSUMER="${2:-}"; shift 2 ;;
      --consumer=*) QS_FORCE_CONSUMER="${1#*=}"; shift ;;
      --prefix) QS_PREFIX="${2:?}"; shift 2 ;;
      --prefix=*) QS_PREFIX="${1#*=}"; shift ;;
      *) qs_warn "ignoring unknown option: $1"; shift ;;
    esac
  done
  case "$verb" in
    install)   qs_do_install ;;
    uninstall) qs_do_uninstall ;;
    doctor)    python3 "$QS_PREFIX/src/doctor.py" 2>/dev/null || python3 "$QS_SRCROOT/src/doctor.py" ;;
    *) qs_err "usage: installer.sh {install [--consumer NAME] [--prefix DIR] | uninstall | doctor}"; return 2 ;;
  esac
}

# Run only when executed directly; stay quiet when sourced for helpers.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  qs_main "$@"
fi
