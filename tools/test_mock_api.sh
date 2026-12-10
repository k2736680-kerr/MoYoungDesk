#!/usr/bin/env bash
# E2E smoke for tools/mock_api_server.py against RustDesk-API-style contract.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PORT:-21115}"
HOST=127.0.0.1
BASE="http://$HOST:$PORT"

cleanup() {
  if [[ -n "${PID:-}" ]]; then kill "$PID" 2>/dev/null || true; fi
  if [[ -n "${PID2:-}" ]]; then kill "$PID2" 2>/dev/null || true; fi
}
trap cleanup EXIT

python3 "$ROOT/tools/mock_api_server.py" --host "$HOST" --port "$PORT" >/tmp/moyoung-mock-api.log 2>&1 &
PID=$!
sleep 0.4

echo "== register =="
REG=$(curl -sS -X POST "$BASE/api/register" -H 'Content-Type: application/json' \
  -d '{"username":"moyoung1","email":"m1@moyoung.local","password":"secret12"}')
echo "$REG" | python3 -c 'import sys,json; d=json.load(sys.stdin); assert d.get("type")=="registered", d'

echo "== login =="
LOGIN=$(curl -sS -X POST "$BASE/api/login" -H 'Content-Type: application/json' \
  -d '{"username":"moyoung1","password":"secret12","id":"123","uuid":"u","autoLogin":true,"type":"account"}')
TOKEN=$(echo "$LOGIN" | python3 -c 'import sys,json; d=json.load(sys.stdin); assert d.get("type")=="access_token" and d.get("access_token"); print(d["access_token"])')

echo "== currentUser =="
curl -sS -X POST "$BASE/api/currentUser" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"id":"123","uuid":"u"}' \
  | python3 -c 'import sys,json; d=json.load(sys.stdin); assert d.get("name")=="moyoung1", d'

echo "== bad login =="
CODE=$(curl -sS -o /tmp/badlogin.json -w '%{http_code}' -X POST "$BASE/api/login" \
  -H 'Content-Type: application/json' -d '{"username":"moyoung1","password":"wrong"}')
[[ "$CODE" == "401" ]]

# Unsupported register path
python3 "$ROOT/tools/mock_api_server.py" --host "$HOST" --port $((PORT+1)) --no-register >/tmp/moyoung-mock-api-noreg.log 2>&1 &
PID2=$!
sleep 0.4
echo "== register unsupported =="
CODE2=$(curl -sS -o /tmp/noreg.json -w '%{http_code}' -X POST "http://$HOST:$((PORT+1))/api/register" \
  -H 'Content-Type: application/json' \
  -d '{"username":"x","email":"x@y.z","password":"secret12"}')
[[ "$CODE2" == "404" ]]
python3 -c 'import json; d=json.load(open("/tmp/noreg.json")); assert "error" in d, d'

echo "OK mock API E2E passed"
