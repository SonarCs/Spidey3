#!/usr/bin/env bash
# Host plus one client. Checks join, spawn of both players, and clean leave.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
HOST_LOG="${LOG_DIR}/join-host.log"
CLIENT_LOG="${LOG_DIR}/join-client.log"
HOST_OUT="${LOG_DIR}/join-host.stdout"
CLIENT_OUT="${LOG_DIR}/join-client.stdout"
rm -f "${HOST_LOG}" "${CLIENT_LOG}" "${HOST_OUT}" "${CLIENT_OUT}"

HOST_PID=""
CLIENT_PID=""
trap 'cleanup_pids "${HOST_PID}" "${CLIENT_PID}"' EXIT

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --log-file "${HOST_LOG}" --quit-after 8 --test-role host >"${HOST_OUT}" 2>&1 &
HOST_PID=$!

wait_for_log "${HOST_LOG}" '"event":"host_listening"' 10

"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --log-file "${CLIENT_LOG}" --quit-after 4 --test-role client >"${CLIENT_OUT}" 2>&1 &
CLIENT_PID=$!

wait_for_log "${CLIENT_LOG}" '"event":"join_connected"' 10
wait_for_log "${HOST_LOG}" '"event":"client_ready"' 10
wait_for_log "${CLIENT_LOG}" '"event":"player_spawned"' 10
wait_for_log "${HOST_LOG}" '"count":2' 10
wait_for_log "${CLIENT_LOG}" '"count":2' 10

wait "${CLIENT_PID}"
CLIENT_STATUS=$?
CLIENT_PID=""
if [[ "${CLIENT_STATUS}" -ne 0 ]]; then
  echo "client exited ${CLIENT_STATUS}" >&2
  cat "${CLIENT_OUT}" >&2
  exit 1
fi

wait_for_log "${HOST_LOG}" '"event":"player_despawned"' 8
wait_for_log "${HOST_LOG}" '"event":"peer_disconnected"' 8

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
assert_log "${CLIENT_LOG}" '"event":"join_connected"'
assert_log "${HOST_LOG}" '"peer":'
echo "test_join: ok port=${PORT}"
