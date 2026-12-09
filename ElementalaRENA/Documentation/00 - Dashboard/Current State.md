# Current State

_Last audited: 2026-12-08. The code is the source of truth; this is a map, not proof._

## Snapshot
- Branch `online-foundation` @ `383ac3b` (project folder renamed `new-game-project` → `ElementalaRENA`). `master` and `hero-models` are behind. A stale worktree (`C:/Users/celci/orca/workspaces/Godot/bristlemouth`, branch `Osama/trace-element-attack-combo`) exists — **not authoritative**.
- New Fire fighter committed (D14); new Water fighter (D15); Earth and Lightning remakes in game (D16); Air remade (D17), so the player's whole roster is remade. All five remade fighters share `tools/blender/export_fighter_proto.py`. Blender `.blend1` backups are gitignored.
- 5 elements, each: 3-hit combo, 6 slotted abilities, ultimate → [[Elements]].
- 4 maps: Verdant Valley, Stone Arena (legacy), Cinder Caldera, Frostbound Harbour → [[Maps]].
- Modes: vs AI (Easy/Normal/Hard) and online 1v1 over ENet → [[Match Flow]], [[Networking Architecture]].

## Verification status
| Area | Status | Evidence |
|---|---|---|
| Kits, movement, combat, ultimates, Lightning, maps, match flow, online | Verified working (automated) | [[Testing Strategy]] → Latest run |
| Valley autumn set, story scenes, 3-floor castle | Verified by `valley_test` (paths to and standing on hall, terrace, galleries) + in-game screenshots; not hand-played | [[Session - 2026-12-08 - Valley Assets and Castle]] |
| HUD restyle + icons | Implemented, not verified automatically (screenshots only) | — |
| Menu UI rebuild (main menu, element select with five fighters, match setup with map previews, credits, restyled settings/lobby/pause/results) | Flow verified by `menu_flow_test`; look by screenshots (`build/menu_ui/`); not hand-played | [[Session - 2026-12-09 - Menu UI Rebuild]] |
| 2026-12-09 balance batch (Lightning 1.5x damage taken, Static slow, breakable stone, Fire punches, Ice Snipe/E shield, Frostbind lock, ult carry-over, homing Ball Lightning, HUD gauges/plates/square slots, dusk valley) | New checks in `new_moves_test`; all 16 suites + online pass; HUD/valley by screenshots (`build/batch_preview/`); not hand-played | [[Session - 2026-12-09 - Balance Batch]] |
| 2026-12-09 batch two (knockdown cap + wake-up roll, auto energy, Fire autos build heat, Frost Field, orb Blink, wall kick + wall-run clips, UI scaling, Earth/heal/cooldown tuning) | Checks in `new_moves_test`; all suites + online test; wall run by screenshots (`build/batch_preview/wallrun_*.png`); not hand-played | [[Session - 2026-12-09 - Balance Batch Two]] |
| `*_visual_test` scenes | Implemented, not verified (manual viewing) | — |
| Fire flipbook | Generated + previewed, **not integrated** | `tools/generate_fire_flipbook.py` |
| New Fire fighter model (faceted anatomy, hair, clothing, pauldron, rigged) | **Player's Fire model** (`prototypes/fire_fighter_proto.glb`); real animations checked by preview captures; all suites pass; not hand-played; Smart UVs (flat colours); AI Fire still the old rival model | [[Session - 2026-12-08 - Fire Fighter Prototype]] |
| New Water fighter model (female, long hair, faceted anatomy, asymmetric outfit, rigged) | **Player's Water model** (`prototypes/water_fighter_proto.glb`); real animations checked by preview captures; not hand-played; UVs (Smart UV, flat colours); AI Water still the old rival model |
| New Earth (bulky armour) / Lightning (refined original outfit) fighter models | **Player's Earth and Lightning models** (`prototypes/earth_fighter_proto.glb`, `lightning_fighter_proto.glb`); real animations checked by preview captures; not hand-played; UVs (Smart UV); AI still the old rival models | [[Session - 2026-12-08 - Water Fighter]] |
| New Air fighter model (white ponytail, robe, rigged) | **Player's Air model** (`prototypes/air_fighter_proto.glb`); `match_flow_test` checks `AF_Body`; in-game screenshots; not hand-played; AI Air still the old rival model | [[Session - 2026-12-09 - Air Fighter]] |
| AI use of Counter Surge, Tide Guard, Blink | Not implemented (`ai_max_range = 0`) | their `.tres` files |
| Chain Lightning | Deprecated (in no loadout) | grep |

## Open work (top)
1. Castle: breakable/interactable props (owner: later); migrate shrines and waterfall to Blender (ruins and lake bridge done 2026-12-08) ([[Blender Workflow]]).
2. Integrate fire flipbook (4 tinted emitters + flash/hitstop/shake) — awaiting owner go-ahead.
2a. All five remade fighters are in game (D14-D17): hand-play them; rival variants for the AI (all rivals are still old models).
3. UI: front end rebuilt to the owner's concept (D18, [[Menu UI Design]]), not hand-played yet; still to do: HUD restyle to match, real credits, final stat values, versus screen, remapping, training room.
4. Health bar is now a plate-style bar (placeholder until final art).
5. Earth/Air/Lightning arenas; retire Stone Arena.

See [[Roadmap]], [[Known Bugs]], [[Technical Debt]].
