# Elements

Registry: `MatchSettings.ELEMENT_IDS` = fire, water, earth, air, lightning. Data: `resources/elements/<id>.tres` (`ElementDefinition`: traits, passive, `damage_taken`, burn, static).

| Element | Abilities in loadout (order as in `<id>_loadout.tres`) | Ultimate |
|---|---|---|
| Fire | Dragon's Breath, Flame Dash, Inferno Vortex, Blaze Jump, Meteor, Blazing Orb | Sunfall |
| Water | Riptide Lash, Tidal Surf, Geyser, Frostbind, Tidal Mend, Tide Guard | Tidal Wave |
| Earth | Stone Wall, Sinkhole, Seismic Slam, Pillar Leap, Landslide, Boulder Shield | Fault Line |
| Air | Gale Burst, Gust Dash, Cyclone, Updraft, Wind Barrier, Vacuum | Eye of the Storm |
| Lightning | Ball Lightning, Blink (2 charges), Thunderclap, Counter Surge, Overcharge, Rail Shot | Thunderstorm |

Slot keys (Q/E/R/F/C/RMB) come from the loadout resources — check there before relying on a mapping.
Passives/traits: Fire Heat (faster cooldowns, overheat) + burn on hit; Water ice skate/rail and stands on water; Earth Stone Skin (less damage/knockback); Air Featherweight (low gravity, double jump, levitate); Lightning Static stacks, `damage_taken` 1.15, 2 dodge charges.
`README.md` still describes 4 elements → [[Technical Debt]].
Verified by: `elemental_abilities_test`, `lightning_test`, `ultimate_test`.
