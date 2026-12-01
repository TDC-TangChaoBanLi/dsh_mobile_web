#!/usr/bin/env bash
# Root convenience wrapper: run the plugin submodule's verification script.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [[ ! -x "$ROOT/plugins/dsh-mobile-remote/scripts/verify.sh" ]]; then
  echo "plugin submodule is not initialized; run: git submodule update --init --recursive" >&2
  exit 1
fi
exec "$ROOT/plugins/dsh-mobile-remote/scripts/verify.sh" "$@"
