# Current State

_Last audited: 2026-12-08. The code is the source of truth; this is a map, not proof._

## Snapshot
- Branch `online-foundation` @ `383ac3b` (project folder renamed `new-game-project` → `ElementalaRENA`). `master` and `hero-models` are behind. A stale worktree (`C:/Users/celci/orca/workspaces/Godot/bristlemouth`, branch `Osama/trace-element-attack-combo`) exists — **not authoritative**.
- New Fire fighter committed (D14); new Water fighter (D15); Earth and Lightning remakes in game (D16); Air remade (D17), so the player's whole roster is remade. All five remade fighters share `tools/blender/export_fighter_proto.py`. Blender `.blend1` backups are gitignored.
- 6 elements (Shadow added 2026-12-09, D19), each: 3-hit combo, 6 slotted abilities, ultimate → [[Elements]].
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
| Shadow fighter (D19: masked model, Dread/blind/Fade, 6 abilities + Nightfall, Mixamo palms/idle, 6-fighter menu) | `shadow_test` (78 checks) + all suites + online (incl. a Shadow phase) pass; in-game and menu screenshots (`build/shadow_preview/`); painted icons; crimson AI variant; not hand-played | [[Session - 2026-12-09 - Shadow Fighter]] |
| Shadow Phase 0 (D20: no frailty, free palms, 3 s ink Fade, Nightfall dusk + aura for the caster, recast glow, Alt recovery slot) | `shadow_test` + all suites + online test; screenshots `build/phase0/`; not hand-played | [[Session - 2026-12-09 - Shadow Phase 0]] |
| Developer training mode (D21: menu TRAINING, Stone Arena, F1 dev panel, damage readout) | `training_test` + menu/match-flow/shadow suites; screenshots `build/phase1/`; not hand-played; full suite run pending | [[Session - 2026-12-09 - Training Mode]] |
| Phase 3 pacing (D22: 280 HP, free autos, combo ≤ 28, finisher recovery, ult charge 0.5/s + 0.2 dealt + 0.15 taken, ults 75-90, Lightning 1 dodge, `GameClock` for gameplay timers) | Touched suites pass; `pacing_sim` decided rounds 43 → 77 s mean; not hand-played; full suite + online run pending | [[Session - 2026-12-09 - Pacing Pass]] |
| Shadow rework (D23: Umbra, Shadow Meld, orb Hungering Dark, Grasping Dark from shadows, Double mirrors Meld/maw) | `shadow_test` + touched suites pass; screenshots `build/phase4/mechanics.png`; not hand-played; wall meld added 2026-12-10 (`build/phase4/wall_meld.png`) | [[Session - 2026-12-09 - Shadow Rework]] |
| Phase 5 UI (diamond ultimate, decal ground markers) | Screenshots `build/phase5/`; full suite + online run 2026-12-10 (see [[Testing Strategy]]); not hand-played | [[Session - 2026-12-10 - UI Pass]] |
| Roster passes + minimal UI (D24: shared gauges, Water Wet/Freeze/Shatter, Earth Fortitude armour, Air juggle + Typhoon, Lightning Charge, Fire Heat Vent + hot trail, five-axis stats, minimal HUD/menus) | `roster_test` + all 19 suites + online test; screenshots `build/polish/`; not hand-played | [[Session - 2026-12-10 - Roster and Polish]] |
| Element select stages + HUD-tile menus (D25: per-element stages, drag/stick turn, element and kit tiles, tile buttons) | `menu_flow_test` (stage per element, drag turns, kit row), match_flow, training; screenshots `build/polish/stages.png`; not hand-played | [[Session - 2026-12-10 - Roster and Polish]] |
| AI use of Counter Surge, Tide Guard, Blink | Not implemented (`ai_max_range = 0`) | their `.tres` files |
| Chain Lightning | Deprecated (in no loadout) | grep |

## Open work (top)
0. **Owner feedback plan (2026-12-09):** Phase 0 Shadow fixes and Phase 1 training mode done; Phase 2 [[Roster Design Philosophy]] approved (D22); Phase 3 pacing done; Phase 4 Shadow done (owner-picked combo B with a sped-up Hurricane Kick, ink trails instead of the purple arc); Meld into walls done 2026-12-10; Phase 5 UI done (diamond ultimate, terrain-following decal markers). 2026-12-10: all six fighters reworked to the philosophy (D24), minimal HUD + menus, 2D-effects tool shortlist ([[2D Effects Tools]]). Next: hand-play and tune; pick an art tool, Phase 5 UI, art MCP last. Full suite run pending until the phases end.
1. Castle: breakable/interactable props (owner: later); migrate shrines and waterfall to Blender (ruins and lake bridge done 2026-12-08) ([[Blender Workflow]]).
2. Integrate fire flipbook (4 tinted emitters + flash/hitstop/shake) — awaiting owner go-ahead.
2a. All five remade fighters are in game (D14-D17): hand-play them; rival variants for the AI (all rivals are still old models).
3. UI: front end rebuilt to the owner's concept (D18, [[Menu UI Design]]), not hand-played yet; still to do: HUD restyle to match, real credits, final stat values, versus screen, remapping.
4. Health bar is now a plate-style bar (placeholder until final art).
5. Earth/Air/Lightning arenas; retire Stone Arena.

See [[Roadmap]], [[Known Bugs]], [[Technical Debt]].
