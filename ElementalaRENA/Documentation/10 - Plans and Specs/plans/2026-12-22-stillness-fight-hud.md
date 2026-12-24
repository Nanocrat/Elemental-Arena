# Stillness Fight HUD Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the in-match HUD with the approved brush-and-ink one, readable on all five maps, in every mode, offline and online.

**Architecture:** `MatchHud` stays the one HUD that `ArenaMatch` talks to, with the same public API. Its inner drawing classes are replaced one at a time by small `Control`s that draw strokes with canvas shaders. A new edge-marker layer reads what fighters are doing through one new `AbilityController` query.

**Tech Stack:** Godot 4.4, GDScript, canvas_item shaders, headless test scenes.

**Spec:** `Documentation/10 - Plans and Specs/specs/2026-12-22-stillness-fight-hud-design.md` (colours, wording and decisions live there; references in `references/ui/stillness/`).

## Global Constraints
- **No commits** until the owner says "commit". Each task ends in a checkpoint instead.
- **Another session is editing effects** in this checkout. Before each task run `git status --short` and re-read the files you will touch; change only the lines you need in `scripts/abilities/`.
- Two **owner gates**: after Task 2 and after Task 6. Stop and show screenshots.
- Static typing, `##` doc comments, private `_names` (Coding Standards). Headless Godot does not compile shaders: every shader task also needs a windowed capture with no `SHADER ERROR` in its output.
- Keep these names, tests read them: node names `HUD`, `Allies`, `Enemies`, `OverheadBars`, `HillMeter`, `NameTags`, `StatusIndicator`; `MatchHud._opponent_plate`, `MatchHud._blind_veil`; `SquadPlates.fighter_count()`; `OverheadBars.threats()`.
- Keep the static helpers `MatchHud.key_label`, `text`, `diamond`, `draw_round_rect`, `TILE_BG`, `PLAYER_GREEN`, `RIVAL_RED`: menus, training and trials still use them.
- Mockup sizes x 0.8. Smallest text 14 px at 1280x720. Red is for warnings only.
- `$GV` = `C:/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64_console.exe`. Suite: `"$GV" --headless --path . res://scenes/tests/<name>.tscn`.

## Review Focus
1. **Two or more fighters with the same element** (six Fires in 3 vs 3): separate pigments while spares last, no crash after. Task 1.
2. **Player names the new fonts cannot draw** (Arabic, emoji) or 16 wide letters: drawn in a fallback font, shortened with "…", never over the health number. Tasks 1 and 3.
3. **Hidden enemies**: a melded or masked Shadow, or any enemy while you are blinded, must not be given away at the screen edge. Task 6.
4. **Element switched mid-fight**: pigment, mark, name and slots follow within a frame. Task 3.
5. **Fighters that leave or die** (online quit, knocked out, spectating): no errors, "Out" on the plate, no arrows for them. Tasks 3 and 6.

## Files
| File | Job |
|---|---|
| `scripts/ui/ink_kit.gd` (new) | Colours, pigments, fonts, marks, outlined text |
| `scripts/ui/ink_bar.gd`, `shaders/ink_bar.gdshader` (new) | One brush-stroke bar |
| `scripts/ui/ink_mist.gd`, `shaders/ink_mist.gdshader` (new) | Paper wash behind a group |
| `scripts/ui/ink_plate.gd` (new) | One fighter: mark, name, note, number, bar |
| `scripts/ui/ink_slot.gd`, `shaders/ink_slot.gdshader` (new) | Ability and dodge blots |
| `scripts/ui/ink_ring.gd`, `shaders/ink_ring.gdshader` (new) | Ultimate ring |
| `scripts/ui/edge_markers.gd` (new) | Off-screen allies and charge warnings |
| `assets/ui/ink/marks/<element>.svg` (new) | White marks, from `references/ui/stillness/marks/` |
| `assets/ui/fonts/` | Three font files and their licence texts |
| `scripts/ui/match_hud.gd`, `squad_plates.gd`, `versus_banner.gd`, `overhead_bars.gd`, `name_tags.gd`, `scripts/arena/shared/hill_zone.gd`, `arena_match.gd` | Use the pieces above |
| `scripts/abilities/ability_controller.gd`, `ability_executor.gd`, four charge executors | "What is this fighter charging?" |
| `scripts/tests/hud_test.gd`, `scenes/tests/hud_test.tscn` (new) | The HUD's first test suite |
| `tools/hud_capture/hud_capture.gd` | Screenshots per map and mode |

