# Environment Art Direction

_Adopted 2026-12-10 from the owner's environment-pipeline brief. The single reference for how every Elemental Arena environment looks. Process lives in the skills (`environment-art` and friends, see [[Claude Skills]]); the tooling lives in [[Blender Workflow]]. This note says **what good looks like**; it doesn't repeat how to build it._

## Identity in one line
**Stylised, angular low-poly architecture with painted, faceted surfaces, shaded by our cel shader and inked outlines, so it sits in the same world as the fighters ([[Character Art Direction]]).**

Every map has its own theme (gothic valley, volcanic caldera, frozen harbour, Japanese-inspired dojo), but they all share the shape language, material language and rendering below.

## Shape language (mandatory)
- **Angular silhouettes.** Curves are made of a few straight segments: roof sweeps as 3-5 bends, round pillars as 8-sided (12 at most for hero pillars), arches as stepped chords. Faceting should be visible.
- **Deliberate bevels.** One chamfer segment on edges that catch light (pillar corners, beam ends, stair noses, railing caps). No micro-bevels, no smooth subdivision.
- **Readable layering.** Stone base → wood/lacquer body → dark roof. Every big piece has a base, a body and a cap; no bare boxes standing on the floor.
- **Geometric detailing where it shows.** Bracket stacks under eaves, beam ends, railing posts, plinths. Detail density rises towards the fighting floor and eye level and falls off with distance.
- **Proportions are consistent across a map**: one beam thickness, one railing height (1.0 m), one step height (≤ 0.3 m visually, with hidden slope collision), one pillar family per map.

**Avoid:** randomly stacked cubes; uniform un-bevelled boxes; smooth/rounded cartoon forms; subdivision-smooth organic shapes on architecture; geometry that doesn't change the silhouette or catch light; photoreal scans or textures.

## Material language
- **Albedo carries the colour; `ToonStyle` carries the light.** Textures are painted albedo with broad flat facets (Voronoi cells), a lit bevel rim on upper-left edges, dark gaps/mortar, a few restrained cracks. This is what `tools/blender/painted_textures.py` produces; reuse and extend it.
- **Triangular colour blocking.** Large surfaces are broken into faceted colour regions (a few tones of one hue), not noise. Hand-painted gradients run top-light → bottom-dark only within a plank/block, never as baked scene lighting.
- **Controlled contrast.** One dominant hue per material, value contrast between neighbouring materials (dark roof vs light paper walls vs saturated lacquer). Saturation is spent on focal pieces (pillars, banners, lanterns), not on floors.
- **No baked lighting** in reusable textures: no cast shadows, no directional light, AO mild and only in unique bakes ([[Blender Workflow]] §6).
- Resolutions: 1024² for important tileables and large architecture, 512² for small props; seamless where the material tiles. Every texture is its own PNG file.
- Emissive parts (lantern paper, brazier coals, elemental glyphs) are separate materials so Godot can give them emission/glow.

## Lighting and atmosphere (in Godot)
- Key light + sky fill + colour grade per map, set in the arena's environment scene; volumetric fog shafts for interiors.
- Warm practical lights (lanterns, braziers) against a cooler ambient: the cel shader's cool shadow tint does the rest.
- The fighting floor must stay the best-lit, least-busy area: fighters and VFX read first, architecture second.

## Gameplay readability (overrides beauty)
- The floor is calm: low-contrast texture, no patterns that read like ground markers or hazard decals.
- Elemental VFX colours (fire orange, water cyan, earth ochre, air white, lightning violet-blue, shadow ink) must stand out from the map's palette; flag any map colour that competes.
- Walls you can wall-run on read as walls; decorative walls you can't use are set back or capped.
- Silhouette test: at gameplay camera distance, a greyscale screenshot still shows floor / cover / walls / out-of-bounds clearly.

## Per-map theme sheets
Each map adds a short theme sheet here (palette, signature pieces, what it borrows from its concept art). Keep it to a table.

### The Grand Dojo (2026-12-10)
_The 2026-12-22 rework (D79) keeps these roles but is lighter and calmer: honey floor, mostly plain timber and white plaster, red only on pillars, railings, banners and shrine, a sunny autumn afternoon outside. Colours in `tools/blender/grand_dojo_v2/textures.py`._
Concept art: `references/concept_art/Grand Dojo/` (owner-supplied; guides composition, proportions and colour, never traced or used as textures). Full brief → [[Grand Dojo]].

| Role | Material | Colour (sRGB, approximate) | Notes |
|---|---|---|---|
| Dominant structure | Red lacquer wood (pillars, railings, beams) | `#8E2620` body, `#B8402F` lit rim, `#4E1512` gaps | The focal colour; worn darker at feet |
| Floor | Dark warm planks | `#5A3A26` → `#7A5034` | Calm; the inlaid diamond ring is a subtle tone shift, not a bright line |
| Ceiling / beams | Brown-black timber | `#3A2418` | Exposed trusses, bracket stacks |
| Walls | Paper/plaster panels in timber frames | `#E6CFB8` | Lit warm from behind where there's a window |
| Roofs | Indigo-slate curved tiles | `#2E3048` → `#4A4C6E` | Roof sweep in 3-5 bends; tile rows modelled at the eaves only |
| Stone | Grey cut stone (plinths, stairs, statue, brazier bases) | `#5E5F6A` → `#8A8B96` | Big chamfered blocks |
| Accent | Banner cloth + cream/gold emblem | `#A1281F` + `#E8C98A` | Emblems are **our element glyphs**, not the generic diamond in the concept |
| Light | Lantern paper, brazier fire | `#FFB04A` emissive | Separate emissive materials |
| Exterior | Dusk mountains, waterfall, red maples | cool violet sky, `#B8323A` leaves | Backdrop only beyond the boundary |

Interior and exterior share the pillar family, roof profile and railing design, so the courtyard reads as the same building.
