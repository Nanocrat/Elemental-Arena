# HUD and Menus

**D90:** new icons for all the new moves; names and descriptions come from the ability files.

- **In-match HUD ("Stillness", D77, 2026-12-22):** ink and brush strokes, see the next section. API used by `ArenaMatch`: `setup`, `use_squads`, `use_markers`, `set_score`, `set_stage`, `announce`, `strike`, `end_message`, `message`, `sub_message`, `fade`. The menus share its look since D85.
- `scripts/ui/ui_kit.gd`: what is left of the older look: ability icons and glyphs (`icon_for`, `glyph_for`, `draw_glyph`), `ELEMENT_COLORS`, and helpers nothing visible uses any more.

**D94:** Settings → Sound has "Timing sounds"; the duel prompt and the HUD help line are hidden in lessons.

## Combat update (D93, 2026-12-23)
- Under the reticle: the dodge (moved from the bottom left) and the recovery prompt. The reticle also shows links and fumbles.
- Right of the middle: combo counter with damage, time left and a rank (`ComboCounter`).
- Fire's smouldering health burns yellow on the bar (`ember` in `ink_bar.gdshader`).
- Main menu: update tag beside the title and patch notes at the bottom right. Both live in `scripts/ui/patch_notes.gd`: rewrite `UPDATE` and `NOTES` for each published version ([[Publish an Update]]).

## Slots, gauges, lessons (D91, D92, 2026-12-23)
- `InkSlot`: a dot per use, "+N" for the seconds to the next use while one is left, and a red stroke with "Q: Flow" when a press would spend Flow to cast on cooldown. Before, both looked like a cooldown that didn't work.
- The passive's gauge sits above the slots; a hit counter stands by the crosshair.
- `LessonScreen` (menu Training) lists the lessons and free training; `LessonStage` draws letterbox, words, tasks and cues in a lesson. Pictures: `menu_capture.tscn -- lessons`, `tools/lesson_capture/lesson_capture.tscn -- --part=0..5 --out=<folder>`.

## The duel on the HUD (D88, 2026-12-23)
`DuelMarks` (`scripts/ui/duel_marks.gd`): Flow strokes above the right ability slots, and a prompt under the crosshair when there is something to do (Final Stroke, throw it back, break free, chase). Balance is drawn as strokes under each health plate (`ink_plate.gd`) and over other fighters (`overhead_bars.gd`). Catch can be remapped; the move list and trials cover the new moves. Pictures: `hud_capture.tscn -- --balance`.

## The ink menus (D85, 2026-12-22)
One painted scroll (`InkLandscape`, `shaders/ink_landscape.gdshader`) lies behind every menu; each screen has a place along it (`MainMenu.PLACES`) and going there scrolls the landscape. There is no 3D scene behind the menus. Approved mockups: `references/ui/stillness/menus/`. Pictures of every screen: `tools/menu_capture` → `build/menus/` (name groups to run only those), loading: `tools/loading_capture` → `build/loading/`.

| Part | Script | What it does |
|---|---|---|
| Screens | `InkScreen` | `enter()` / `leave()`, parts arrive one after another (`_arrive`), `put()` places against an edge. **`is_open` is the truth**; `visible` lags while the old screen fades |
| Motion | `InkMotion` | `arrive`, `arrive_all`: one easing for everything, real time |
| Words to press | `PlateButton` | A stroke is painted behind the focused or chosen word (`accent`, `chosen`). `hover_focuses = false` in lists where passing the mouse must change nothing |
| The next step | `SealButton` | Red seal bottom right: Begin, Fight / Next, Start, Rematch. Red means "this one" here, as it means alarm in the fight |
| Values | `InkPicker`, `InkToggle`, `InkSlider` | Left and right change them; mouse and pad too |
| Main | `MainMenu` | Play, Play online, Training, Settings, Credits, Quit; the last fighter in ink on the hill, the sun in their pigment; "Play again" repeats the last offline setup (`MatchSettings.last_setup`) |
| Fighter select | `ElementSelectScreen`, `SplashArt`, `InkEnso` | Splash art in a brush circle, kit and five stats, a row of seals that closes up as fighters are added. **Click or keyboard/pad focus picks; hover never does** (owner, 2026-12-11). Four colour drops (D62). Clicking the fighter shows off |
| Setup | `MatchSetupScreen`, `InkPicture` | Mode list, painted map, pickers, map row. Draft and Gauntlet hide the rival, Gauntlet the length, Draft the switching; online hides modes, rival and bots |
| Online | `OnlineConnectPanel`, `OnlineLobbyPanel` | Host or join, then a stroke per player; press the address to copy it |
| Settings | `SettingsPanel`, `RemapPanel` | Chapters left, page right: Controls, Keys, Sound, Graphics, Accessibility, Name. Used in the main menu and in a match |
| Pause | `PauseScreen`, `MoveListPanel` | The fighter's moves always beside the list; "Unstick me" lives here. Online the sheet is thinner and the fight goes on |
| Results | `ResultsScreen` | Verdict on a broad stroke, damage as strokes, hits, knockouts. Change fighter / Change map open the menu there (`MatchSettings.menu_opens_at`, offline) |
| Loading | `LoadingScreen` (autoload), `InkWipe` | Every scene change goes through it. Strokes lay paper over the screen, the map is painted as it loads (it always finishes, at most `PAINT_SECONDS` longer), strokes take the paper off. Round reloads only show "Round n" |
| Training | `TrainingPanel`, `TrialsPanel` | Paper sheets; a finished trial is struck through |

