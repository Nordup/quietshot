"""quietshot — read/seed/revoke/restore the xdg-desktop-portal Screenshot grant.

The freedesktop Screenshot portal remembers a grant per app-id in
``org.freedesktop.impl.portal.PermissionStore`` (table "screenshot", id
"screenshot"). Pre-seeding ``["yes"]`` makes even the first capture silent. We
always read before writing and record the PRIOR value of anything we change, so
uninstall restores it exactly (including a deliberate ``["no"]`` deny) rather
than blindly deleting it.
"""
import json
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

TABLE = "screenshot"
ID = "screenshot"
DEST = "org.freedesktop.impl.portal.PermissionStore"
OBJ = "/org/freedesktop/impl/portal/PermissionStore"
IFACE = "org.freedesktop.impl.portal.PermissionStore"


def _bus():
    return Gio.bus_get_sync(Gio.BusType.SESSION, None)


def lookup():
    """Return ``{app_id: [perms]}`` for the screenshot table ({} if unset/error)."""
    try:
        res = _bus().call_sync(
            DEST, OBJ, IFACE, "Lookup",
            GLib.Variant("(ss)", (TABLE, ID)),
            GLib.VariantType("(a{sas}v)"), Gio.DBusCallFlags.NONE, 5000, None)
        return res.unpack()[0]
    except GLib.Error:
        return {}


def set_permission(app_id, perms):
    _bus().call_sync(
        DEST, OBJ, IFACE, "SetPermission",
        GLib.Variant("(sbssas)", (TABLE, True, ID, app_id, list(perms))),
        None, Gio.DBusCallFlags.NONE, 5000, None)


def delete_permission(app_id):
    try:
        _bus().call_sync(
            DEST, OBJ, IFACE, "DeletePermission",
            GLib.Variant("(sss)", (TABLE, ID, app_id)),
            None, Gio.DBusCallFlags.NONE, 5000, None)
    except GLib.Error:
        pass


def seed_changes(app_ids):
    """Grant 'yes' for each id not already 'yes'. Returns ``[(id, prior)]`` for
    the ids actually changed, where ``prior`` is the value before we touched it
    (``None`` if the id had no entry) so uninstall can restore it exactly."""
    current = lookup()
    changes = []
    for app_id in app_ids:
        prior = current.get(app_id)  # list, or None if absent
        if prior != ["yes"]:
            set_permission(app_id, ["yes"])
            changes.append((app_id, prior))
    return changes


def seed(app_ids):
    """Convenience for `grant`: grant 'yes', return the ids changed."""
    return [a for a, _ in seed_changes(app_ids)]


def revoke(app_ids):
    """Delete our grant for each id present. Returns the ids removed."""
    current = lookup()
    removed = []
    for app_id in app_ids:
        if app_id in current:
            delete_permission(app_id)
            removed.append(app_id)
    return removed


def restore(app_id, prior):
    """Put an app-id back to ``prior`` (a list), or delete it if ``prior`` is None."""
    if prior is None:
        delete_permission(app_id)
    else:
        try:
            set_permission(app_id, prior)
        except GLib.Error:
            pass


def main(argv):
    """`quietshot grant <app-id>...` — friendly seeding for operators/agents."""
    if not argv:
        cur = lookup()
        if not cur:
            print("(no screenshot grants)")
        for k, v in sorted(cur.items()):
            print("%-22s %s" % (repr(k), v))
        return 0
    try:
        changed = seed(argv)
    except GLib.Error as e:
        sys.stderr.write("quietshot: PermissionStore error: %s\n" % e.message)
        return 1
    for a in changed:
        print("granted screenshot to %r" % a)
    if not changed:
        print("already granted: %s" % ", ".join(repr(a) for a in argv))
    return 0


if __name__ == "__main__":
    # Internal verbs used by the installer. Errors exit non-zero with a stderr
    # line (so the installer can report failure instead of a false success).
    verb = sys.argv[1] if len(sys.argv) > 1 else "list"
    args = sys.argv[2:]
    try:
        if verb == "seed":
            # one TSV line per changed id: "<id>\t<prior-json>" (the '' id stays
            # a real line, since it carries a non-empty prior field).
            for app_id, prior in seed_changes(args):
                sys.stdout.write("%s\t%s\n" % (app_id, json.dumps(prior)))
        elif verb == "revoke":
            revoke(args)
        elif verb == "restore":
            app_id = args[0] if args else ""
            prior = json.loads(args[1]) if len(args) > 1 else None
            restore(app_id, prior)
        elif verb == "list":
            for k, v in sorted(lookup().items()):
                print("%s\t%s" % (k, v))
        else:
            sys.exit(main(sys.argv[1:]))
    except GLib.Error as e:
        sys.stderr.write("quietshot: PermissionStore error: %s\n" % e.message)
        sys.exit(1)
