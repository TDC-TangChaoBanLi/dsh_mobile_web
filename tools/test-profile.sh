#!/usr/bin/env bash
# Boot the plugin in an isolated DSH_HOME and profile on port 3901.
# Never touches the running GUI (3080) or the container DSH (3890).
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PLUGIN="$ROOT/plugins/dsh-mobile-remote"
PORT="${DSH_MOBILE_TEST_PORT:-3901}"
TEST_HOME=$(mktemp -d "${TMPDIR:-/tmp}/dsh-mobile-verify-XXXXXX")
STATE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/dsh-mobile-state-XXXXXX")
LOG="$TEST_HOME/dsh.log"

cleanup() {
  if [[ -n "${TEST_PID:-}" ]] && kill -0 "$TEST_PID" 2>/dev/null; then
    kill "$TEST_PID" 2>/dev/null || true
    wait "$TEST_PID" 2>/dev/null || true
  fi
  # The gateway is detached by design; stop the one started for this test.
  if [[ -f "$STATE_DIR/gateway.pid" ]]; then
    GATEWAY_PID=$(sed -n 's/.*"pid": *\([0-9][0-9]*\).*/\1/p' "$STATE_DIR/gateway.pid" | head -1)
    if [[ -n "$GATEWAY_PID" ]] && kill -0 "$GATEWAY_PID" 2>/dev/null; then
      kill "$GATEWAY_PID" 2>/dev/null || true
    fi
  fi
  # The helper is detached by design; stop the one started for this test.
  if [[ -f "$STATE_DIR/helper.json" ]]; then
    HELPER_PID=$(sed -n 's/.*"pid": *\([0-9][0-9]*\).*/\1/p' "$STATE_DIR/helper.json" | head -1)
    if [[ -n "$HELPER_PID" ]] && kill -0 "$HELPER_PID" 2>/dev/null; then
      kill "$HELPER_PID" 2>/dev/null || true
    fi
  fi
  # Remove only Serve mappings this test created, verifying the target first.
  if command -v tailscale >/dev/null 2>&1 && [[ -f "$STATE_DIR/serve.json" ]]; then
    python3 - "$STATE_DIR/serve.json" <<'PY' 2>/dev/null | while read -r port target; do
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit
for item in data.get('owned', []):
    p = item.get('httpsPort')
    t = item.get('targetPort')
    if isinstance(p, int) and isinstance(t, int):
        print(p, t)
PY
      current=$(tailscale serve status --json 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin); print(next((v.get('Handlers',{}).get('/',{}).get('Proxy','') for k,v in d.get('Web',{}).items() if k.endswith(':'+sys.argv[1])), ''))" "$port" 2>/dev/null || true)
      if [[ "$current" == *":$target"* ]]; then
        tailscale serve --https="$port" off >/dev/null 2>&1 || true
      fi
    done
  fi
  case "$TEST_HOME" in
    /tmp/dsh-mobile-verify-*|"${TMPDIR:-/tmp}"/dsh-mobile-verify-*) rm -rf "$TEST_HOME" ;;
    *) echo "refusing to remove unexpected test home: $TEST_HOME" >&2 ;;
  esac
  case "$STATE_DIR" in
    /tmp/dsh-mobile-state-*|"${TMPDIR:-/tmp}"/dsh-mobile-state-*) rm -rf "$STATE_DIR" ;;
    *) echo "refusing to remove unexpected state dir: $STATE_DIR" >&2 ;;
  esac
}
trap cleanup EXIT

if ! command -v pnpm >/dev/null 2>&1 && [[ -x "$ROOT/.tools/node_modules/.bin/pnpm" ]]; then
  export PATH="$ROOT/.tools/node_modules/.bin:$PATH"
fi
command -v pnpm >/dev/null 2>&1 || { echo "pnpm is required (see README)" >&2; exit 1; }