---

### Task 1: Ink kit
**Interfaces, produces:**
`InkKit` (`RefCounted`): `INK`, `PAPER`, `SEAL`, `WASH: Color`; `pigment(id: StringName) -> Color` (unknown: `INK`); `assign_pigments(ids: Array[StringName]) -> Array[Color]`; `title_font() -> Font`; `body_font() -> Font`; `mark(id: StringName) -> Texture2D` (null if missing); `fit(value: String, font: Font, size: int, width: float) -> String`; `text(canvas: CanvasItem, at: Vector2, value: String, size: int, title: bool = false, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, color: Color = INK) -> void`. All static.

- [ ] **Step 1:** Download, **once the owner has approved it**, from `github.com/google/fonts` (`main/ofl/`): `zenantique/ZenAntique-Regular.ttf` (5.5 MB), `zenkakugothicnew/ZenKakuGothicNew-Medium.ttf` (2.3 MB), `ZenKakuGothicNew-Bold.ttf` (2.3 MB), and each family's `OFL.txt`, saved as `OFL-ZenAntique.txt` and `OFL-ZenKakuGothicNew.txt`. Copy the seven marks into `assets/ui/ink/marks/`.
- [ ] **Step 2:** Write `hud_test` in the style of `modes_test` (`_check`, exit code 1 on failure) with:
```gdscript
func _test_pigments() -> void:
	var spares: Array[Color] = [Color("c23a74"), Color("0f7f86"), Color("4a5bc4"), Color("8b4a2b")]
	_check(InkKit.assign_pigments([&"fire", &"water"]) == [Color("e8391b"), Color("1e6fd0")], "different elements keep their pigments")
	_check(InkKit.assign_pigments([&"fire", &"fire"]) == [Color("e8391b"), spares[0]], "the later of two Fires takes a spare")
	var six := InkKit.assign_pigments([&"fire", &"fire", &"fire", &"fire", &"fire", &"fire"])
	_check(six.slice(1, 5) == spares and six[5] == Color("e8391b"), "six Fires use every spare, then repeat")
	_check(InkKit.pigment(&"nope") == InkKit.INK, "an unknown element is plain ink")

func _test_kit() -> void:
	for id in MatchSettings.ELEMENT_IDS:
		_check(InkKit.mark(id) != null, "%s has a mark" % id)
	_check(InkKit.body_font().has_char("ع".unicode_at(0)), "names in Arabic have a font to fall back on")
	var short := InkKit.fit("WWWWWWWWWWWWWWWW", InkKit.body_font(), 16, 100.0)
	_check(short.ends_with("…") and InkKit.body_font().get_string_size(short, 0, -1, 16).x <= 100.0, "a long name is shortened to fit")
```
- [ ] **Step 3:** Run `hud_test`. Expected: fails, `InkKit` unknown.
- [ ] **Step 4:** Implement `InkKit`. Fonts are `FontVariation`s with `UiKit.body_font()` as fallback, which itself reaches the system fonts. Text outline: paper, a quarter of the text size, at least 4 px. Run `"$GV" --headless --path . --import`.
- [ ] **Step 5:** Run `hud_test`. Expected: all `ok:`, exit 0. **Checkpoint.**

### Task 2: Strokes, mist and the readability check (owner gate)
**Interfaces, produces:**
`InkBar` (`Control`): `mirrored: bool`; `stroke_seed: int`; `show_values(fraction: float, trail: float, flash: float, pigment: Color) -> void`; draws nothing but the hairline at fraction 0.
`InkMist` (`Control`): `strength: float = 0.75`; fills its own rect.

