#!/usr/bin/env bash
# Starts a headless host and checks that it listens with Jolt Physics.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/host.log"
OUT="${LOG_DIR}/host.stdout"
rm -f "${LOG}" "${OUT}"

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --log-file "${LOG}" --quit-after 2 >"${OUT}" 2>&1
STATUS=$?

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "host exited ${STATUS}" >&2
  cat "${OUT}" >&2
  exit 1
fi
assert_log "${LOG}" '"event":"host_listening"'
assert_log "${LOG}" '"physics_engine":"Jolt Physics"'
assert_log "${LOG}" '"event":"player_spawned"'
assert_log "${LOG}" '"event":"quit_after"'
echo "test_host: ok port=${PORT}"
