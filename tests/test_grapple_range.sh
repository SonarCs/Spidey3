#!/usr/bin/env bash
# A grapple should attach within max_range, including targets past the old short limit.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/grapple-range.log"
OUT="${LOG_DIR}/grapple-range.stdout"
rm -f "${LOG}" "${OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --grapple-range-test --log-file "${LOG}" --quit-after 4 --test-role host >"${OUT}" 2>&1
STATUS=$?
set -e

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "range grapple test exited ${STATUS}" >&2
  cat "${OUT}" >&2
  cat "${LOG}" >&2 || true
  exit 1
fi
assert_log "${LOG}" '"event":"grapple_attached"'
assert_log "${LOG}" '"event":"range_test"'
assert_log "${LOG}" '"ok":true'

python3 - "${LOG}" <<'PY'
import json, sys
attached = None
result = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("{"):
            continue
        rec = json.loads(line)
        if rec.get("event") == "grapple_attached":
            attached = rec
        if rec.get("event") == "range_test":
            result = rec
if attached is None or result is None:
    raise SystemExit("missing range attach or result")
if float(result.get("distance", 0)) <= 28.0:
    raise SystemExit(f"attach was not beyond the old short range: {result}")
if float(result.get("distance", 0)) > 255.0:
    raise SystemExit(f"attach exceeded the default max range: {result}")
print("range grapple assertions passed", result.get("distance"), attached.get("target"))
PY

echo "test_grapple_range: ok port=${PORT}"