- [ ] **Step 1:** Add to `hud_test`: after `show_values(0.4, 0.7, 0.0, Color.RED)` the bar's material holds `fill == 0.4`, `trail == 0.7`, `pigment == Color.RED`; two bars do not share a material; `show_values(1.4, -1.0, ...)` clamps to 1.0 and 0.0. Run; expected: fails.
- [ ] **Step 2:** `ink_bar.gdshader`. Bristles are rows across the height (12 on the big bar, 7 on small ones). Each row starts up to 2.5 % late and lifts off up to 16 % of the filled length early, both from a hash of row and `stroke_seed`, so the end of the stroke stays ragged at every health value. Rows overlap; edges wobble by value noise in **pixels**, so long and short bars look alike. Damage trail: the same stroke in `WASH`, under the pigment. Track: a 2 px ink hairline at 40 %. `flash` mixes toward paper. Then `ink_mist.gdshader`: paper with a noise-torn, soft edge.
- [ ] **Step 3:** Run `hud_test`. Expected: pass.
- [ ] **Step 4:** Extend `hud_capture.gd`: `--map=<0-4>` (loads `MatchSettings.MAP_SCENES`), `--mode=<duel|ffa|2v2|3v3|koth>`, `--blind`, `--trial`. `--trial` hides the current HUD and draws one big and three small bars per pigment, body text at 14, 16 and 22 px and title text at 30 px, once with mist and once without. Default arguments still produce today's two shots.
- [ ] **Step 5:** Record the "before" speed while the old HUD is still in: three windowed runs of `tools/perf/fire_3v3_perf.tscn`, numbers noted in this file. Then capture `--trial` on all five maps and once with `--blind` (windowed, one at a time; the owner may be playing, so ask before opening windows). Expected: ten pictures plus the blind one in `build/hud/`, no `SHADER ERROR`.
- [ ] **Step 6: Owner gate.** Show the pictures. The owner judges whether strokes and words read on every map, and picks the mist strength. If Air or Lightning still wash out, try a thin ink edge on the stroke and show it again. **Do not start Task 3 without a yes.**

### Task 3: Health plates
**Interfaces, consumes:** `InkKit`, `InkBar`, `InkMist`, `MatchHud.HealthTrack` (unchanged). **Produces:**
`InkPlate` (`Control`): `enum Size { BIG, SMALL }`; `setup(fighter: Node3D, size: Size, mirrored: bool, ally: bool) -> void`; `refresh(delta: float, pigment: Color) -> void`; `static name_of(fighter: Node3D) -> String`; `static note(ally: bool, alive: bool, health_fraction: float, ultimate_ready: bool) -> String`.
`MatchHud.pigment_of(fighter: Node3D) -> Color`, assigned each frame in the order you, enemies, allies.

- [ ] **Step 1:** Add tests:
```gdscript
func _test_notes() -> void:
	_check(InkPlate.note(true, true, 0.24, false) == "Needs help", "an ally under a quarter health needs help")
	_check(InkPlate.note(true, true, 0.25, true) == "", "a healthy ally has no note")
	_check(InkPlate.note(false, true, 0.1, true) == "Ultimate ready", "an enemy's ready ultimate is announced")
	_check(InkPlate.note(false, true, 0.1, false) == "", "an enemy's low health shows on the bar only")
	_check(InkPlate.note(true, false, 0.0, true) == "Out", "the fallen are out")
```
  Then, in a 3 vs 3 arena built like `modes_test._arena`: every plate's pigment differs when all six elements differ; after `PlayerInput.select_element(1)` your plate reads "Water" in water's pigment on the next frame; a freed bot leaves no script error.
