# Grand Dojo greybox — backup v1 (2026-12-10)
Snapshot of the first greybox, kept while the dojo is rebuilt with BlendRelay.
- `greybox.py` — the generator as it was; `dojo_greybox.glb` — the exported greybox the game used; `dojo_greybox_v1.blend` — the built scene.
- `renders/` — Blender previews. `.gdignore` keeps Godot from importing this folder.
Restore: copy `dojo_greybox.glb` back to `assets/environments/grand_dojo/` (the game's map 4 loads it from there).
