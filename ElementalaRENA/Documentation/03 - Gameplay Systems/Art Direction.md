# Art Direction

Implemented: cel shading (two-tone with cool shadow tint, mid band, rim, glint), inverted-hull ink outlines, volumetric fog light shafts, colour grade.
- `shaders/toon.gdshader`, `shaders/toon_outline.gdshader`; `scripts/vfx/toon_style.gd` (`apply`, `to_toon`, `world`, `outline`). `face_*` materials skip outlines; world geometry gets no rim (avoids wash-out on large flat surfaces).
- Effects: `scripts/vfx/vfx.gd`, `lightning_arc.gd`, `water_whip_visual.gd`, `heat_aura.gd`, `status_indicator.gd`.
- Environments (shape/material language, per-map theme sheets) → [[Environment Art Direction]].
- Characters → [[Hero Models]]; the owner's standard for fighters → [[Character Art Direction]]. New UI and VFX must fit this look ([[Owner Preferences]]).
