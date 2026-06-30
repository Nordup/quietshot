# quietshot

**Silent, unattended desktop screenshots on Linux/Wayland — no portal prompt, no
shutter sound, no screen flash.**

On GNOME/Wayland, a program can't just grab the screen: every capture goes
through a portal that pops a **"Share Screen" permission dialog**, and the one
reliable non-streaming alternative (the freedesktop *Screenshot* portal) plays a
**camera-shutter sound** and **flashes the screen**. That's fine for a human
pressing PrtSc — but it breaks any **unattended / automated** capture (AI
computer-use, CI, kiosks) and is just noise.

`quietshot` makes captures silent and gives you one small CLI that any tool or
agent can call:

```bash
quietshot shot.png                 # whole desktop (all monitors)
quietshot shot.png 1920 0 1920 1080  # a region: X Y W H, full-desktop pixels
```

It's **tool-agnostic**. Claude Desktop (computer-use), the Claude CLI, and other
AI tools are just *consumers* — the same CLI underneath. This repo is both a
**standalone installer** (`git clone && ./install.sh`) and a **Claude Code
plugin** (a skill + `/quietshot-setup`).

---

## Quick start

```bash
git clone https://github.com/Nordup/quietshot
cd quietshot
./install.sh         # idempotent; wires every consumer it detects
quietshot doctor     # PASS/WARN/FAIL + a live capture self-test
```

Two pieces take effect on a delay (the installer reminds you):

