# Technical Debt

- `README.md` is outdated (4 elements, 2 maps, says no networking).
- Element colours defined twice with different values: `MatchSettings.ELEMENT_COLORS` and `UiKit.ELEMENT_COLORS`.
- `ValleyBuilder` duplicates heightfield/navigation code now in `ArenaBuilder`.
- Stone Arena is legacy, but the online test depends on its index (D7 in [[Decision Log]]).
- Chain Lightning (`resources/abilities/lightning/lightning_chain.tres` + executor) is in no loadout (kept for possible multi-player modes).
- `assets/animations/Wall_Parkour/` and `wall_parkour_*_preview` scenes are only used by previews (superseded by `wall_run/`).
- `scenes/arenas/test_arena.tscn` (old training room) is only used by `*_visual_test` scenes; menu TRAINING uses Stone Arena instead.
- `character_movement.gd` and `player_animation_controller.gd` are ~1k lines each.
- HUD behaviour is covered by `hud_test` (D77), menu flow by `menu_flow_test`; how they look is checked by screenshots.
- Small HUD leftovers from the D77 review: "A player left" stays on the results screen; health strokes and round marks don't know their real size (`InkBar._fit_brush` only runs on `resized`; fixing it changes their look a little); 16 full-width letters are cut in an edge warning; three markers on one side can overlap; "Ultimate ready" runs out while paused; `MatchHud.draw_round_rect` and `TILE_BG` are unused.
- Left over from the older menus (D85): `showcase_stage.gd`, `splash_ink.gdshader`, and the theme, panels and Cinzel title in `UiKit` (only tests still touch them). Delete once the owner is happy with the ink menus. `YujiBoku-Regular.ttf` (8.5 MB) is loaded for seven characters; cut it down to those if the download size matters.
- Export templates not installed (D8).
- Visible geometry still built from Godot primitives, against [[Blender Workflow]] (D12): (old, unused valley: shrines, waterfall), Cinder Caldera, Frostbound Harbour (`caldera_builder.gd`, `harbor_builder.gd`, `arena_builder.gd`), Stone Arena.
- Blender models (heroes, `autumn_set.glb`) use vertex colours without UVs or painted textures (D12); `castle_kit.glb` is textured.
- Castle kit textures are procedural imitations of the owner's reference pack, not artist-painted.
- `build_castle_kit.py` keeps its own mesh `Builder`, separate from the one in `build_props.py`.
- Fire v2 (D68): flat material colours (Smart UVs exist, no painted textures); a leg can still show through the coat for a moment in the fastest dashes and kicks (1.1 % of cloth points overall); `fire_fighter_proto.glb`, `fire_rival_proto.glb` and `fire_hero.glb` are unused but kept for revert; `fire_fighter.blend` is an ~11 MB binary in git.
- New Water fighter (D15): UVs now (Smart UV); AI still `water_rival.glb`, `water_hero.glb` kept for revert, `.blend` binary in git); long hair and the long left skirt panel are rigid-weighted (no cloth sim), so they can clip in fast moves.
- Remade Air (D17): AI still `air_rival.glb`, `air_hero.glb` kept for revert; the robe skirt and ponytail have no cloth sim: front panels follow their thigh almost fully (fixed the thigh cutting through them when running), back panels ride the pelvis; a small skin gap shows at the armpits with the arms down; `.blend` binary in git.
- Remade Earth/Lightning (D16): AI still `earth_rival.glb`/`lightning_rival.glb`; tassets/tabard/streamers are weight-gradient cloth (no sim) and can clip in extreme poses; `.blend` binaries in git.
- **Online stone smash (2026-12-09):** `StoneWall.smash` runs only on the victim's own machine; online, the other peer keeps the wall/pillar and a client's smash damage is dropped. Route it through NetSync if online walls matter.
- **Ice Snipe icon (2026-12-09):** no painted icon yet (`assets/ui/icons/water_ice_snipe.png`); the HUD draws the `charge` glyph. Needs owner preview first.
- **Ice Snipe animation:** reuses `bend/rail_charge` as the draw pose; there is no bow clip in the libraries.
- **Wall-run clips (2026-12-09; fallback only since D52, Mixamo wall moves replaced them):** `assets/animations/wall_run/wall_run.glb`, retargeted by `tools/blender/retarget_wall_run.py` from uisco's free "UE4 Mannequin Wall Running Animations" (itch.io, pay-what-you-want, **licence not stated** — owner to confirm). Source FBXs are not in the repo.
- **Ability counts:** cuts applied (Fire Blaze Jump, Water Frostbind, Earth Landslide); keys keep their old letters, so some kits skip a key.
- **AI vs AI** (2026-12-22, D74, `pacing_sim`, 1-3 rounds per pair): no passive pairings left (longest round 79 s). Wins against others: Lightning 12 of 13, Earth 9, Steel 8, Air 6, Shadow 6, Fire 3 of 13, Water 4 of 18. Too few rounds to balance from; Lightning, Fire and Water are worth a proper look.
- **Online:** wake-up roll and orb Blink are not covered by the online test.
- **Mixamo clips:** autos now land on the measured strike frame (`impact_seconds`, D36); abilities other than autos still fire on their own timers. Re-run `tools/strike_frames/measure_strike_frames.tscn -- --write` after changing an auto's clip (it resaves the `.tres`: restore the header `uid` afterwards). Clip speeds are hand-set in the ability `.tres`. Raw Mixamo FBXs must not be committed (licence: use in games, no raw redistribution).
- **Shadow (D19):** menu stat values are drafts and all numbers are untuned (needs hand-play); the double mirrors a melee swing at the moment it's cast, not on the strike frame; Hungering Dark only swallows `ElementalProjectile`s (not Ball Lightning, whips or beams).
- **Sounds (D53):** every sound is our own generated one (`tools/generate_placeholder_sfx.py`); music folder is empty. `tools/audio/build_sfx.py` (CC0 rebuild, D36) is unused now.

