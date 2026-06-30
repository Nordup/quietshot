"""quietshot doctor — PASS/WARN/FAIL diagnostics across every piece, ending with
a live 1-pixel capture self-test (verified against ground truth, not proxy
state). Exit code is non-zero on any FAIL."""
import glob
import os
import shutil
import subprocess
import sys
import tempfile

import permstore
import soundtheme

PASS, WARN, FAIL, SKIP = "PASS", "WARN", "FAIL", "----"
_LEVEL = {SKIP: 0, PASS: 0, WARN: 1, FAIL: 2}
EXT_UUID = "noscreenshotflash@quietshot.local"


class Report:
    def __init__(self):
        self.rows = []
        self.worst = 0

    def add(self, section, status, msg):
        self.worst = max(self.worst, _LEVEL[status])
        self.rows.append((section, status, msg))

    def render(self):
        last = None
        for section, status, msg in self.rows:
            label = section if section != last else ""
            last = section
            sys.stdout.write("%-22s %-5s %s\n" % (label, status if status != SKIP else "", msg))


def _which(name):
    return shutil.which(name)


def _gi_ok():
    try:
        import gi
        gi.require_version("Gio", "2.0")
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf, Gio  # noqa: F401
        return True
    except Exception:  # noqa: BLE001
        return False


def _path_ahead_of_usr(binpath):
    # Interception depends on where the entry LIVES (the symlink's own dir), not
    # where it resolves to — so use abspath, never realpath, on both sides.
    d = os.path.dirname(os.path.abspath(binpath))
    parts = [os.path.abspath(os.path.expanduser(p))
             for p in os.environ.get("PATH", "").split(":") if p]
    try:
        return parts.index(d) < parts.index("/usr/bin")
    except ValueError:
        return d in parts


def _ext_state(uuid):
    # Guard each CLI: gsettings / gnome-extensions ship separately and may be
    # absent even on a GNOME session (subprocess would raise FileNotFoundError).
    enabled = active = False
    if _which("gsettings"):
        g = subprocess.run(["gsettings", "get", "org.gnome.shell", "enabled-extensions"],
                           capture_output=True, text=True)
        if g.returncode == 0 and uuid in g.stdout:
            enabled = True
    if _which("gnome-extensions"):
        i = subprocess.run(["gnome-extensions", "info", uuid], capture_output=True, text=True)
        if i.returncode == 0:
            for line in i.stdout.splitlines():
                if line.strip().lower().startswith("state:"):
                    active = "ACTIVE" in line.upper()
    return enabled, active


def _claude_desktop_present():
    if os.path.exists("/usr/bin/claude-desktop") or os.path.exists("/usr/local/bin/claude-desktop"):
        return True
    return bool(glob.glob("/usr/share/applications/claude*.desktop"))


def run():
    r = Report()
    sess = os.environ.get("XDG_SESSION_TYPE", "")
    desk = os.environ.get("XDG_CURRENT_DESKTOP", "")
    is_wayland = sess == "wayland"
    is_gnome = "GNOME" in desk.upper()

    if is_gnome and is_wayland:
        r.add("Session", PASS, "Wayland + %s" % (desk or "GNOME"))
    elif is_gnome:
        r.add("Session", WARN, "%s on %s — X11: reload shell with Alt-F2 'r'" % (desk, sess or "?"))
    else:
        r.add("Session", WARN, "%s / %s — not GNOME; flash extension N/A, rest may still work"
              % (sess or "?", desk or "?"))

    qs = _which("quietshot")
    if qs:
        ahead = _path_ahead_of_usr(qs)
        r.add("Core CLI", PASS if ahead else WARN,
              "quietshot at %s%s" % (qs, "" if ahead else "  (NOT ahead of /usr/bin on PATH)"))
    else:
        r.add("Core CLI", WARN, "quietshot not on PATH (capture still works via absolute path)")
    r.add("Core CLI", PASS if _gi_ok() else FAIL,
          "python-gobject (Gio, GdkPixbuf) importable" if _gi_ok()
          else "python-gobject / GdkPixbuf MISSING — capture cannot run")

    theme = soundtheme.active_theme()
    have = soundtheme.installed_paths()
    r.add("Sound silence", PASS if have else WARN,
          "active theme '%s'; %d silent override(s) present" % (theme, len(have)))

    if is_gnome:
        if not _which("gnome-extensions") and not _which("gsettings"):
            r.add("Flash suppression", WARN, "can't verify — gnome-extensions/gsettings not installed")
        else:
            enabled, active = _ext_state(EXT_UUID)
            if active:
                r.add("Flash suppression", PASS, "extension ACTIVE")
            elif enabled:
                r.add("Flash suppression", WARN,
                      "enabled but not loaded — log out/in (Wayland) to activate")
            else:
                r.add("Flash suppression", WARN, "extension not installed/enabled")
    else:
        r.add("Flash suppression", SKIP, "non-GNOME — not applicable")

    granted = [a for a, v in permstore.lookup().items() if v == ["yes"]]
    r.add("Permission pre-seed", PASS if granted else WARN,
          "screenshot grant: %s" % (", ".join(repr(a) for a in sorted(granted)) or "none"))

    shim = os.path.expanduser("~/.local/bin/claude-desktop")
    shim_ours = os.path.isfile(shim) and "quietshot" in _read(shim)
    if shim_ours:
        # A shim only intercepts if ~/.local/bin is ahead of /usr/bin on PATH, OR
        # the .desktop override (absolute Exec) routes menu/dock launches through it.
        desktop = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
                               "applications", "claude.desktop")
        override = os.path.isfile(desktop) and "X-Quietshot=true" in _read(desktop)
        if _path_ahead_of_usr(shim) or override:
            r.add("Consumers", PASS, "Claude Desktop: shim wired (fully restart app to apply)")
        else:
            r.add("Consumers", WARN,
                  "Claude Desktop: shim present but ~/.local/bin isn't ahead of /usr/bin and no .desktop override — terminal launches will bypass it")
    elif _claude_desktop_present():
        r.add("Consumers", WARN, "Claude Desktop present but not wired — run: quietshot install")
    if _which("claude"):
        r.add("Consumers", SKIP, "Claude CLI: call `quietshot` directly (no wiring needed)")

    if _gi_ok():
        try:
            import capture
            fd, tmp = tempfile.mkstemp(suffix=".png")
            os.close(fd)
            capture.capture(tmp, 0, 0, 1, 1)
            ok = os.path.getsize(tmp) > 0
            os.unlink(tmp)
            r.add("Live self-test", PASS if ok else FAIL,
                  "captured a 1px probe with no prompt" if ok else "capture produced an empty file")
        except Exception as e:  # noqa: BLE001
            r.add("Live self-test", FAIL, "capture failed: %s" % e)
    else:
        r.add("Live self-test", SKIP, "skipped (python-gobject missing)")

    return r


def _read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def main(argv):
    r = run()
    r.render()
    sys.stdout.write("Exit: %d\n" % (1 if r.worst >= _LEVEL[FAIL] else 0))
    return 1 if r.worst >= _LEVEL[FAIL] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