export DSH_HOME="$TEST_HOME"
dsh --profile dsh-mobile-verify --from-default-profile web --dump-config >/dev/null
dsh plugin --profile dsh-mobile-verify add "$PLUGIN" >/dev/null

DSH_HOME="$TEST_HOME" \
DSH_MOBILE_STATE_DIR="$STATE_DIR" \
DSH_MOBILE_TAILSCALE_BIN="${DSH_MOBILE_TAILSCALE_BIN:-}" \
dsh --profile dsh-mobile-verify --no-open --port "$PORT" >"$LOG" 2>&1 &
TEST_PID=$!

echo "test DSH pid=$TEST_PID port=$PORT home=$TEST_HOME"
for _ in $(seq 1 60); do
  if grep -q "dsh web: http" "$LOG" 2>/dev/null; then break; fi
  if ! kill -0 "$TEST_PID" 2>/dev/null; then
    echo "test DSH exited early:" >&2
    tail -40 "$LOG" >&2
    exit 1
  fi
  sleep 1
done

URL=$(grep -o 'dsh web: http[^ ]*' "$LOG" | head -1 | sed 's/^dsh web: //')
if [[ -z "$URL" ]]; then
  echo "no startup URL in log:" >&2
  tail -40 "$LOG" >&2
  exit 1
fi
echo "startup URL: $URL"

COOKIE_JAR="$TEST_HOME/cookies.txt"
curl -fsS -L -c "$COOKIE_JAR" -b "$COOKIE_JAR" "$URL" >/dev/null
API="http://127.0.0.1:${PORT}/dsh-mobile/api/state"
curl -fsS -b "$COOKIE_JAR" "$API" -o "$TEST_HOME/state.json"
head -c 400 "$TEST_HOME/state.json"
echo
# The plugin should auto-write the tailnet host into the isolated profile.
TRUST=""
for _ in $(seq 1 30); do
  curl -fsS -b "$COOKIE_JAR" "$API" -o "$TEST_HOME/state.json" 2>/dev/null || true
  TRUST=$(python3 - "$TEST_HOME/state.json" <<'PY' 2>/dev/null || true
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit
print(bool(data.get('state', {}).get('setup', {}).get('trust')))
PY
)
  [[ "$TRUST" == "True" ]] && break
  sleep 0.5
done
echo "auto trusted-host: ${TRUST:-unknown}"
if [[ "$TRUST" != "True" ]]; then
  GATEWAY_READY=$(python3 - "$TEST_HOME/state.json" <<'PY2' 2>/dev/null || true
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    raise SystemExit
print(bool(data.get('state', {}).get('gateway', {}).get('ok')))
PY2
)
  if [[ "$GATEWAY_READY" == "True" ]]; then
    echo "auto trusted-host failed" >&2
    exit 1
  fi
  echo "auto trusted-host skipped: gateway is not ready (expected without gateway auth)"
fi

PAGE=$(curl -fsS -b "$COOKIE_JAR" "http://127.0.0.1:${PORT}/")
if grep -q 'dsh-mobile-remote' <<<"$PAGE"; then
  echo "client module: present in boot manifest"
  CLIENT_PATH=$(grep -oE '/plugins/[^" ]*dsh-mobile-remote[^" ]*' <<<"$PAGE" | head -1 || true)
  if [[ -n "$CLIENT_PATH" ]]; then
    CLIENT_CODE=$(curl -s -o /dev/null -w '%{http_code}' -b "$COOKIE_JAR" "http://127.0.0.1:${PORT}${CLIENT_PATH}")
    echo "client bundle: ${CLIENT_PATH} -> HTTP ${CLIENT_CODE}"
    [[ "$CLIENT_CODE" == "200" ]] || exit 1
  else
    echo "client bundle: path not exposed as a standalone asset (boot manifest uses a combined URL)"
  fi
else
  echo "client module: NOT found in boot manifest" >&2
  exit 1
fi
echo "API OK; test DSH will be stopped by the EXIT trap."
