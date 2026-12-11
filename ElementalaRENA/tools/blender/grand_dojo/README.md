# Grand Dojo — generator scripts

Headless Blender scripts that build the Grand Dojo kit (the scripts are the source of truth for
script-built pieces; interactively finished pieces keep a `.blend` in `../source/grand_dojo/`).

Planned, one script per stage (see the `environment-art` skill):
- `greybox.py`            — layout blockout (floor, balconies, halls, stairs, spawns) → `assets/environments/grand_dojo/dojo_greybox.glb`
- `textures.py`           — painted tileables ✔ (reuses `../painted_textures.py`) → `assets/materials/textures/grand_dojo/*.png` + seam sheets in `build/grand_dojo/textures/`
- `build_dojo_kit.py`     — architecture modules (pillars, beams, wall bays, railings, stairs, roofs) ✔ built;
                            `-- <root> [render_dir] [blend_out]` → validation + previews (`build/grand_dojo/kit/`);
                            GLB export (`dojo_kit.glb`) comes with integration after owner approval
- `build_dojo_props.py`   — props and decor ✔ built (statues, gong, altar, braziers, lanterns, banners, dummy, racks, drum, crate, barrel);
                            `-- <root> [render_dir]` → validation + previews (`build/grand_dojo/props/`); GLB at integration
- `assemble_dojo.py`     — map art ✔: kit + props on the greybox layout → `assets/environments/grand_dojo/dojo_art.glb` (+ renders with `-- <root> [render_dir]`)
- `validate.py`           — budgets, names, UVs, normals, scale, origins; run before every export

Run: `blender -b --factory-startup --python tools/blender/grand_dojo/<script>.py -- <args>`
Brief: `Documentation/03 - Gameplay Systems/Grand Dojo.md`.
