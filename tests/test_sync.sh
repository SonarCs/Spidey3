#!/usr/bin/env bash
# Checks that movement on the server is replicated to the other peer.
set -euo pipefail
source "$(dirname "$0")/common.sh"

godot_import
PORT="$(free_port)"
HOST_LOG="${LOG_DIR}/sync-host.log"
CLIENT_LOG="${LOG_DIR}/sync-client.log"
HOST_OUT="${LOG_DIR}/sync-host.stdout"
CLIENT_OUT="${LOG_DIR}/sync-client.stdout"
rm -f "${HOST_LOG}" "${CLIENT_LOG}" "${HOST_OUT}" "${CLIENT_OUT}"

HOST_PID=""
CLIENT_PID=""
trap 'cleanup_pids "${HOST_PID}" "${CLIENT_PID}"' EXIT

"${GODOT_BIN}" --headless --path "${ROOT}" -- --host --port "${PORT}" --auto-move --log-file "${HOST_LOG}" --quit-after 7 --test-role host >"${HOST_OUT}" 2>&1 &
HOST_PID=$!
wait_for_log "${HOST_LOG}" '"event":"host_listening"' 10

"${GODOT_BIN}" --headless --path "${ROOT}" -- --join 127.0.0.1 --port "${PORT}" --auto-move --log-file "${CLIENT_LOG}" --quit-after 5 --test-role client >"${CLIENT_OUT}" 2>&1 &
CLIENT_PID=$!

wait_for_log "${CLIENT_LOG}" '"count":2' 10
wait_for_log "${HOST_LOG}" '"count":2' 10
sleep 2.2

wait "${CLIENT_PID}"
CLIENT_STATUS=$?
CLIENT_PID=""
wait "${HOST_PID}" || true
HOST_STATUS=$?
HOST_PID=""

if [[ "${CLIENT_STATUS}" -ne 0 || "${HOST_STATUS}" -ne 0 ]]; then
  echo "sync processes failed client=${CLIENT_STATUS} host=${HOST_STATUS}" >&2
  cat "${HOST_OUT}" >&2
  cat "${CLIENT_OUT}" >&2
  exit 1
fi

assert_no_script_error "${HOST_OUT}"
assert_no_script_error "${CLIENT_OUT}"

python3 - "${HOST_LOG}" "${CLIENT_LOG}" <<'PY'
import json, sys

def states(path):
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith("{"):
                continue
            rec = json.loads(line)
            if rec.get("event") == "state" and rec.get("count") == 2:
                rows.append(rec)
    return rows

def by_id(rec):
    return {int(p["id"]): p for p in rec.get("players", [])}

def dist(a, b):
    return sum((float(a[i]) - float(b[i])) ** 2 for i in range(3)) ** 0.5

host = states(sys.argv[1])
client = states(sys.argv[2])
if len(host) < 2 or len(client) < 2:
    raise SystemExit(f"not enough state samples host={len(host)} client={len(client)}")

h0, h1 = by_id(host[0]), by_id(host[-1])
c0, c1 = by_id(client[0]), by_id(client[-1])
if 1 not in h0 or len(h0) < 2:
    raise SystemExit(f"host state missing players: {h0.keys()}")

moved_host = dist(h0[1]["pos"], h1[1]["pos"])
other_ids = [i for i in h0.keys() if i != 1]
if not other_ids:
    raise SystemExit("host never saw the second player")
other = other_ids[0]
moved_client_on_host = dist(h0[other]["pos"], h1[other]["pos"])

if 1 not in c1 or other not in c1:
    # client peer id is the remote id; host is 1
    raise SystemExit(f"client state missing players: {list(c1.keys())}")

moved_host_on_client = dist(c0[1]["pos"], c1[1]["pos"]) if 1 in c0 else 0.0
client_ids = [i for i in c0.keys() if i != 1]
moved_self_on_client = dist(c0[client_ids[0]]["pos"], c1[client_ids[0]]["pos"]) if client_ids else 0.0

print(f"host moved {moved_host:.3f}")
print(f"client moved on host {moved_client_on_host:.3f}")
print(f"host moved on client {moved_host_on_client:.3f}")
print(f"client moved on client {moved_self_on_client:.3f}")

failures = []
if moved_host < 0.4:
    failures.append("host player did not move on the server")
if moved_client_on_host < 0.4:
    failures.append("client input did not move the client player on the server")
if moved_host_on_client < 0.3:
    failures.append("host movement was not replicated to the client")
if moved_self_on_client < 0.3:
    failures.append("client player movement was not replicated back to the client")
if failures:
    raise SystemExit("; ".join(failures))
print("sync assertions passed")
PY

echo "test_sync: ok port=${PORT}"
