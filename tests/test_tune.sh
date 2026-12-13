#!/usr/bin/env bash
# Host changes a tuning value. The client must receive it, and movement must use it.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
HOST_LOG="${LOG_DIR}/tune-host.log"
CLIENT_LOG="${LOG_DIR}/tune-client.log"
HOST_OUT="${LOG_DIR}/tune-host.stdout"
CLIENT_OUT="${LOG_DIR}/tune-client.stdout"
rm -f "${HOST_LOG}" "${CLIENT_LOG}" "${HOST_OUT}" "${CLIENT_OUT}"

HOST_PID=""
CLIENT_PID=""
trap 'cleanup_pids "${HOST_PID}" "${CLIENT_PID}"' EXIT

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --tune-test --log-file "${HOST_LOG}" --quit-after 8 --test-role host >"${HOST_OUT}" 2>&1 &
HOST_PID=$!
wait_for_log "${HOST_LOG}" '"event":"host_listening"' 10

"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --log-file "${CLIENT_LOG}" --quit-after 6 --test-role client >"${CLIENT_OUT}" 2>&1 &
CLIENT_PID=$!

wait_for_log "${CLIENT_LOG}" '"event":"join_connected"' 10
wait_for_log "${HOST_LOG}" '"event":"tune_test"' 10
wait_for_log "${CLIENT_LOG}" '"event":"tune_applied"' 8

wait "${HOST_PID}"
HOST_STATUS=$?
HOST_PID=""
wait "${CLIENT_PID}" || true
CLIENT_PID=""

assert_no_script_error "${HOST_OUT}"
assert_no_script_error "${CLIENT_OUT}"
if [[ "${HOST_STATUS}" -ne 0 ]]; then
  echo "tune host exited ${HOST_STATUS}" >&2
  cat "${HOST_OUT}" >&2
  cat "${HOST_LOG}" >&2
  exit 1
fi

assert_log "${HOST_LOG}" '"ok":true'
assert_log "${CLIENT_LOG}" '"role":"client"'

python3 - "${HOST_LOG}" "${CLIENT_LOG}" <<'PY'
import json, sys

def records(path):
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line.startswith("{"):
                rows.append(json.loads(line))
    return rows

host = records(sys.argv[1])
client = records(sys.argv[2])
result = next((r for r in host if r.get("event") == "tune_test"), None)
if result is None or not result.get("ok"):
    raise SystemExit(f"host tune test failed: {result}")
if float(result.get("peak_speed", 0)) <= 11.0:
    raise SystemExit(f"movement did not use the new move_speed: {result}")
if abs(float(result.get("move_speed", 0)) - 14.0) > 0.01:
    raise SystemExit(f"host move_speed was not updated: {result}")

seen_speed = False
seen_range = False
for rec in client:
    if rec.get("event") != "tune_applied":
        continue
    if abs(float(rec.get("move_speed", 0)) - 14.0) < 0.01:
        seen_speed = True
    if abs(float(rec.get("max_range", 0)) - 19.0) < 0.01:
        seen_range = True
if not seen_speed:
    raise SystemExit("client did not receive move_speed 14")
if not seen_range:
    raise SystemExit("client did not receive max_range 19")
print("tune assertions passed", result.get("peak_speed"))
PY

echo "test_tune: ok port=${PORT}"
