#!/usr/bin/env bash
# Local two-instance multiplayer test: host and join as separate Godot processes,
# observe both players, movement sync, then client leave.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
HOST_LOG="${LOG_DIR}/two-host.log"
CLIENT_LOG="${LOG_DIR}/two-client.log"
HOST_OUT="${LOG_DIR}/two-host.stdout"
CLIENT_OUT="${LOG_DIR}/two-client.stdout"
rm -f "${HOST_LOG}" "${CLIENT_LOG}" "${HOST_OUT}" "${CLIENT_OUT}"

HOST_PID=""
CLIENT_PID=""
trap 'cleanup_pids "${HOST_PID}" "${CLIENT_PID}"' EXIT

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --auto-move --camera third --log-file "${HOST_LOG}" --quit-after 9 --test-role host >"${HOST_OUT}" 2>&1 &
HOST_PID=$!
wait_for_log "${HOST_LOG}" '"event":"host_listening"' 10

"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --auto-move --camera third --log-file "${CLIENT_LOG}" --quit-after 5 --test-role client >"${CLIENT_OUT}" 2>&1 &
CLIENT_PID=$!

wait_for_log "${HOST_LOG}" '"count":2' 10
wait_for_log "${CLIENT_LOG}" '"count":2' 10
wait_for_log "${HOST_LOG}" '"event":"state"' 10
wait_for_log "${CLIENT_LOG}" '"event":"state"' 10

# Both instances should have spawned two player bodies.
HOST_SPAWNS="$(grep -c '"event":"player_spawned"' "${HOST_LOG}" || true)"
CLIENT_SPAWNS="$(grep -c '"event":"player_spawned"' "${CLIENT_LOG}" || true)"
if [[ "${HOST_SPAWNS}" -lt 2 || "${CLIENT_SPAWNS}" -lt 2 ]]; then
  echo "expected two spawns, host=${HOST_SPAWNS} client=${CLIENT_SPAWNS}" >&2
  cat "${HOST_LOG}" >&2
  cat "${CLIENT_LOG}" >&2
  exit 1
fi

wait "${CLIENT_PID}"
CLIENT_STATUS=$?
CLIENT_PID=""
if [[ "${CLIENT_STATUS}" -ne 0 ]]; then
  echo "client exited ${CLIENT_STATUS}" >&2
  cat "${CLIENT_OUT}" >&2
  exit 1
fi

wait_for_log "${HOST_LOG}" '"event":"player_despawned"' 8
wait_for_log "${HOST_LOG}" '"count":1' 8

wait "${HOST_PID}"
HOST_STATUS=$?
HOST_PID=""
if [[ "${HOST_STATUS}" -ne 0 ]]; then
  echo "host exited ${HOST_STATUS}" >&2
  cat "${HOST_OUT}" >&2
  exit 1
fi

assert_no_script_error "${HOST_OUT}"
assert_no_script_error "${CLIENT_OUT}"
assert_log "${HOST_LOG}" '"physics_engine":"Jolt Physics"'
assert_log "${CLIENT_LOG}" '"event":"join_connected"'

# After leave, the last player-count event on the host should be 1.
python3 - "${HOST_LOG}" <<'PY'
import json, sys
last = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("{"):
            continue
        rec = json.loads(line)
        if rec.get("event") == "player_count":
            last = rec.get("count")
if last != 1:
    raise SystemExit(f"expected host player count 1 after leave, got {last}")
print("leave count is 1")
PY

echo "test_two_instance: ok port=${PORT}"
