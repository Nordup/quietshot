"""quietshot capture — the silent screenshot hot path.

Captures the whole desktop via the freedesktop **Screenshot portal** (which
remembers its grant, so there is no prompt once the permission is pre-seeded),
optionally crops to a region with GdkPixbuf, writes the PNG atomically, and
deletes the portal's saved copy. The shutter sound and screen flash are
suppressed system-side by the installer, not here.

Only dependency: python3 + python-gobject (Gio + GdkPixbuf typelibs).
"""
import os
import sys
from urllib.parse import unquote, urlparse

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib  # noqa: E402

PORTAL_TIMEOUT_SEC = 12


def _portal_screenshot():
    """Invoke org.freedesktop.portal.Screenshot non-interactively.

    Returns the filesystem path of the saved PNG, or raises RuntimeError.
    """
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    token = "quietshot_%d" % os.getpid()
    sender = bus.get_unique_name()[1:].replace(".", "_")
    handle = "/org/freedesktop/portal/desktop/request/%s/%s" % (sender, token)
    loop = GLib.MainLoop()
    state = {}

    def on_response(_c, _s, _p, _i, _sig, params):
        response, results = params.unpack()
        state["response"] = response
        state["uri"] = results.get("uri")
        loop.quit()

    bus.signal_subscribe(
        "org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request",
        "Response", handle, None, Gio.DBusSignalFlags.NONE, on_response)

    opts = {
        "handle_token": GLib.Variant("s", token),
        "interactive": GLib.Variant("b", False),
    }
    try:
        bus.call_sync(
            "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.Screenshot", "Screenshot",
            GLib.Variant("(sa{sv})", ("", opts)), GLib.VariantType("(o)"),
            Gio.DBusCallFlags.NONE, -1, None)
    except GLib.Error as e:
        raise RuntimeError("portal call failed (is a session bus + portal running?): %s" % e.message)

    def _on_timeout():
        state["timeout"] = True
        loop.quit()
        return False

    GLib.timeout_add_seconds(PORTAL_TIMEOUT_SEC, _on_timeout)
    loop.run()

    if state.get("timeout"):
        raise RuntimeError("portal screenshot timed out after %ds" % PORTAL_TIMEOUT_SEC)
    if state.get("response") != 0 or not state.get("uri"):
        raise RuntimeError("portal returned no image (response=%r) — grant may be missing"
                           % state.get("response"))
    return unquote(urlparse(state["uri"]).path)


def clamp_region(iw, ih, x, y, w, h):
    """Clamp a requested region to the image bounds; cw/ch are guaranteed >= 1."""
    cx = max(0, min(int(x), iw - 1))
    cy = max(0, min(int(y), ih - 1))
    cw = max(1, min(int(w), iw - cx))
    ch = max(1, min(int(h), ih - cy))
    return cx, cy, cw, ch


def capture(output, x=0, y=0, w=0, h=0):
    """Capture the desktop to ``output`` (PNG).

    If ``w`` and ``h`` are both > 0, crop to the region (x, y, w, h) in
    full-desktop logical-pixel space (the same space Claude Desktop passes);
    out-of-bounds values are clamped. Otherwise the whole desktop is written.
    The write is atomic (temp file + os.replace).
    """
    src = _portal_screenshot()
    try:
        pixbuf = GdkPixbuf.Pixbuf.new_from_file(src)
        x, y, w, h = int(x), int(y), int(w), int(h)
        if w > 0 and h > 0:
            cx, cy, cw, ch = clamp_region(pixbuf.get_width(), pixbuf.get_height(), x, y, w, h)
            pixbuf = pixbuf.new_subpixbuf(cx, cy, cw, ch)
        tmp = output + ".qs-tmp"
        pixbuf.savev(tmp, "png", [], [])
        os.replace(tmp, output)
    finally:
        # The portal saves a copy (usually ~/Pictures); remove exactly that path.
        try:
            os.unlink(src)
        except OSError:
            pass
    return output


def main(argv):
    if not argv:
        sys.stderr.write("usage: quietshot OUTPUT.png [X Y W H]\n")
        return 2
    output = argv[0]
    try:
        coords = [int(v) for v in argv[1:5]] if len(argv) >= 5 else [0, 0, 0, 0]
        capture(output, *coords)
    except Exception as e:  # noqa: BLE001
        sys.stderr.write("quietshot: %s\n" % e)
        return 1
    if os.environ.get("QUIETSHOT_DEBUG"):
        sys.stderr.write("quietshot: captured via portal (silent) -> %s\n" % output)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
