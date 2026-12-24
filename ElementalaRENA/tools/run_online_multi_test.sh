#!/usr/bin/env bash
# Runs the multi-process online test (D47): a headless host plus clients on localhost.
# Usage: tools/run_online_multi_test.sh [godot-console-exe] [teams|ffa|draft|koth|ult] [players] [host element for ult] [air: its ultimate from the air]
set -u
GODOT="${1:-${GODOT:-godot}}"
MODE="${2:-teams}"
PLAYERS="${3:-4}"
cd "$(dirname "$0")/.."
ARGS="--mode=$MODE --players=$PLAYERS ${4:+--element=$4} ${5:+--air}"
"$GODOT" --headless res://scenes/tests/online_multi_test.tscn -- --role=host $ARGS > online_multi_host.log 2>&1 &
PIDS="$!"
sleep 1
for i in $(seq 2 "$PLAYERS"); do
  "$GODOT" --headless res://scenes/tests/online_multi_test.tscn -- --role=client$i $ARGS > online_multi_client$i.log 2>&1 &
  PIDS="$PIDS $!"
done
STATUS=0
for pid in $PIDS; do
  wait "$pid" || STATUS=1
done
cat online_multi_*.log | grep -E "^\[|SCRIPT ERROR"
rm -f online_multi_*.log
echo "online multi ($MODE, $PLAYERS players) exit $STATUS"
exit $STATUS
