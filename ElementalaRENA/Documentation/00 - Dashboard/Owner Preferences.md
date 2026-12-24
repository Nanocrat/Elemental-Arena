# Owner Preferences

Stated by the owner; follow unless told otherwise.
- Commit **only** when the owner says "commit". Never push or merge unasked.
- When the owner says the game is closed → [[Rebuild the Exe]].
- After finishing any set of changes, always rebuild the exe (`tools/build_windows.sh`) so the owner can test (2026-12-09).
- Visual work: show screenshots; show new art previews **before** integrating.
- Animation quality is a top priority.
- Designs must be original (Avatar-*styled*, never copies of existing games' assets).
- Keep the established [[Art Direction]].
- Visible 3D art: create in Blender, export to Godot, validate in Godot — [[Blender Workflow]].
- HUD layout: health bars on top (player left, opponent right); abilities 3 / ultimate / 3 at bottom centre.
- Don't download or run unverified third-party tools; make content with our own scripts. Approved exception: BlendRelay MCP for live Blender work (2026-12-10, D27), without its asset downloads. Approved exception: CC0 skybox panoramas (2026-12-11, D35); textures stay our own painted ones. CC0 sound effects were tried (D36) and dropped (2026-12-14, D53): the owner prefers our own generated sounds, which fit the elements better.
- Fighters follow [[Character Art Direction]]: faceted angular anatomy, anime faces, a unique hairstyle per fighter. Build them **one at a time**, each saved as a separate prototype; integrate only after the owner approves.
- Never overwrite existing characters or production files without permission; don't modify the original Lightning fighter.
- Fire keeps its single left pauldron (layered plates, flame points, gem).
- Only abilities stun; basic attacks never stun, launch or knock down (2026-12-11, D36).
- Tests and captures must leave the computer usable: low graphics, at most two Godot runs at a time (2026-12-24).
- Effects stay readable: the painted brush look, but never so much that fighters are hard to see (2026-12-24, D98).
