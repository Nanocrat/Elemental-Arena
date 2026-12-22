# Session - 2026-12-22 - Version 2

## Goal
The owner's "triple A" list, worked through with subagents, then published to the launcher.

## Changes Made
Decisions D78-D84: clear view and hit marker, own sounds and music for every element, accessibility panel, Shadow's side sees through his mist, online fairness and limits. Masquerade no longer steps Shadow through walls. New tools: `tools/audio/`, `tools/balance/`, `tools/run_online_quality_test.sh`, `tools/run_online_lag_test.sh`.

## Tests Performed
See [[Testing Strategy]] → Latest run. Launcher test passes; the packed game starts.

## Unresolved Issues
- Not hand-played; not tried over the real internet or on another PC.
- AI fixes from the bot fights, then pace and ultimate charge: [[Known Bugs]]. Results: `build/balance/hard_summary.md`, `normal_summary.md`.
- Release upload: when memory is short, run `publish_update.sh --dry-run`, check it, then upload `build/feed/` with `gh release create`.
