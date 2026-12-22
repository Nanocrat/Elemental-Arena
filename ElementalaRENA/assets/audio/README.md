# Audio

- `generated/` holds the game's own original sounds, made by `tools/generate_placeholder_sfx.py`. These are what the game uses.
- `sfx/`: our own layered sounds from `tools/audio/` (all seven elements, hits, menus and match sounds; rebuild with `build_audio_preview.py` and `build_roster_preview.py`). A file there **replaces** the generated sound with the same base name.
  The CC0 pack sounds that used to live there were removed on 2026-12-14 (owner: they didn't fit the elements);
  `tools/audio/build_sfx.py` can still rebuild them, and they're in git history (commit dbf8e70).
- `music/` holds music tracks: `menu.*` plays on the title screen and `battle.*` plays during fights.

Naming: `hit_light.ogg`, or variants `hit_light_1.ogg`, `hit_light_2.ogg`, ... (one is picked at random each time).
Supported formats: `.wav`, `.ogg`, `.mp3`. Names ending in `_loop` loop automatically.

Sound names in use: hit_light, hit_heavy, whoosh, fire_burst, fire_impact, fire_loop, water_splash,
water_impact, whip_crack, rock_crack, stone_slide, earth_rumble, wall_rise, boulder_impact, wind_gust,
air_impact, cyclone_loop, levitate_loop, ice_skate_loop, zap, thunder, electric_loop, shadow_whoosh,
shadow_impact, jump, double_jump, land, footstep, overheat, nova, geyser, ui_click, ui_hover,
countdown_beep, fight_go, ko_sting, victory, defeat, wood_crack, and Verdant Valley's river_loop, waterfall_loop,
leaves_loop, bird_song, bird_flutter, fish_plop, flood_roar.
