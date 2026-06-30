#!/usr/bin/env bash
# quietshot — install front door. Idempotent; safe to re-run. All logic lives in
# lib/installer.sh (the same engine behind `quietshot install` and /quietshot-setup).
#   ./install.sh                  install + wire detected consumers
#   ./install.sh --consumer NAME  wire only one consumer
#   ./install.sh --prefix DIR     install the runtime under DIR
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
exec bash lib/installer.sh install "$@"
