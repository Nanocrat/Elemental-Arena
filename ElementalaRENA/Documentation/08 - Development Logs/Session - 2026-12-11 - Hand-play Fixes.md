# Session - 2026-12-11 - Hand-play Fixes

## Objective
Owner hand-played and asked for: basic attacks must not stun (only abilities); better sound effects from online sources; health bars and ultimate that match the rest of the HUD; then hit timing synced to animations.

## Changes Made
- **No stun from autos (D36):** `AbilityDefinition.basic_attack` flag on all 18 combo hits; `DamageService.apply_ability_hit` drops their hitstun, knock-up, knockdown, shove and freeze. Earth's Boulder Hurl no longer knocks down; Shadow's third hit no longer shoves. Damage, Burn/Wet/Static/Dread stay.
- **Strike-frame sync:** new `AbilityDefinition.impact_seconds` (clip seconds) and `impact_delay()`. `tools/strike_frames/measure_strike_frames.tscn` samples each auto's clip on the UAL rig and finds where a hand or foot reaches furthest forward; `-- --write` stores it. Projectile autos (Fire, Air, Lightning) now fire on that frame instead of on the button press; Earth's rock rises until it; melee (Shadow) opens its hit window there; Water's whip windup lands the lash there. Air auto 1 clip sped up 1.6 → 2.2 so its kick lands inside the 0.35 s combo step.
- **Sound effects:** 5 CC0 packs (rubberduck ×2, LEGIT Audio fire staff, faxcorp electricity, artisticdude swishes) built by `tools/audio/build_sfx.py` into 43 files in `assets/audio/sfx/` (trimmed to onset, layered, pitched, loudness matched to the placeholders). Sources in `assets/audio/sfx/CREDITS.md`.
- **HUD (owner picked A):** `PlayerPlate` is a rounded tile plate with the emblem in its own tile and a slim bar in the fighter's own element colour (both sides now match); `UltimateDial` is a 76 px rounded tile whose outline traces clockwise as it charges. Shared `MatchHud.draw_round_rect` / `TILE_BG`; unused `health_color` removed. In-game captures by `tools/hud_capture/` (`build/hud/hud_charging.png`, `hud_ready.png`); match_flow, menu_flow, modes, training and ultimate suites pass.

## Tests Performed
`roster_test` gained a no-stun check (every combo hit flagged; a basic finisher deals damage without stagger, launch, knockdown or shove; an ability hit still staggers). Updated for the new behaviour: `elemental_abilities_test` (Boulder Hurl no longer in the knockdown list), `air_basic_attack_test` and `basic_attack_combo_test` (real-time waits for delayed releases), `water_melee_combo_test` (reads the synced windup). Full run: 21 of 22 suites passed first time and the online test passed; `ai_behaviour_test` failed one dodge check once, then passed 4 reruns (logged in [[Known Bugs]]). Exe rebuilt.

## Unresolved Issues
- Sounds were chosen by waveform analysis, not by ear: listen in game. The Kenney Impact Sounds pack wasn't downloaded (its signed link was blocked), so punch sounds are layered from rubberduck hits.
- Lightning's Static discharge (0.7 s stun) can still trigger from an auto's stacks: owner to decide.
- The `.tres` resave by the strike-frame tool dropped header uids; restored by hand (noted in [[Technical Debt]]).

## Follow-up (owner listened)
- Lightning: owner preferred the original sounds, so `zap`, `thunder` and `electric_loop` are back to the generated placeholders (recipes removed).
- Fire and Air rebuilt from six more CC0 sources (owner-approved): Fire casts are a deep ignition whoosh (themightyglider *Catching fire*) with the fire-staff crackle behind; Fire impacts and Nova add rubberduck firework/cannon booms; Air gusts are real wind takes (remaxim, IgnasD, qubodup slow-motion swish) and Air impacts are qubodup's whoosh-into-hit takes. Still chosen by analysis, not by ear.
