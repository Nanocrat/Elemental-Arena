# Menu UI Design

_Status: approved and implemented (2026-12-09, D18). Current behaviour lives in [[HUD and Menus]]; this note keeps the intent. Once built, fold the result into [[HUD and Menus]]._

## Intent
The menus were built piece by piece, so each screen has its own look: the title, the crowded fighter select, the plain pause and results overlays, and separate settings and lobby panels. The owner wants one coherent front end that matches the remade toon fighters. Reference: `references/concept_art/UI.png` (main menu and element select), drawn by the owner.

**Success:** going from launch to a finished match feels like one game. Every screen uses the same panels, buttons, type and colour rules, and the element select shows off the five new fighters.

## Goals
- One visual language from the concept: dark faceted slate and violet, carved serif headings, diamond bullets, angled glowing plates for the selected item, thin rules and keybind hints.
- **Accent colour rule (owner decision):** crimson on the main menu, pause, results, settings and credits. On element select and match setup the accent follows the selected element: the frame, plate, name, divider, stat bars, button and floor glow.
- Element select as in the concept: all five fighters on stage, plus a detail panel (name, motto, description, four stat bars) and a Select button.
- Fix the known overlap bug on select ([[Known Bugs]]).

## Non-goals (for now)
- In-match HUD restyle. It's a separate pass once this language is settled; the health bar is still a placeholder ([[Current State]] open work 4).
- Key remapping, versus screen before the fight. (Training mode: main menu TRAINING, see [[Match Flow]].)
- New menu music or SFX (reuse the existing `Sfx` cues).

## Anti-goals
- A flat web or app look, or a generic sci-fi overlay that fights the painted toon world.
- Losing anything that works today: online host/join, rematch voting, rival/difficulty/map/length/element switching options, controller and Esc navigation.
- Painted 2D fighters. The stage uses the real 3D models.

## Constraints
- Godot 4.4, GDScript, static typing, `##` docs; data lives in `.tres` ([[Coding Standards]]).
- UI is built in code through `UiKit` (`scripts/ui/ui_kit.gd`). Every screen takes its look from there.
- No new visible 3D geometry from primitives ([[Blender Workflow]]). The backdrop reuses `valley_environment.tscn`, which already contains the castle.
- Fonts: the title and headings need a carved serif. Proposal: **Cinzel** (SIL Open Font License), a single `.ttf` in `assets/ui/fonts/`, downloaded **only after owner approval**. Body text stays Bahnschrift.
- Owner rules: preview before new art goes in; commit only on "commit".

## Approaches (how it gets built)
| | Approach | Trade-off |
|---|---|---|
| **1 (picked, Claude's call)** | Extend `UiKit` with the concept's pieces (angled plate stylebox, diamond bullet, hex frame, stat bar, key-hint row, an accent that can be swapped at runtime) and rebuild each screen in code on them | Fits how the whole UI is built today; one place controls the look; all code |
| 2 | Author screens as `.tscn` with a `Theme` resource in the editor | Easier visual tweaking, but splits the UI into two styles and means rewriting `UiKit` users |
| 3 | Painted 9-slice textures for panels and plates | Richest look, but needs an art pipeline and preview round-trips for every piece |

Style directions also considered and dropped once the concept arrived: tidied slate and gold, a full-screen element takeover, and a painted scroll.

## Screens and flow
```
Main menu ─ Play ───────┐
          ─ Play Online ┤→ Element select → Match setup ─ (vs AI) → Fight
          ─ Settings    │                               └ (online) → Lobby → Fight
          ─ Credits     │
          ─ Quit        │
In match: Pause (Resume, Settings, Restart, Main Menu, Quit) · Results (Rematch, Main Menu)
```

**Main menu (crimson).** Title "ELEMENTAL ARENA" top-left in Cinzel with a sigil behind it. Below it a vertical list with diamond bullets; the focused item sits on an angled crimson plate. The backdrop is the live valley framed on the castle and lit toward dusk. Tagline top-right, version bottom-left, key hints bottom-right (Select / Back).

**Element select (element tint).** _Superseded 2026-12-13 by the panel select (D51, [[HUD and Menus]]); the plan below is history._ Header "◇ SELECT YOUR ELEMENT". The five player fighter models stand in a row, each idling with an angled name plate and element icon. Selected fighter: hex frame and glow in its colour, then a cast pose (today's `CAST_CLIPS`). Unselected fighters are dimmed. Right panel: emblem, name, motto, description, Offense/Defense/Range/Mobility bars. A "Kit" toggle on the panel shows the ability list with icons (today's `_kit_row`), so nothing is lost. Angled Select button, Back hint.

**Match setup (element tint).** A new screen holding today's options: Rival and Difficulty (vs AI only), Map as preview cards (one screenshot per map), Length, and element switching. Then a Fight button. Online goes on to the restyled lobby panel, which already reads map and length from `MatchSettings`.

**Pause, results, settings, lobby, credits (crimson).** Same panel and plate pieces. Results: big VICTORY / DEFEAT in Cinzel, the score, and Rematch / Main Menu as angled plates (rematch vote text kept). Credits: a simple scrolling list.

## Data
Add a `Menu` export group to `ElementDefinition` (`scripts/elements/element_definition.gd`) and fill it in the five `resources/elements/*.tres`:
- `motto: String` (e.g. Fire: "Burn. Break. Overwhelm." from the concept)
- `menu_description: String`
- `stat_offense`, `stat_defense`, `stat_range`, `stat_mobility: int` (1–10)

These replace the hard-coded `TAGLINES` in `main_menu.gd`. Starting values are Claude's drafts; the owner sets the final ones.

## Calls made by Claude (owner, please check)
- Keep **Play** and **Play Online** as separate main-menu entries instead of adding a mode-choice screen. The concept shows four items; this makes five and needs one screen fewer.
- Add **Credits** (it's in the concept); content to come from the owner.
- Air's pale accent gets a darker steel-blue plate behind white text, so it stays readable.
- Map previews are screenshots captured with [[Preview Screenshots]], stored in `assets/ui/maps/`.
- Lightning, missing from the concept, joins as the fifth fighter on stage.

## Left to the builder
Exact spacing, sizes and animation timings; fighter spacing and camera framing for five models at 1280×720; how the accent tween runs; the sigil's shape (a simple drawn shape, not a new asset).

## Verification
- New headless `menu_flow_test`: build the main menu, move focus through every entry, select each element and check the accent and detail panel update, reach match setup, change each option, and confirm `MatchSettings` receives the values; Esc steps back at each screen.
- Existing suites plus `tools/run_online_test.sh` stay green.
- Screenshots of every screen (and each of the five tints) for owner review; the look is judged by eye.

## Owner answers (2026-12-09)
- Design approved.
- Credits: placeholder content for now.
- Cinzel download approved.
