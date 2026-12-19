# Technical Debt

- `README.md` is outdated (4 elements, 2 maps, says no networking).
- Element colours defined twice with different values: `MatchSettings.ELEMENT_COLORS` and `UiKit.ELEMENT_COLORS`.
- `ValleyBuilder` duplicates heightfield/navigation code now in `ArenaBuilder`.
- Stone Arena is legacy, but the online test depends on its index (D7 in [[Decision Log]]).
- Chain Lightning (`resources/abilities/lightning_chain.tres` + executor) is in no loadout (kept for possible multi-player modes).
- `assets/animations/Wall_Parkour/` and `wall_parkour_*_preview` scenes are only used by previews (superseded by `wall_run/`).
- `scenes/arenas/test_arena.tscn` (old training room) is only used by `*_visual_test` scenes; menu TRAINING uses Stone Arena instead.
- `character_movement.gd` and `player_animation_controller.gd` are ~1k lines each.
- No automated HUD/menu tests; visual tests are manual.
- Export templates not installed (D8).
- Visible geometry still built from Godot primitives, against [[Blender Workflow]] (D12): Valley shrines, waterfall (`valley_dressing.gd`, `valley_builder.gd`), Cinder Caldera, Frostbound Harbour (`caldera_builder.gd`, `harbor_builder.gd`, `arena_builder.gd`), Stone Arena.
- Blender models (heroes, `autumn_set.glb`) use vertex colours without UVs or painted textures (D12); `castle_kit.glb` is textured.
- Castle kit textures are procedural imitations of the owner's reference pack, not artist-painted.
- `build_castle_kit.py` keeps its own mesh `Builder`, separate from the one in `build_props.py`.
- New Fire fighter (D14): flat material colours (Smart UVs exist, no painted textures); the AI's Fire still uses the old `fire_rival.glb`; coat tails can clip the legs in extreme poses (no cloth sim); `fire_hero.glb` is unused but kept for revert; `fire_fighter.blend` is an ~11 MB binary in git.
- New Water fighter (D15): UVs now (Smart UV); AI still `water_rival.glb`, `water_hero.glb` kept for revert, `.blend` binary in git); long hair and the long left skirt panel are rigid-weighted (no cloth sim), so they can clip in fast moves.
- Remade Air (D17): AI still `air_rival.glb`, `air_hero.glb` kept for revert; the robe skirt and ponytail have no cloth sim: front panels follow their thigh almost fully (fixed the thigh cutting through them when running), back panels ride the pelvis; a small skin gap shows at the armpits with the arms down; `.blend` binary in git.
- Remade Earth/Lightning (D16): AI still `earth_rival.glb`/`lightning_rival.glb`; tassets/tabard/streamers are weight-gradient cloth (no sim) and can clip in extreme poses; `.blend` binaries in git.
- **Online stone smash (2026-12-09):** `StoneWall.smash` runs only on the victim's own machine; online, the other peer keeps the wall/pillar and a client's smash damage is dropped. Route it through NetSync if online walls matter.
- **Ice Snipe icon (2026-12-09):** no painted icon yet (`assets/ui/icons/water_ice_snipe.png`); the HUD draws the `charge` glyph. Needs owner preview first.
- **Ice Snipe animation:** reuses `bend/rail_charge` as the draw pose; there is no bow clip in the libraries.
- **Wall-run clips (2026-12-09; fallback only since D52, Mixamo wall moves replaced them):** `assets/animations/wall_run/wall_run.glb`, retargeted by `tools/blender/retarget_wall_run.py` from uisco's free "UE4 Mannequin Wall Running Animations" (itch.io, pay-what-you-want, **licence not stated** — owner to confirm). Source FBXs are not in the repo.
- **Ability counts:** cuts applied (Fire Blaze Jump, Water Frostbind, Earth Landslide); keys keep their old letters, so some kits skip a key.
- **AI vs AI:** in the pacing sim some pairings stay passive (e.g. Water vs Earth deals ~45 total in 180 s) and the Earth and Air AIs rarely win; the AI needs work before win rates mean anything.
- **Online:** wake-up roll and orb Blink are not covered by the online test.
- **Mixamo clips:** autos now land on the measured strike frame (`impact_seconds`, D36); abilities other than autos still fire on their own timers. Re-run `tools/strike_frames/measure_strike_frames.tscn -- --write` after changing an auto's clip (it resaves the `.tres`: restore the header `uid` afterwards). Clip speeds are hand-set in the ability `.tres`. Raw Mixamo FBXs must not be committed (licence: use in games, no raw redistribution).
- **Shadow (D19):** menu stat values are drafts and all numbers are untuned (needs hand-play); the double mirrors a melee swing at the moment it's cast, not on the strike frame; Hungering Dark only swallows `ElementalProjectile`s (not Ball Lightning, whips or beams).
- **Sounds (D53):** every sound is our own generated one (`tools/generate_placeholder_sfx.py`); music folder is empty. `tools/audio/build_sfx.py` (CC0 rebuild, D36) is unused now.

## Steel (D56, 2026-12-15)
- Steel shows a WORK IN PROGRESS badge on element select (`ElementDefinition.work_in_progress`); turn it off when the kit is final.
- **Steel model is a restyle of Earth's body** (2026-12-17, [[Hero Models]]): same silhouette apart from the blade bandolier; not seen in game by the owner yet. No splash art (`assets/ui/splash/steel.png` missing; the select screen shows no portrait), no painted ability icons (HUD uses glyphs), no hit flipbook (`Vfx.ELEMENT_TINTS` has no steel entry), no own double-jump clip.
- **Rope swing has no animation of its own:** Steel borrows the floating (levitate) pose while roped; online puppets don't show it (`is_roped` is local). The rope, hook and Tether cable are procedural (a glowing cylinder + the Shard art).
- **Unused stance mechanism** (D57): `AbilityDefinition.form`, `AbilityController.form/set_form/set_cooldown/_slot_key` stayed when the sword stance was cut; remove it if no other fighter uses stances.
- **Tether online:** the leash is applied by the victim's own machine from the replayed cast, so a cable that latches on one machine but misses on another (lag) disagrees.
- **Online:** planted blades and the Forge Wheel's blades exist separately on every machine (built from the replayed casts); a Forge Wheel blade breaks only on the machine where the hit on it resolves. Rope swinging is local to the owner (puppets follow the synced position). Not covered by the online tests beyond the ultimate smoke cast.
- Tuning is prototype (not hand-played, not in `pacing_sim` yet).

