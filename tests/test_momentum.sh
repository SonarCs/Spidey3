#!/usr/bin/env bash
# Airborne speed above walk speed should stay with the player.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/momentum.log"
OUT="${LOG_DIR}/momentum.stdout"
rm -f "${LOG}" "${OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --momentum-test --log-file "${LOG}" --quit-after 5 --test-role host >"${OUT}" 2>&1
STATUS=$?
set -e

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "momentum test exited ${STATUS}" >&2
  cat "${OUT}" >&2
  cat "${LOG}" >&2 || true
  exit 1
fi
assert_log "${LOG}" '"event":"momentum_test"'
assert_log "${LOG}" '"ok":true'

python3 - "${LOG}" <<'PY'
import json, sys
result = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("{"):
            continue
        rec = json.loads(line)
        if rec.get("event") == "momentum_test":
            result = rec
if result is None:
    raise SystemExit("missing momentum result")
start = float(result.get("start_speed", 0))
end = float(result.get("end_speed", 0))
if end < start * 0.8:
    raise SystemExit(f"momentum not kept: start {start} end {end}")
print(f"momentum kept start={start:.3f} end={end:.3f}")
PY

echo "test_momentum: ok port=${PORT}"
