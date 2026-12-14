#!/usr/bin/env bash
# A fast grapple away from the hook should stretch, then pull the other way.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/grapple-elastic.log"
OUT="${LOG_DIR}/grapple-elastic.stdout"
rm -f "${LOG}" "${OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --grapple-elastic-test --log-file "${LOG}" --quit-after 5 --test-role host >"${OUT}" 2>&1
STATUS=$?
set -e

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "elastic grapple test exited ${STATUS}" >&2
  cat "${OUT}" >&2
  cat "${LOG}" >&2 || true
  exit 1
fi
assert_log "${LOG}" '"event":"grapple_attached"'
assert_log "${LOG}" '"event":"elastic_test"'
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
        if rec.get("event") == "elastic_test":
            result = rec
if attached is None or result is None:
    raise SystemExit("missing elastic attach or result")
if attached.get("target") != "WallWest":
    raise SystemExit(f"expected a west wall attach, got {attached.get('target')}")
if not result.get("ok"):
    raise SystemExit(f"elastic grapple did not stretch then reverse: {result}")
if float(result.get("early_vx", 0)) <= 4.0:
    raise SystemExit(f"momentum was cancelled immediately: {result}")
if float(result.get("peak_stretch", 0)) < 0.2:
    raise SystemExit(f"rope did not stretch: {result}")
if float(result.get("reverse_time", 0)) < 0.08:
    raise SystemExit(f"direction reversed before the rope stretched: {result}")
print("elastic grapple assertions passed", result.get("early_vx"), result.get("peak_stretch"), result.get("reverse_time"))
PY

echo "test_grapple_elastic: ok port=${PORT}"
