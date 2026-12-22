#!/usr/bin/env bash
# Runs the two-process online duel test through a proxy that adds lag and packet loss.
# Usage: tools/run_online_lag_test.sh [godot-console-exe] [round trip ms] [loss %] [jitter ms] [seed]
# LAG_MODE=<mode> runs that mode of online_quality_test instead (port 7797), e.g. LAG_MODE=smooth.
# Uses the duel test's port (7791) and 7798, so don't run it beside the duel test.
set -u
GODOT="${1:-${GODOT:-godot}}"
RTT="${2:-100}"
LOSS="${3:-2}"
JITTER="${4:-10}"
SEED="${5:-1}"
cd "$(dirname "$0")/.."
SCENE=res://scenes/tests/online_duel_test.tscn
TARGET=7791
ARGS=""
if [ -n "${LAG_MODE:-}" ]; then
  SCENE=res://scenes/tests/online_quality_test.tscn
  TARGET=7797
  ARGS="--mode=$LAG_MODE"
fi
LOGS="$(mktemp -d)"
python tools/net_lag_proxy.py --listen 7798 --target "$TARGET" --rtt "$RTT" --loss "$LOSS" --jitter "$JITTER" --seed "$SEED" > "$LOGS/proxy.log" 2>&1 &
PROXY=$!
"$GODOT" --headless "$SCENE" -- --role=host $ARGS > "$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 1
"$GODOT" --headless "$SCENE" -- --role=client2 --join-port=7798 $ARGS > "$LOGS/client.log" 2>&1
CLIENT=$?
wait $HOST_PID
HOST=$?
wait $PROXY
cat "$LOGS"/*.log | grep -E "^\[|^proxy|SCRIPT ERROR|ERROR:|suspicious" | awk '{ if (seen[$0]++ < 3) print }'
rm -rf "$LOGS"
echo "lag test ($RTT ms, $LOSS % loss, $JITTER ms jitter): host exit $HOST, client exit $CLIENT"
[ $HOST -eq 0 ] && [ $CLIENT -eq 0 ]
