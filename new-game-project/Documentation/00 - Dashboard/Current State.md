# Current State

_Last audited: 2026-12-07. The code is the source of truth; this is a map, not proof._

## Snapshot
- Branch `online-foundation` @ `61a144b` (Frostbound Harbour). `master` and `hero-models` are behind. A stale worktree (`C:/Users/celci/orca/workspaces/Godot/bristlemouth`, branch `Osama/trace-element-attack-combo`, 26 commits behind, its own uncommitted edits) exists — **not authoritative**.
- **Uncommitted at audit time:** HUD restyle (`scripts/ui/match_hud.gd`, `ui_kit.gd`, `main_menu.gd`), painted icons `assets/ui/icons/`, `tools/generate_ability_icons.py`, `tools/generate_fire_flipbook.py`, this vault, `CLAUDE.md`, `.claude/`.
- 5 elements, each: 3-hit combo, 6 slotted abilities, ultimate → [[Elements]].
- 4 maps: Verdant Valley, Stone Arena (legacy), Cinder Caldera, Frostbound Harbour → [[Maps]].
- Modes: vs AI (Easy/Normal/Hard) and online 1v1 over ENet → [[Match Flow]], [[Networking Architecture]].

## Verification status
| Area | Status | Evidence |
|---|---|---|
| Kits, movement, combat, ultimates, Lightning, maps, match flow, online | Verified working (automated) | [[Testing Strategy]] → Latest run |
| HUD restyle + icons | Implemented, not verified automatically (screenshots only) | — |
| `*_visual_test` scenes | Implemented, not verified (manual viewing) | — |
| Fire flipbook | Generated + previewed, **not integrated** | `tools/generate_fire_flipbook.py` |
| AI use of Counter Surge, Tide Guard, Blink | Not implemented (`ai_max_range = 0`) | their `.tres` files |
| Chain Lightning | Deprecated (in no loadout) | grep |

## Open work (top)
1. Integrate fire flipbook (4 tinted emitters + flash/hitstop/shake) — awaiting owner go-ahead.
2. UI flow: character-select overlap, map select, versus/results, pause/settings, remapping, training room.
3. Final health bar design (medallion bar is a placeholder).
4. Earth/Air/Lightning arenas; retire Stone Arena.

See [[Roadmap]], [[Known Bugs]], [[Technical Debt]].