## Grand Dojo rework (2026-12-22)
- The old dojo's scenes, GLBs and textures still ship in the exe but nothing opens them. `DojoBuilder` must stay (`DojoV2Builder` extends it), and `stone_arena/build_stone_art.py` still loads `grand_dojo/build_dojo_kit.py`.

## Verdant Valley rework (2026-12-22)
- The old valley's scripts, scenes and castle kit still ship in the exe but nothing opens them; `ValleyBuilder.WATER_SURFACE_LAYER` is still used by `HarborBuilder` and `VerdantValleyBuilder`, so move it before deleting.
- Costs more to draw than the old valley: 10.9 against 5.8 ms GPU, four idle fighters at 2558x1438 on an RTX 2060 (14.9 against 7.4 ms in a free-for-all). Mostly full-screen terrain, cliff and water shading; grass and trees about 1.5 ms, ambient occlusion about 1 ms. Measurements vary between runs.
- Small black sliver under the oak platform's rim, seen only from above and close.
- The river, waterfall, leaf, bird and flood sounds are synthesised and were only checked by numbers (loudness, loop seams).

## Alternate colours (D62, 2026-12-19)
- Palettes are a first pass, generated by hue-shifting each model's coloured materials plus hand overrides (the generator was a scratch script; the `.tres` maps are the source now). Lightning's tabard (`LF_Cloth_Navy`/`LF_Cloth_Indigo`) is vertex-coloured, so its alts leave it navy.
- Online opponents are drawn with rival models, so they never see your colour; the colour isn't sent over the network.
- 28 lossless splash PNGs (~7 MB on disk); loaded on demand. Re-render all after any model change: `tools/splash_capture` (`-- export`).

