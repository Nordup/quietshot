#!/usr/bin/env bash
# quietshot consumer recipe — Claude Code CLI (and any terminal agent).
# Nothing to wire: a CLI agent just calls `quietshot OUT.png` via Bash. The
# unsandboxed '' app-id (always seeded by the installer) covers it.
set -euo pipefail

case "${1:-}" in
  name)    echo "claude-cli" ;;
  app-ids) : ;;                                   # only '' (installer seeds it)
  detect)  command -v claude >/dev/null 2>&1 ;;
  install) echo "  Claude CLI: no wiring needed — call \`${QS_QUIETSHOT_BIN:-quietshot} OUT.png [X Y W H]\` from Bash." ;;
  uninstall) : ;;
  *) echo "usage: claude-cli.sh {name|app-ids|detect|install|uninstall}" >&2; exit 2 ;;
esac
