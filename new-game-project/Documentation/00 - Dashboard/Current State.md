# Current State

_Last audited: 2026-12-08. The code is the source of truth; this is a map, not proof._

## Snapshot
- Branch `online-foundation` @ `61a144b` (Frostbound Harbour). `master` and `hero-models` are behind. A stale worktree (`C:/Users/celci/orca/workspaces/Godot/bristlemouth`, branch `Osama/trace-element-attack-combo`, 26 commits behind, its own uncommitted edits) exists — **not authoritative**.
- **Uncommitted at audit time:** HUD restyle (`scripts/ui/match_hud.gd`, `ui_kit.gd`, `main_menu.gd`), painted icons `assets/ui/icons/`, `tools/generate_ability_icons.py`, `tools/generate_fire_flipbook.py`, this vault, `CLAUDE.md`, `.claude/`. Added 2026-12-08 (uncommitted): Blender Workflow (D12), autumn set (`autumn_set.glb`, `build_props.py`), castle kit (`castle_kit.glb` + textures, `build_castle_kit.py`, `painted_textures.py`), rebuilt `castle_builder.gd`, valley tree/rock/story-scene placement; old `trees.glb` + `build_trees.py` deleted.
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
| AI use of Counter Surge, Tide Guard, Blink | Not implemented (`ai_max_range = 0`) | their `.tres` files |
| Chain Lightning | Deprecated (in no loadout) | grep |

## Open work (top)
1. Castle: breakable/interactable props (owner: later); migrate shrines and waterfall to Blender (ruins and lake bridge done 2026-12-08) ([[Blender Workflow]]).
2. Integrate fire flipbook (4 tinted emitters + flash/hitstop/shake) — awaiting owner go-ahead.
3. UI flow: character-select overlap, map select, versus/results, pause/settings, remapping, training room.
4. Final health bar design (medallion bar is a placeholder).
5. Earth/Air/Lightning arenas; retire Stone Arena.

See [[Roadmap]], [[Known Bugs]], [[Technical Debt]].
