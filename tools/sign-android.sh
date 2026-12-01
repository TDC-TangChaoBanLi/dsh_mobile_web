#!/usr/bin/env bash
# Root convenience wrapper: sign the app submodule's release APK into the
# root dist/ directory. The actual signing logic lives in the app repository.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [[ ! -x "$ROOT/android/tools/sign-android.sh" ]]; then
  echo "app submodule is not initialized; run: git submodule update --init --recursive" >&2
  exit 1
fi
export DSH_MOBILE_OUTPUT_DIR="${DSH_MOBILE_OUTPUT_DIR:-$ROOT/dist}"
exec "$ROOT/android/tools/sign-android.sh" "$@"
