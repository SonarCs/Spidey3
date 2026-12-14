#!/usr/bin/env bash
# Run every automated multiplayer check. Agents should use this entry point.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}"

if ! command -v "${GODOT:-godot}" >/dev/null 2>&1; then
  echo "godot binary not found; set GODOT to the Godot 4 executable" >&2
  exit 1
fi

echo "Godot: $("${GODOT:-godot}" --version)"
bash "${ROOT}/tests/test_host.sh"
bash "${ROOT}/tests/test_join.sh"
bash "${ROOT}/tests/test_join_timeout.sh"
bash "${ROOT}/tests/test_sync.sh"
bash "${ROOT}/tests/test_two_instance.sh"
bash "${ROOT}/tests/test_grapple.sh"
bash "${ROOT}/tests/test_grapple_ceiling.sh"
bash "${ROOT}/tests/test_grapple_elastic.sh"
bash "${ROOT}/tests/test_grapple_range.sh"
bash "${ROOT}/tests/test_momentum.sh"
bash "${ROOT}/tests/test_grapple_sync.sh"
bash "${ROOT}/tests/test_tune.sh"
echo "all tests passed"
