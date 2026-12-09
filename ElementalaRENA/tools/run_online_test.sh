#!/usr/bin/env bash
# Runs the two-process online duel test: a headless host and a headless client on localhost.
# Usage: tools/run_online_test.sh [path-to-godot-console-exe]
set -u
GODOT="${1:-${GODOT:-godot}}"
cd "$(dirname "$0")/.."
"$GODOT" --headless res://scenes/tests/online_duel_test.tscn -- --role=host > online_host.log 2>&1 &
HOST_PID=$!
sleep 1
"$GODOT" --headless res://scenes/tests/online_duel_test.tscn -- --role=client > online_client.log 2>&1
CLIENT=$?
wait $HOST_PID
HOST=$?
cat online_host.log online_client.log | grep -E "^\[(host|client)\]|SCRIPT ERROR|ERROR:"
rm -f online_host.log online_client.log
echo "host exit $HOST, client exit $CLIENT"
[ $HOST -eq 0 ] && [ $CLIENT -eq 0 ]
