#!/usr/bin/env bash
# Runs the animation audit, one process per element in parallel. Usage: audit.sh <godot console exe> <out folder> [extra options]
GV="$1"; OUT="$2"; shift 2; mkdir -p "$OUT"
for e in fire water earth air lightning shadow steel; do
	timeout 110 "$GV" --headless --fixed-fps 60 --path . res://tools/anim_audit/anim_audit.tscn -- --only=$e "$@" < /dev/null > "$OUT/$e.txt" 2>&1 &
done
wait
grep -h "^TOTAL" "$OUT"/*.txt
