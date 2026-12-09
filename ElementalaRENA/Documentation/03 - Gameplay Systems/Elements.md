# Elements

Registry: `MatchSettings.ELEMENT_IDS` = fire, water, earth, air, lightning. Data: `resources/elements/<id>.tres` (`ElementDefinition`: traits, passive, `damage_taken`, burn, static).

| Element | Abilities in loadout (order as in `<id>_loadout.tres`) | Ultimate |
|---|---|---|
| Fire | Dragon's Breath, Flame Dash, Inferno Vortex, Blaze Jump, Meteor, Blazing Orb | Sunfall |
| Water | Riptide Lash (auto-aims at close range), Frost Field (E: slow zone, freezes after 1.5 s), Geyser, Frostbind, Tidal Mend, Ice Snipe (RMB, hold to draw + zoom; full draw 35 dmg + freeze) | Tidal Wave |
| Earth | Stone Wall, Sinkhole, Seismic Slam, Pillar Leap, Landslide, Boulder Shield | Fault Line |
| Air | Gale Burst, Gust Dash, Cyclone, Updraft, Wind Barrier, Vacuum | Eye of the Storm |
| Lightning | Ball Lightning, Blink (2 charges), Thunderclap, Counter Surge, Overcharge, Rail Shot | Thunderstorm |

Slot keys (Q/E/R/F/C/RMB) come from the loadout resources — check there before relying on a mapping.
Passives/traits: Fire Heat (faster cooldowns, overheat) + burn on hit; Water ice skate/rail and stands on water; Earth Stone Skin (less damage/knockback); Air Featherweight (low gravity, double jump, levitate); Lightning Static stacks (discharge: 20 dmg, 1.2 s stun, basic attacks slowed for 3 s), `damage_taken` 1.5 (Overcharge ×1.05 on top), 2 dodge charges.
`README.md` still describes 4 elements → [[Technical Debt]].
Verified by: `elemental_abilities_test`, `lightning_test`, `ultimate_test`.

## 2026-12-09 balance batch
- Fire autos are punches (`Punch_Jab`/`Punch_Cross`) throwing `fire_punch.tscn` comets (`FireCometVisual`): 14/16/20 damage, ~18 m range, then they puff out.
- Earth walls and pillars stand all match and are breakable: a fighter knocked into one hard enough to wall-splat smashes it and takes `StoneWall.SMASH_DAMAGE` (12). They also stop Tidal Wave.
- Tidal Wave stops carrying anyone it has slammed into a wall (wall-splat stun takes over).
- Ball Lightning passes through walls and slowly homes on the nearest enemy; zaps add Static.
- Frozen (Frostbind / Ice Snipe) fighters can't jump, dodge, air-recover or cast.
- Ultimate charge carries over between rounds (`MatchSettings.player/rival_ultimate_charge`).

## 2026-12-09 batch two
- Knockdown: max 3 hits while down (`knockdown_hit_limit`), then hits whiff until up. Dodge while down = wake-up roll (20 s cooldown, CTRL slot on the HUD).
- Left-click energy (`ElementDefinition` "Auto Energy"): Earth Grit (cost 30, no regen airborne), Air Breath (24, fast regen airborne), Lightning Charge (20, fast regen while moving). Below one attack's cost you're winded until 60% refills. Fire autos build Heat (6/6/9); overheat = 2 s stun + 25 self damage. Water keeps its Ice gauge.
- Tuning: Overcharge cd 22 s; Fire/Water/Earth combos slower; all Earth damage x0.7; Tidal Mend 30 and stops on any damage.
- Water E is Frost Field (`SinkholeDefinition.freeze_after_seconds`); Tide Guard and Tidal Surf are out of the kit. Ice Snipe's drawn icicle grows to 2.6x with frost mist.
- Blink: the fighter becomes a mini lightning orb and dashes there (0.16 s, walls stop it).
- Walls: jump in the air next to any wall to kick off it (not the same wall twice before landing); wall runs catch walls at 45 degrees and need 3 m/s; wall runs play `wallrun/WallRun_L|R`.

## 2026-12-09 kit cuts and new moves
- Cut (files kept, out of the kits): Fire Blaze Jump, Water Frostbind, Earth Landslide. Air and Lightning keep all six. The HUD hides empty slots; keys are not remapped.
- Mixamo clips (library `mixamo`): Fire autos Jab / Cross / MMA High Kick; Earth autos 1-2 Jab / Hook; Air autos Roundhouse Kick (trimmed) / Spin Back Kick / Meia Lua De Compasso (kicks full body); every double jump is a Front Flip (Fire still blasts flame). Comparison GIF: `build/batch_preview/kick_comparison.gif`.
- Idles (Mixamo, looped, `mixamo/Idle_<element>` on the ground blend's idle point, swapped on element change): Fire "Fighting Idle" (boxing stance), Water "Female Ninja Idle", Earth "Idle" (Ready Pose To Adjusting Stance; owner swapped it in for the Orc idle), Air "Standing Idle 03" (owner's pick), Lightning "Male Boxing Idle". Preview: `build/batch_preview/idles.gif`.

