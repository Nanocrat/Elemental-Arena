#!/usr/bin/env bash
# Runs the online quality checks (who may do what to whom, equal damage, leaving, host left).
# Usage: tools/run_online_quality_test.sh [godot-console-exe] [trust|damage|guard|status|charge|loadleave|hung|hostleft|hostleft_end] [players]
# `charge` and `guard` need 3 players, the others 2.
set -u
GODOT="${1:-${GODOT:-godot}}"
MODE="${2:-trust}"
PLAYERS="${3:-2}"
cd "$(dirname "$0")/.."
SCENE=res://scenes/tests/online_quality_test.tscn
LOGS="$(mktemp -d)"
"$GODOT" --headless "$SCENE" -- --role=host --mode="$MODE" --players="$PLAYERS" ${EXTRA:-} > "$LOGS/host.log" 2>&1 &
PIDS="$!"
sleep 1
for i in $(seq 2 "$PLAYERS"); do
  "$GODOT" --headless "$SCENE" -- --role="client$i" --mode="$MODE" --players="$PLAYERS" ${EXTRA:-} > "$LOGS/client$i.log" 2>&1 &
  PIDS="$PIDS $!"
done
STATUS=0
for pid in $PIDS; do
  wait "$pid" || STATUS=1
done
cat "$LOGS"/*.log | grep -E "^\[|SCRIPT ERROR|ERROR:|suspicious" | awk '{ if (seen[$0]++ < 3) print }'
rm -rf "$LOGS"
echo "online quality ($MODE, $PLAYERS players) exit $STATUS"
exit $STATUS
