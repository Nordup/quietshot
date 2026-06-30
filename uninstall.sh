#!/usr/bin/env bash
# quietshot — uninstall front door. Removes everything quietshot installed and
# restores anything it backed up; leaves grants/files you created untouched.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
exec bash lib/installer.sh uninstall "$@"
