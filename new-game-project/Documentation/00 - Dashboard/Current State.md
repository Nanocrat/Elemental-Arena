# Current State

_Last audited: 2026-12-08. The code is the source of truth; this is a map, not proof._

## Snapshot
- Branch `online-foundation` @ `d612999`. `master` and `hero-models` are behind. A stale worktree (`C:/Users/celci/orca/workspaces/Godot/bristlemouth`, branch `Osama/trace-element-attack-combo`) exists — **not authoritative**.
- New Fire fighter committed (D14); new Water fighter in game, uncommitted (D15). Blender `.blend1` backups are gitignored.
- 5 elements, each: 3-hit combo, 6 slotted abilities, ultimate → [[Elements]].
- 4 maps: Verdant Valley, Stone Arena (legacy), Cinder Caldera, Frostbound Harbour → [[Maps]].
- Modes: vs AI (Easy/Normal/Hard) and online 1v1 over ENet → [[Match Flow]], [[Networking Architecture]].

## Verification status
| Area | Status | Evidence |
|---|---|---|
| Kits, movement, combat, ultimates, Lightning, maps, match flow, online | Verified working (automated) | [[Testing Strategy]] → Latest run |
| Valley autumn set, story scenes, 3-floor castle | Verified by `valley_test` (paths to and standing on hall, terrace, galleries) + in-game screenshots; not hand-played | [[Session - 2026-12-08 - Valley Assets and Castle]] |
| HUD restyle + icons | Implemented, not verified automatically (screenshots only) | — |
| `*_visual_test` scenes | Implemented, not verified (manual viewing) | — |
| Fire flipbook | Generated + previewed, **not integrated** | `tools/generate_fire_flipbook.py` |
| New Fire fighter model (faceted anatomy, hair, clothing, pauldron, rigged) | **Player's Fire model** (`prototypes/fire_fighter_proto.glb`); real animations checked by preview captures; all suites pass; not hand-played; no UVs; AI Fire still the old rival model | [[Session - 2026-12-08 - Fire Fighter Prototype]] |
| New Water fighter model (female, long hair, faceted anatomy, asymmetric outfit, rigged) | **Player's Water model** (`prototypes/water_fighter_proto.glb`); real animations checked by preview captures; not hand-played; no UVs; AI Water still the old rival model | [[Session - 2026-12-08 - Water Fighter]] |
| AI use of Counter Surge, Tide Guard, Blink | Not implemented (`ai_max_range = 0`) | their `.tres` files |
| Chain Lightning | Deprecated (in no loadout) | grep |

## Open work (top)
1. Castle: breakable/interactable props (owner: later); migrate shrines and waterfall to Blender (ruins and lake bridge done 2026-12-08) ([[Blender Workflow]]).
2. Integrate fire flipbook (4 tinted emitters + flash/hitstop/shake) — awaiting owner go-ahead.
2a. New Fire (D14) and Water (D15) fighters are in game: hand-play them; UVs; rival variants for the AI; then the next fighter (Earth) to [[Character Art Direction]] (one at a time, approval before integrating).
3. UI flow: character-select overlap, map select, versus/results, pause/settings, remapping, training room.
4. Final health bar design (medallion bar is a placeholder).
5. Earth/Air/Lightning arenas; retire Stone Arena.

See [[Roadmap]], [[Known Bugs]], [[Technical Debt]].