- [ ] **Step 2:** Run. Expected: fails.
- [ ] **Step 3:** Implement `InkPlate`. BIG: 416 px wide, mark, element in the title font at 30 px, "You" (or the rival's name) at 16 px, health number at 18 px, bar 24 px high with 12 bristles. SMALL: 291 px bar for enemies and 234 px for allies, 16 px text, 7 bristles, at most 50 px per row so three fit above the training box. Enemies mirrored, mark on the outside. `name_of`: `Network.get_player_name(OnlineDuel.peer_of(fighter))` online, else the element's `display_name`. Notes are red except "Out". The name gives way first when space runs out (`InkKit.fit`).
- [ ] **Step 4:** `MatchHud._build_top` uses two BIG plates; `_opponent_plate` keeps its name and is hidden in squads. `SquadPlates` keeps its class, its `Column` enum and `fighter_count()`, and becomes a column of SMALL plates. One `InkMist` behind each corner. The control hints sit under the lowest left plate. Delete `PlayerPlate` and the old plate drawing.
- [ ] **Step 5:** Run `hud_test`, `modes_test`, `match_flow_test`. Expected: pass. Capture `--mode=duel`, `2v2`, `3v3`, `ffa`; compare with `references/ui/stillness/fight_*.png`. **Checkpoint.**

### Task 4: Abilities, ultimate, gauge, reticle
**Interfaces, produces:** `InkSlot`: `_init(key: String, diameter: float)`, `refresh(abilities: AbilityController, ability_id: StringName, pigment: Color)`, `refresh_dodge(movement: CharacterMovement, pigment: Color)`, `state() -> Dictionary` (`filled: float`, `text: String`, `caption: String`). `InkRing`: `refresh(abilities: AbilityController, pigment: Color)`.

- [ ] **Step 1:** Add tests on `state()`: ready is `filled 1.0`, empty text; `set_cooldown(&"q", 3.2)` gives text "4"; under one second gives one decimal ("0.6"); a recastable ability gives caption "Again"; dodge reads "Dodge", and "Recover" while knocked down; an ability with several charges shows the count left. Run; expected: fails.
- [ ] **Step 2:** `InkSlot` (62 px, dodge 45 px): an ink blot with a wobbling edge and the icon in white (colour removed in the shader; abilities without a painted icon keep using `UiKit.draw_glyph`). Cooling: paper with an ink rim, a wash growing from the centre as it recovers, the seconds in the title font. Ready again: one short swell. Key underneath from `MatchHud.key_label`, caption beside it.
- [ ] **Step 3:** `InkRing` (99 px): ink disc with the icon; around it a brush ring paints itself clockwise from the top, dry at its moving end. While charging, the percentage sits under the icon. Ready: the disc turns pigment and the ring breathes. Icon and text turn ink on Air and Lightning.
- [ ] **Step 4:** `ResourceGauge` keeps its logic and draws with `InkBar` in ink: "Heat 64%", "Overheated" in red, "Umbra, full", Steel's three notches. `Crosshair` becomes a dot between two brush brackets, ink with a paper outline. Delete `AbilitySlot` and `UltimateDial`.
- [ ] **Step 5:** Run `hud_test`, `elemental_abilities_test`, `ultimate_test`, `steel_test`, `shadow_test`. Expected: pass. Capture all seven elements with `--element=`. **Checkpoint.**

### Task 5: Rounds, messages, ultimate stroke
- [ ] **Step 1:** Add tests: `set_score(2, 2, 1, 1)` shows one stroke per side and "Last round"; `set_score(2, 2, 1, 0)` shows "Round 2"; `set_score(1, 1, 0, 0)` (training) shows "Round 1", not "Last round"; `set_stage(3, 7, 2)` shows "Stage 3 of 7"; casting an ultimate shows the stroke with the move's name, and its bottom edge stays above 45 % of the screen. Run; expected: fails.
- [ ] **Step 2:** Round wins become upright strokes, yours left in your pigment, theirs right. In free-for-all and squads the rival's side is plain ink.
- [ ] **Step 3:** `ArenaMatch` wording and colours; timing and flow untouched:

| Now | Becomes | Colour |
|---|---|---|
| FINAL ROUND, ROUND n | Last round, Round n | ink |
| FINAL STAGE, STAGE n | Last stage, Stage n | ink |
| 3 2 1, FIGHT! | 3 2 1, Fight | ink |
| ROUND TO YOU, ROUND TO RIVAL | Your round, Their round | ink, red |
| ROUND TO YOUR TEAM, ROUND TO THE ENEMY | Your team's round, Their round | ink, red |
| K.O. and other headlines | unchanged | red |
| A PLAYER LEFT | A player left | ink |

- [ ] **Step 4:** The ultimate banner becomes one broad stroke in the caster's pigment, at -7 degrees, crossing at 26 % of the height: move name in the title font (ink, paper outline) and "Your ultimate" or "Noor's ultimate" under it. Same 1.5 s. `VersusBanner`: paper band, marks in pigment, "against" between them. `HillMeter`: two `InkBar`s and "Contested", "You hold the shrine" or "Shrine".
- [ ] **Step 5:** Run `hud_test`, `match_flow_test`, `modes_test`, `ultimate_test`. Expected: pass. Capture `--mode=koth` and an ultimate with the longest name ("The Forge Wheel"). **Checkpoint.**

### Task 6: What you cannot see (owner gate)
**Interfaces, produces:** `AbilityExecutor.is_charging() -> bool` (false). `AbilityController.get_charging_ability() -> AbilityDefinition` (null when none). `EdgeMarkers` (`Control`): `setup(hud: MatchHud, arena_match: ArenaMatch)`; `warnings() -> Array[Dictionary]` (`fighter`, `ability`); `lost_allies() -> Array[Node3D]`; `static edge_of(camera: Camera3D, point: Vector3, view: Vector2) -> Vector2` (`Vector2.INF` when on screen, else x at 0 or `view.x`, y between 30 % and 75 % of the height).

- [ ] **Step 1:** Add tests:
  - Fire holding `rmb`: `get_charging_ability().display_name == "Blazing Orb"`; null after release, after `cancel_ability` and after overheating (being hit does not stop a charge today; leave that alone). The same for Ice Snipe, Rail Shot, Hungering Dark and, in the air, Sky Cleave (ability id `steel_air_strike`; the others are `rmb`).
  - `edge_of`: a point ahead gives `INF`; right, left and directly behind give an edge.
  - An off-screen enemy holding Blazing Orb gives one warning; on screen gives none; an ally gives none.
  - No warning from an enemy whose `is_melded()` is true, from one with the meta `masquerade_copies`, or while `StatusEffects.is_blind(player)`.
  - Fallen allies, freed fighters and a knocked-out player give no arrows and no errors.
  
  Run; expected: fails.
- [ ] **Step 2:** `is_charging()` returns `not _fired` in the charge shot, rail shot, sky cleave and hungering dark executors: one override each, nothing else in those files. Remote and AI fighters run the same executors, so no new network message is needed.
- [ ] **Step 3:** `EdgeMarkers`, under the plates: brush arrow in the ally's pigment with "<name>, 22 m"; ink bleeding in from the edge in the enemy's pigment with "<name> is charging <move>", easing in over 0.15 s and out over 0.25 s. Several on one side stack instead of overlapping.
- [ ] **Step 4:** `OverheadBars` and `NameTags`: same positions, ranges and blue/red team colours; paper backing and ink edge instead of black, names in the new body font.
- [ ] **Step 5:** Run `hud_test`, `modes_test`, `shadow_test`, `lightning_test`, `new_moves_test`, `ai_behaviour_test`. Expected: pass.
- [ ] **Step 6: Owner gate.** Show each mode on its own map, one ultimate, one warning, one blind shot. Ask whether warnings and "Ultimate ready" feel fair; both are easy to drop.

### Task 7: Finish
- [ ] **Step 1:** In `online_duel_test`, on the client: the rival's plate reads "HostTester"; when the host holds a charge move, `get_charging_ability()` on the puppet is not null.
- [ ] **Step 2:** Frame time: three windowed runs of `tools/perf/fire_3v3_perf.tscn` against the Task 2 numbers. Accept at most 0.3 ms more on average and a 95th percentile within run-to-run noise. If effects changed in between, re-measure the old HUD from a copy of the project with the old `scripts/ui` files.
- [ ] **Step 3:** Run every suite in Testing Strategy plus `hud_test`, `valley_test` and `responsiveness_test` alone; then `tools/run_online_test.sh` and `tools/run_online_multi_test.sh` with `teams 4` and `ffa 4`. Expected: all pass; report any that do not.
- [ ] **Step 4:** When the owner says the game is closed, `bash tools/build_windows.sh`.
- [ ] **Step 5:** Vault: HUD and Menus, Testing Strategy (`hud_test`), Current State, Decision Log (Stillness; one fighter per element; HUD warnings), Asset Inventory (fonts, marks), Technical Debt (menus still in the old look), a session log. Add to HUD and Menus the recipe for a new fighter: one mark, one pigment.
- [ ] **Step 6:** Report. Commit only when the owner says so.
