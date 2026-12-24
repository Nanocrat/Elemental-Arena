# Session - 2026-12-22 - Fire v2 and Cloth Physics

**Owner feedback:** fighters look lifeless, some clothing clips, torsos look too cartoonish, no proper clothes; wants body layout like a mannequin turnaround picture. Design: `Documentation/10 - Plans and Specs/specs/2026-12-22-fire-v2-design.md`.

**Done**
- Fire v2 as a separate model (17.5k triangles, 21 cloth/hair chains). Current Fire untouched and still in game.
- `ClothPhysics` (Godot `SpringBoneSimulator3D`), attached in `player_animation_controller.gd` wherever a model is built, swapped or copied; does nothing for models without cloth bones.
- `tools/fighter_capture/`: same moves for any fighter model, frames plus bone poses.
- Second pass (owner: "perfect his issues and change his hairstyle to match"): coat opened at the front and sides with broad folds instead of pleats, three chains per panel, inner layer removed; swept-back flame hair with a side-parted fringe replaces the upright spikes.
- Hairstyles: six shown to the owner, who picked the **warrior tail** (now the default in `build_fire_v2.py`; the rest stay in `tools/blender/fire_hair_styles.py`). The tied tail is one physics chain (part `tail`); 17.4k triangles, 17 chains in total.
- The animation session edits `player_animation_controller.gd` too: re-check clipping once its clips are final.

**Measured:** hanging-cloth points inside legs or torso over idle, run, dash, jumps, combo and knockdown: 12.1% on current Fire, 1.1% on v2 (worst: dash 3.6%, third combo hit 3.0%). Cloth cost for 8 fighters: 2.4 ms a frame in the editor build, headless (3.9 ms before hair locks shared chains).

**Tests:** `cloth_physics_test`, `match_flow_test`, `menu_flow_test`, `shadow_test`, `steel_test`, `ultimate_test` pass. Not run: other suites, online. All four colours checked on v2 (`build/fire_v2/colours.png`). Not checked: hand play.

**Later the same day:** owner approved; Fire v2, its rival and splash art are in the game, all suites and the online duel passed.

**Next:** the other fighters, one at a time.
