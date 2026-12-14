#!/usr/bin/env bash
# Host attaches, swings, and releases. Checks the rope state and retained speed.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
LOG="${LOG_DIR}/grapple.log"
OUT="${LOG_DIR}/grapple.stdout"
rm -f "${LOG}" "${OUT}"

set +e
"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --grapple-test --log-file "${LOG}" --quit-after 6 --test-role host >"${OUT}" 2>&1
STATUS=$?
set -e

assert_no_script_error "${OUT}"
assert_no_script_error "${LOG}"
if [[ "${STATUS}" -ne 0 ]]; then
  echo "grapple test exited ${STATUS}" >&2
  cat "${OUT}" >&2
  cat "${LOG}" >&2 || true
  exit 1
fi
assert_log "${LOG}" '"event":"grapple_attached"'
assert_log "${LOG}" '"event":"grapple_released"'
assert_log "${LOG}" '"event":"grapple_test"'
assert_log "${LOG}" '"ok":true'

python3 - "${LOG}" <<'PY'
import json, sys
result = None
attached = False
released = False
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("{"):
            continue
        rec = json.loads(line)
        if rec.get("event") == "grapple_attached":
            attached = True
            target = rec.get("target", "")
            if target in ("", "Floor"):
                raise SystemExit(f"attached to unexpected target {target}")
        if rec.get("event") == "grapple_released":
            released = True
            before = float(rec.get("speed_before", 0))
            after = float(rec.get("speed_after", 0))
            if after + 0.05 < before * 0.9:
                raise SystemExit(f"release dropped speed from {before} to {after}")
        if rec.get("event") == "grapple_test":
            result = rec
if not attached or not released or result is None:
    raise SystemExit("missing attach, release, or result")
if not result.get("ok"):
    raise SystemExit(f"grapple result not ok: {result}")
if float(result.get("swing_moved", 0)) < 0.45:
    raise SystemExit("swing did not move the player")
horiz_at = float(result.get("horiz_at_release", 0))
horiz_after = float(result.get("horiz_after_release", 0))
if horiz_at >= 1.0 and float(result.get("release_y", 0)) >= 1.2 and horiz_after < horiz_at * 0.9:
    raise SystemExit(f"release lost horizontal speed from {horiz_at} to {horiz_after}")
print("grapple assertions passed", result.get("swing_moved"), result.get("speed_before_release"), result.get("speed_after_release"), horiz_at, horiz_after)
PY

echo "test_grapple: ok port=${PORT}"
