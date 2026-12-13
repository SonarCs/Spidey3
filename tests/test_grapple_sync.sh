#!/usr/bin/env bash
# A joining client should see the host attach and later release the grapple.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
HOST_LOG="${LOG_DIR}/grapple-sync-host.log"
CLIENT_LOG="${LOG_DIR}/grapple-sync-client.log"
HOST_OUT="${LOG_DIR}/grapple-sync-host.stdout"
CLIENT_OUT="${LOG_DIR}/grapple-sync-client.stdout"
rm -f "${HOST_LOG}" "${CLIENT_LOG}" "${HOST_OUT}" "${CLIENT_OUT}"

HOST_PID=""
CLIENT_PID=""
trap 'cleanup_pids "${HOST_PID}" "${CLIENT_PID}"' EXIT

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --grapple-test --log-file "${HOST_LOG}" --quit-after 6 --test-role host >"${HOST_OUT}" 2>&1 &
HOST_PID=$!
wait_for_log "${HOST_LOG}" '"event":"host_listening"' 10

"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --log-file "${CLIENT_LOG}" --quit-after 4 --test-role client >"${CLIENT_OUT}" 2>&1 &
CLIENT_PID=$!

wait_for_log "${CLIENT_LOG}" '"event":"join_connected"' 10
wait_for_log "${HOST_LOG}" '"event":"grapple_attached"' 10
wait_for_log "${CLIENT_LOG}" '"event":"grapple_remote"' 10
wait_for_log "${CLIENT_LOG}" '"active":true' 8
wait_for_log "${HOST_LOG}" '"event":"grapple_released"' 10
wait_for_log "${CLIENT_LOG}" '"active":false' 8

wait "${HOST_PID}" || true
HOST_STATUS=$?
HOST_PID=""
wait "${CLIENT_PID}" || true
CLIENT_PID=""

assert_no_script_error "${HOST_OUT}"
assert_no_script_error "${CLIENT_OUT}"
if [[ "${HOST_STATUS}" -ne 0 ]]; then
  echo "grapple sync host exited ${HOST_STATUS}" >&2
  cat "${HOST_OUT}" >&2
  cat "${HOST_LOG}" >&2
  exit 1
fi
assert_log "${CLIENT_LOG}" '"event":"grapple_remote"'
assert_log "${HOST_LOG}" '"ok":true'
echo "test_grapple_sync: ok port=${PORT}"
