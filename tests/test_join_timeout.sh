#!/usr/bin/env bash
# Joining a port with no host should fail instead of sitting connected.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
CLIENT_LOG="${LOG_DIR}/join-timeout-client.log"
CLIENT_OUT="${LOG_DIR}/join-timeout-client.stdout"
rm -f "${CLIENT_LOG}" "${CLIENT_OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --log-file "${CLIENT_LOG}" --quit-after 12 --test-role client >"${CLIENT_OUT}" 2>&1
CLIENT_STATUS=$?
set -e

if [[ "${CLIENT_STATUS}" -eq 0 ]]; then
  echo "join to a closed port exited 0" >&2
  cat "${CLIENT_OUT}" >&2
  cat "${CLIENT_LOG}" >&2 || true
  exit 1
fi

if ! grep -Eq '"event":"join_timeout"|"event":"connection_failed"' "${CLIENT_LOG}"; then
  echo "join failure was not logged" >&2
  cat "${CLIENT_LOG}" >&2 || true
  cat "${CLIENT_OUT}" >&2
  exit 1
fi

assert_no_script_error "${CLIENT_OUT}"
echo "test_join_timeout: ok port=${PORT}"
