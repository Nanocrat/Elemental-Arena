# Audio

- `generated/` holds synthetic placeholder sounds made by `tools/generate_placeholder_sfx.py`.
- `sfx/` holds the real sound effects (CC0 packs, built by `tools/audio/build_sfx.py`, sources in `sfx/CREDITS.md`). A file here **replaces** the generated sound with the same base name.
- `music/` holds music tracks: `menu.*` plays on the title screen and `battle.*` plays during fights.

Naming: `hit_light.ogg`, or variants `hit_light_1.ogg`, `hit_light_2.ogg`, ... (one is picked at random each time).
Supported formats: `.wav`, `.ogg`, `.mp3`. Names ending in `_loop` loop automatically.

Sound names in use: hit_light, hit_heavy, whoosh, fire_burst, fire_impact, fire_loop, water_splash,
water_impact, whip_crack, rock_crack, earth_rumble, wall_rise, boulder_impact, wind_gust, cyclone_loop,
levitate_loop, ice_skate_loop, jump, double_jump, land, footstep, overheat, nova, geyser, ui_click,
ui_hover, countdown_beep, fight_go, ko_sting, victory, defeat.