**Adding a fighter to the menus:** the colour and character of the HUD (below), a splash per colour, and nothing else; the seal row makes room.

**Button sizes:** a `Button` ignores a script's `_get_minimum_size`, so these controls set `custom_minimum_size` from `_least_size()`.

## The ink HUD (D77, 2026-12-22)
Spec and plan: `Documentation/10 - Plans and Specs/specs/2026-12-22-stillness-fight-hud-design.md`, `Documentation/10 - Plans and Specs/plans/2026-12-22-stillness-fight-hud.md` (where they differ from this note, this note is right: the owner changed the look along the way). Pictures: `tools/hud_capture` → `build/hud/`.

**Rules of the look** (`InkKit`): ink lettering with a paper edge; one colour per fighter; red (`InkKit.SEAL`) only for alarms, lost rounds and the K.O.

| Part | Script | What it does |
|---|---|---|
| Strokes | `InkBar`, `shaders/ink_bar.gdshader` | One brush stroke that shrinks from its dry end; used for health, gauges, won rounds, the shrine meter, the ultimate and the K.O. |
| Plates | `InkPlate`, `SquadPlates` | Seal with the element's character, name, note, health. Big for you and a duel's rival, small for the rest |
| Notes | `InkPlate.note` | Allies: "Needs help" under a quarter health. Enemies: "Ultimate ready" for 2 s, then a small breathing ring by the name. Anyone down or gone: "Out" |
| Abilities | `InkSlot`, `InkRing` | A blot with the icon; paper with the seconds while recovering. The dodge slot reads "Recover" while knocked down. The ring fills with ultimate charge |
| Over heads | `OverheadBars` | A small stroke in the team's colour with the lost health behind it; a red brush mark over a bot that is after you |
| Danger | `InkPlate` | A hit jolts the stroke (scaled by Screen shake); under a quarter health it breathes (off with Reduce flashes) |
| Off screen | `EdgeMarkers` | Arrow, name and distance for allies out of view; ink at the edge with name and move for an enemy out of view who is charging (`AbilityExecutor.is_charging`). Silent for a melded or masked Shadow, while you are blind, and once you are down |
| Moments | `InkText`, `InkSplash`, `VersusBanner` | Lettering writes itself, lands like a stamp, dries away; drops fly from an impact. All in real time, so slow motion doesn't drag them |

**Hiding stays hidden:** no name tag, overhead bar or edge warning for a melded Shadow, and no name over the real Shadow during Masquerade (`NameTags.shows`, `OverheadBars.shows`, `EdgeMarkers.warnings`). Name tags sit on layer 0, under the HUD's blind darkness.

**In team modes** the ultimate's stroke says "Ally" or "Enemy". A K.O. sweeps it away.

**Colours when elements repeat:** `InkKit.assign_pigments`, in the order you, enemies, allies. The first keeps the element's own colour, the next ones take `SPARES`. The versus intro and markers ask `MatchHud.pigment_of`.

**Adding a fighter to the HUD:** one colour in `InkKit.PIGMENTS` and one character in `InkKit.CHARACTERS`. A new move that is held to charge needs `is_charging()` in its executor.

## Ground markers (Phase 5, 2026-12-10)
Placement markers (`PlacementIndicator`, while holding a placed ability) and enemy warning circles (`Vfx.telegraph`) are **decals** (`GroundDecal.make`, `scripts/vfx/ground_decal.gd`): projected over a 6 m tall box, so they bend over slopes, steps and ledges instead of floating or clipping; `normal_fade` keeps them off steep walls. Fighter meshes are put on render layer 2 (`GroundDecal.keep_off`, from `PlayerAnimationController` when a model is installed or swapped) and the decals' `cull_mask` skips it, so markers never paint onto a fighter. Marker textures are premultiplied (black where transparent) because decals add the emission texture regardless of alpha. Screenshots `build/phase5/`.

## Older looks
The tile HUD and menus (D24, D25), the panel and splash selects (D51, D54) and the first loading screen (D55) are described in their session logs and in git history. `ShowcaseStage` (3D stages per element) is kept but unused.

## Accessibility (D81)
Settings → Accessibility, in the main and pause menus. **Reduce flashes** softens screen flashes, ultimate edges, the white hit flash and `Vfx.flash_light`. **Screen shake** scales shake and the camera push, not the ultimate zoom. **Team marks** adds a disc or cross beside plates, overhead bars and online name tags, using `SquadPlates.team_color`, and recolours the shrine circle. New friend/foe visuals should use `SquadPlates.team_color` and `draw_mark`. Test: `accessibility_test`; pictures: `build/accessibility/`.