| Piece | Active |
|---|---|
| CLI + capture, silent sound, permission pre-seed | **immediately** |
| Flash suppression (a GNOME Shell extension) | after you **log out and back in** (Wayland can't hot-reload the shell) |
| Claude Desktop wiring | after you **fully restart** Claude Desktop (`pkill -f claude-desktop`, then relaunch) |

Requirements: GNOME/Wayland, and **`python3` + `python-gobject`** (with the `Gio`
and `GdkPixbuf` typelibs) — that's the only hard dependency. Per-distro names are
in [Troubleshooting](#troubleshooting).

---

## How it works

Four mechanisms, all under `$HOME` (nothing in `/usr`, nothing needs root):

1. **Capture** — the freedesktop **Screenshot portal** (`org.freedesktop.portal.Screenshot`)
   grabs the full desktop. The portal *remembers* its grant, so after a one-time
   pre-seed it never prompts. quietshot then crops to the requested region with
   GdkPixbuf and writes the PNG atomically. (`src/capture.py`)
2. **No prompt** — the grant is pre-seeded in
   `org.freedesktop.impl.portal.PermissionStore` for the relevant app-ids, so even
   the first capture is silent. (`src/permstore.py`)
3. **No sound** — a silent override file shadows the `screen-capture` /
   `camera-shutter` event sound in your user sound theme (searched before
   `/usr/share`). (`src/soundtheme.py` + `share/sounds/screen-capture.oga`)
4. **No flash** — a tiny GNOME Shell extension no-ops the screenshot `Flashspot`.
   (`share/gnome-extension/…`)

---

## Using it from each tool

### Any agent / script
Just call the CLI. It writes the PNG atomically, prints nothing on success, and
exits non-zero with a one-line reason on failure:
```bash
quietshot /tmp/out.png && do-something-with /tmp/out.png
```

### Claude CLI (and terminal agents)
Nothing to wire — the agent calls `quietshot OUT.png` via its shell. The
installer already granted the unsandboxed identity.

### Claude Desktop (computer-use)
The installer detects it and points its `COWORK_SCREENSHOT_CMD` at quietshot via
a `~/.local/bin/claude-desktop` **shim**, then tells you to restart the app.

> **Named profiles caveat:** a named profile (`claude-desktop --profile=NAME`)
> launches from its own `.desktop` entry that targets the real launcher directly,
> bypassing the shim — so captures from a named profile aren't silenced. Use the
> default profile, or re-point that profile's `.desktop` `Exec=` at the shim.

> **Why a shim and not `environment.d`?** Claude Desktop's launcher does
> `exec systemd-run --user --scope -- <electron>`, and a systemd *scope* inherits
> the **caller's** environment, not the systemd-manager environment. So
> `~/.config/environment.d`, `systemctl --user set-environment`, and `~/.profile`
> (for menu launches) **do not reach the app**. A shim on `~/.local/bin` (ahead of
> `/usr/bin` on PATH) that exports the var and execs the real launcher is the
> delivery that actually works.

> **Don't verify with `/proc/<pid>/environ`** — Electron/Chromium scrambles that
> memory, so it falsely shows the variable missing. Use `quietshot doctor`, the
> app's own log line `captured via COWORK_SCREENSHOT_CMD`, or just take a shot.

### Another AI tool
```bash
quietshot grant <app-id>      # its portal identity (.desktop basename / scope / sandbox id)
```
then set that tool's screenshot-command override to
`quietshot {FILE} {X} {Y} {W} {H}`. To make it permanent, copy
`share/consumers/generic.sh.template` to `share/consumers/<tool>.sh`, fill in the
five verbs, and re-run `./install.sh`.

---

## As a Claude Code plugin

Add this repo as a plugin (or a one-repo marketplace via `.claude-plugin/marketplace.json`).
You get:
- the **`silent-screenshots`** skill, which auto-surfaces when an agent hits
  screenshot prompts/flash/sound on Wayland and walks it through setup + use;
- the **`/quietshot-setup`** command, which runs the same `install.sh` + `doctor`.

The plugin and the standalone path run the **same** `install.sh` and `quietshot`
— there is no second copy of any logic, so they can't drift.

---

## `quietshot doctor`

```
$ quietshot doctor
Session                PASS  Wayland + GNOME
Core CLI               PASS  quietshot at ~/.local/bin/quietshot
                       PASS  python-gobject (Gio, GdkPixbuf) importable
Sound silence          PASS  active theme 'freedesktop'; 4 silent override(s) present
Flash suppression      WARN  enabled but not loaded — log out/in (Wayland) to activate
Permission pre-seed    PASS  screenshot grant: '', 'claude', 'claude-desktop'
Consumers              PASS  Claude Desktop: shim wired (fully restart app to apply)
                             Claude CLI: call `quietshot` directly (no wiring needed)
Live self-test         PASS  captured a 1px probe with no prompt
Exit: 0
```
Exit non-zero on any **FAIL**. Run it any time a capture misbehaves.

---

## Troubleshooting

- **`python-gobject` / `GdkPixbuf` missing** (the only hard dep):
  Arch `sudo pacman -S python-gobject gdk-pixbuf2` · Fedora `sudo dnf install
  python3-gobject gdk-pixbuf2` · Debian/Ubuntu `sudo apt install python3-gi
  gir1.2-gdkpixbuf-2.0` · Nix add `python3.withPackages (ps: [ps.pygobject3])` + `gdk-pixbuf`.
- **Still prompts** → the permission isn't granted for the *capturing* identity.
  `quietshot doctor` lists the grants; add one with `quietshot grant <app-id>`.
- **Still flashes** → the extension only loads after a log out/in (Wayland). If it
  still flashes after that, a GNOME upgrade may have changed the API — doctor will
  say so; update quietshot.
- **Claude Desktop still prompts** → you didn't fully restart it (a tray reopen
  reuses the old env), or `~/.local/bin` isn't ahead of `/usr/bin` on PATH (doctor
  flags this; the `.desktop` override is the fallback).
- **Not GNOME / not Wayland** → quietshot installs what applies and prints what it
  skipped; X11 captures don't prompt, and non-GNOME Wayland gets everything except
  the flash extension.

---

## Uninstall

```bash
./uninstall.sh        # or: quietshot uninstall
```
Removes everything quietshot installed, restores anything it backed up, and
revokes only the grants it added — your own files and grants are left alone. The
flash-extension removal fully applies after your next log out/in.

---

## Layout

```
bin/quietshot        CLI dispatcher (capture / doctor / grant / install / uninstall)
src/                 capture.py · permstore.py · soundtheme.py · doctor.py
lib/                 installer.sh (the one engine) · detect.sh · manifest.sh
share/sounds/        the shipped silent .oga
share/gnome-extension/  the flash-suppression extension
share/consumers/     per-tool recipes (claude-desktop, claude-cli, generic template)
.claude-plugin/      plugin + marketplace manifests
skills/ commands/    the Claude Code skill + /quietshot-setup
```

## License

MIT — see [LICENSE](LICENSE).
