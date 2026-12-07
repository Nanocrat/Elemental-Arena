# VFX Flipbooks
`python tools/generate_fire_flipbook.py [out_dir] [preview_dir]` (default out `assets/vfx/fire/`): four white layers (glow, rim, mid, core), 1024 px, 4×4 = 16 frames, nothing within 4 px of a cell edge (asserted), plus a tinted preview sheet and GIF.
Status: fire generated and previewed; **not in `assets/` or the game yet** — the owner approves before integration ([[Owner Preferences]]). Planned integration: 4 stacked particle emitters (one per layer, tinted in-game) + white flash, hitstop, camera shake on hit.
