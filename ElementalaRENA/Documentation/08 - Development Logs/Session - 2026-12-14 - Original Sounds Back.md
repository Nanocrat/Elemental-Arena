# Session - 2026-12-14 - Original Sounds Back

## Objective
Owner: the CC0 sounds found online don't fit the elements; use our original generated sounds everywhere, including the character select screen.

## Investigation
`Sfx` loads `assets/audio/generated/` first, then lets `assets/audio/sfx/` (the CC0 builds, D36) replace sounds with the same name. Every CC0 sound had a generated version. The select screen plays `ui_click`/`ui_hover` (already generated) and, on a pick, `MainMenu.CAST_SOUNDS[element]`; Shadow borrowed Water's `whip_crack`.

## Changes Made
- Removed every file in `assets/audio/sfx/` (WAVs, imports, CREDITS.md), so all sounds come from `generated/` (D53).
- Shadow's select-screen pick sound → `shadow_whoosh`.
- `assets/audio/README.md` rewritten; Godot moved to `Desktop/Godot Engine/` on this machine, so the path in CLAUDE.md, test-runner agent, Testing Strategy, Development Environment and `tools/build_windows.sh` was updated (and `$GV` quoted).

## Files Modified
`assets/audio/sfx/*` (deleted), `assets/audio/README.md`, `scripts/ui/main_menu.gd`, `tools/build_windows.sh`, `CLAUDE.md`, `.claude/agents/test-runner.md`, vault notes (Audio, Owner Preferences, Decision Log, Technical Debt, Current State, Testing Strategy, Development Environment).

## Tests Performed
`match_flow_test`, `menu_flow_test`: pass. Exe rebuilt.

## Results
Game uses only our generated sounds.

## Unresolved Issues
Not listened to in game by Claude. Generated sounds are simple synth placeholders; if any element still sounds off, improve `tools/generate_placeholder_sfx.py` for that sound.

## Recommended Next Steps
Owner plays and flags any sound that doesn't fit.
