#!/usr/bin/env bash
# Runs the two-process online duel test: a headless host and a headless client on localhost.
# Usage: tools/run_online_test.sh [path-to-godot-console-exe] [test-scene-name]
set -u
GODOT="${1:-${GODOT:-godot}}"
cd "$(dirname "$0")/.."
SCENE="${2:-online_duel_test}"
LOG="online_$SCENE"
"$GODOT" --headless "res://scenes/tests/$SCENE.tscn" -- --role=host > "${LOG}_host.log" 2>&1 &
HOST_PID=$!
sleep 1
"$GODOT" --headless "res://scenes/tests/$SCENE.tscn" -- --role=client > "${LOG}_client.log" 2>&1
CLIENT=$?
wait $HOST_PID
HOST=$?
cat "${LOG}_host.log" "${LOG}_client.log" | grep -E "^\[(host|client)\]|SCRIPT ERROR|ERROR:"
rm -f "${LOG}_host.log" "${LOG}_client.log"
echo "host exit $HOST, client exit $CLIENT"
[ $HOST -eq 0 ] && [ $CLIENT -eq 0 ]
