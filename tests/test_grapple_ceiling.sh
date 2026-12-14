#!/usr/bin/env bash
# Grappling the ceiling should pull the player upward, not only across the floor.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/grapple-ceiling.log"
OUT="${LOG_DIR}/grapple-ceiling.stdout"
rm -f "${LOG}" "${OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --grapple-ceiling-test --log-file "${LOG}" --quit-after 5 --test-role host >"${OUT}" 2>&1
STATUS=$?
set -e

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "ceiling grapple test exited ${STATUS}" >&2
  cat "${OUT}" >&2
  cat "${LOG}" >&2 || true
  exit 1
fi
assert_log "${LOG}" '"event":"grapple_attached"'
assert_log "${LOG}" '"event":"ceiling_test"'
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
        if rec.get("event") == "ceiling_test":
            result = rec
if attached is None or result is None:
    raise SystemExit("missing ceiling attach or result")
if attached.get("target") != "PlatformA":
    raise SystemExit(f"expected an overhead attach, got {attached.get('target')}")
if not result.get("ok"):
    raise SystemExit(f"ceiling grapple did not lift the player: {result}")
if float(result.get("peak_y", 0)) < float(result.get("start_y", 0)) + 1.6:
    raise SystemExit(f"player did not rise toward the ceiling: {result}")
if float(result.get("peak_up", 0)) < 2.0:
    raise SystemExit(f"upward speed stayed too low: {result}")
print("ceiling grapple assertions passed", result.get("start_y"), result.get("peak_y"), result.get("peak_up"))
PY

echo "test_grapple_ceiling: ok port=${PORT}"