## Steel (D56, 2026-12-15)
- **Steel model is a restyle of Earth's body** (2026-12-17, [[Hero Models]]): same silhouette apart from the blade bandolier; not seen in game by the owner yet. No hit flipbook (`Vfx.ELEMENT_TINTS` has no steel entry), no own double-jump clip.
- **Sword Throw borrows a generic overhand throw** (`ual2/OverhandThrow`), and the pull uses the normal dash pose. For a later polish pass (relayed by another Claude session 2026-12-22, confirm with the owner first): the owner prefers a hammer-throw spin. Candidate: the baked, unused `mixamo/GS_HighSpin`, release at frame 31-32 of 30 fps; from frame 6 at 1.7x that is about a 0.5 s wind-up (now 0.25 s). Measured headless, never tried in game. Spawn the sword at the real hand, fly it along the aim, and fade `GreatswordGripIK` out by the release. The Tether cable is procedural (a glowing cylinder + the Shard art).
- **Unused stance mechanism** (D57): `AbilityDefinition.form`, `AbilityController.form/set_form/set_cooldown/_slot_key` stayed when the sword stance was cut; remove it if no other fighter uses stances.
- **Tether online:** the leash is applied by the victim's own machine from the replayed cast, so a cable that latches on one machine but misses on another (lag) disagrees.
- **Online:** planted blades and the Forge Wheel's blades exist separately on every machine (built from the replayed casts); a Forge Wheel blade breaks only on the machine where the hit on it resolves. So does the thrown sword: a rival can see it stop slightly elsewhere. The online duel test covers the throw, the pull and Temper's glow; the other moves only the ultimate smoke cast.
- Tuning is prototype (not hand-played, not in `pacing_sim` yet).

- **Unused `GS_Run`** (D72): Mixamo's sword run is baked stepping backwards; `run/Sword_*` replaced it.
- **Strafes are the run clips turned** (D72, `StrideWarp` + `RunStyle`), not dedicated clips; the libraries have none. Backing away has its own since D74.
- **Unused greatsword clips** (D63): `GS_SlashQuick` / `GS_Attack` / `GS_SlashWide` / `GS_SlashStep` / `GS_HighSpin` stay baked in `combat_moves.glb` (and in `retarget_mixamo.py` CLIPS) since the autos moved to `GS_Combo1-3`; drop them once the owner is happy with the new combo.
- **Greatsword grip IK** (D63): `GreatswordGripIK` runs every frame while the sword is drawn; it reads the clip's slide along the grip, so a future clip with the left hand far off the hilt would snap to the grip end (clamped).
- **Shadow Double and cut palms** (D69): the double copies a palm the moment it starts, so a palm cut by a dodge still lands from the double. Delaying it would change when its hits land; owner's call.

## Combat overhaul (D88, D89, 2026-12-23)
- **Replaced moves still on disk**: `fire_kindle`, `water_tidal_mend`, `earth_boulder_shield`, `air_wind_barrier`, `lightning_counter`, `shadow_dread_mark`, `steel_tether` with their executors, icons and clips. Out of every kit; delete once the owner is happy with the new ones.
- **Moon Pool, Paper Sun and the others are simulated on each machine**: a needle or slab can miss on the victim's screen while the caster's machine counts the hit (damage is right, the leash may not start).

## New kits (D90, 2026-12-23)
- **Every replaced ability, ultimate and light string is still on disk** with its executor, icon and clips, in no kit. `RetiredKits` (tests) puts them back for the older suites, so those suites partly guard moves nobody can use. Delete both together once the owner is happy. Steel's Sword Throw was an owner request (D65).
- **Balance comes from bots only**, about 16-24 fights per element per run, so win rates are rough.

## Guard, passives, lessons (D91, D92, 2026-12-23)
- Code for Fire's Heat, Lightning's Static, Air's juggle bonus and Steel's Temper stays, used only by suites on retired kits.
- `Duelist.HOLD_SECONDS` / `is_holding` (a caught shot kept in the hand) is only a fallback now.
- Master Oru has no voice, only text.
