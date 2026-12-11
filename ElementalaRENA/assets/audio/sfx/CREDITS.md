# Sound effect sources

Every file in this folder is built by `tools/audio/build_sfx.py` (trimmed, layered, pitched and
level-matched) from these packs. All are **CC0** (public domain, no attribution required), checked
on each pack's page on 2026-12-11 and downloaded with the owner's approval. The SketchMan3 *wind whoosh loop* was downloaded too but isn't used.

| Pack | Author | Page | Used for |
|---|---|---|---|
| 75 CC0 breaking / falling / hit sfx | rubberduck | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx | hits, rock, stone, thuds |
| 40 CC0 water / splash / slime SFX | rubberduck | https://opengameart.org/content/40-cc0-water-splash-slime-sfx | water, whip, geyser, Shadow ink |
| Fire Staff Sound Effects | LEGIT Audio | https://opengameart.org/content/fire-staff-sound-effects | fire crackle layers, loop, overheat |
| Catching fire | themightyglider | https://opengameart.org/content/catching-fire | fire cast whoosh, nova |
| 25 CC0 bang / firework SFX | rubberduck | https://opengameart.org/content/25-cc0-bang-firework-sfx | fire impact and nova booms |
| Wind, hit, time morph | qubodup | https://opengameart.org/content/wind-hit-time-morph | air impacts, gust |
| Short wind sound | remaxim | https://opengameart.org/content/short-wind-sound | air gusts |
| Wind | IgnasD | https://opengameart.org/content/wind | air gusts |
| Electricity Game Sound Pack | faxcorp | https://opengameart.org/node/150369 | earth rumble / wall rise booms, overheat fizzle |
| Swishes Sound Pack | artisticdude | https://opengameart.org/content/swishes-sound-pack | whooshes, wind, air, Shadow whoosh |

Not built from these (still the generated placeholders): **all Lightning sounds** (zap, thunder, electric loop; the owner preferred the originals, 2026-12-11), movement (jump, land, footstep),
loops for cyclone / levitate / ice skate, UI clicks, countdown and match stings.

To rebuild: download the packs, decode the OGGs to WAV (`oggdec`), put all WAVs in one folder
(spaces in names replaced by `_`) and run `python tools/audio/build_sfx.py <folder>`.
To go back to the placeholders, delete the `.wav` files here.
