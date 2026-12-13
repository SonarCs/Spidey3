#!/usr/bin/env bash
# Shared helpers for headless multiplayer tests.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT:-godot}"
LOG_DIR="${ROOT}/logs/tests"
mkdir -p "${LOG_DIR}"

godot_import() {
  "${GODOT_BIN}" --headless --path "${ROOT}" --import --quit >/tmp/spidey-import.log 2>&1 || {
    # --import may already quit; treat a missing project cache as failure later.
    true
  }
  if [[ ! -d "${ROOT}/.godot" ]]; then
    echo "import failed; see /tmp/spidey-import.log" >&2
    cat /tmp/spidey-import.log >&2 || true
    return 1
  fi
}

free_port() {
  python3 - <<'PY'
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
}

wait_for_log() {
  local file="$1"
  local pattern="$2"
  local timeout="${3:-12}"
  local start
  start="$(date +%s)"
  while true; do
    if [[ -f "${file}" ]] && grep -q "${pattern}" "${file}"; then
      return 0
    fi
    if (( "$(date +%s)" - start >= timeout )); then
      echo "timeout waiting for '${pattern}' in ${file}" >&2
      if [[ -f "${file}" ]]; then
        echo "----- ${file} -----" >&2
        cat "${file}" >&2
      fi
      return 1
    fi
    sleep 0.15
  done
}

assert_log() {
  local file="$1"
  local pattern="$2"
  if ! grep -q "${pattern}" "${file}"; then
    echo "missing '${pattern}' in ${file}" >&2
    cat "${file}" >&2 || true
    return 1
  fi
}

assert_no_script_error() {
  local file="$1"
  if [[ -f "${file}" ]] && grep -Eq "SCRIPT ERROR|Parse Error|ERROR: Failed" "${file}"; then
    echo "script error in ${file}" >&2
    cat "${file}" >&2
    return 1
  fi
}

cleanup_pids() {
  local pid
  for pid in "$@"; do
    if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
      kill "${pid}" 2>/dev/null || true
      wait "${pid}" 2>/dev/null || true
    fi
  done
}
