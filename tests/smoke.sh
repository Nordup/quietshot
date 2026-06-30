#!/usr/bin/env bash
# quietshot end-to-end smoke test — run on a real GNOME/Wayland session.
# Isolates everything under a throwaway $XDG_DATA_HOME so it doesn't touch your
# real install (only the global PermissionStore grant for '' is shared, and it's
# left granted — harmless). install -> capture full + region -> doctor -> uninstall.
set -euo pipefail
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"

if [ "${XDG_SESSION_TYPE:-}" != wayland ]; then
  echo "SKIP: not a Wayland session (XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unset})"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export XDG_DATA_HOME="$TMP/share"      # isolates prefix, sounds, extension dir
export QS_BINDIR="$TMP/bin"
export PATH="$TMP/bin:$PATH"
mkdir -p "$TMP/bin"

echo "== install (no consumer wiring) =="
bash "$REPO/lib/installer.sh" install --consumer __none__

echo "== quietshot --version =="
"$TMP/bin/quietshot" --version

echo "== capture full desktop =="
"$TMP/bin/quietshot" "$TMP/full.png"
python3 - "$TMP/full.png" <<'PY'
import sys, gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf
p = GdkPixbuf.Pixbuf.new_from_file(sys.argv[1])
assert p.get_width() > 0 and p.get_height() > 0, "empty capture"
print("  full:", p.get_width(), "x", p.get_height())
PY

echo "== capture region 0 0 120 90 =="
"$TMP/bin/quietshot" "$TMP/region.png" 0 0 120 90
python3 - "$TMP/region.png" <<'PY'
import sys, gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf
p = GdkPixbuf.Pixbuf.new_from_file(sys.argv[1])
assert (p.get_width(), p.get_height()) == (120, 90), (p.get_width(), p.get_height())
print("  region:", p.get_width(), "x", p.get_height())
PY

echo "== doctor =="
"$TMP/bin/quietshot" doctor || true

echo "== uninstall =="
bash "$REPO/lib/installer.sh" uninstall

echo "SMOKE OK"
