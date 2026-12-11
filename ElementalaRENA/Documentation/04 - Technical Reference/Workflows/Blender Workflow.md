# Blender Workflow

_Adopted 2026-12-08 by the owner as the asset pipeline for all visible 3D art (D12 in [[Decision Log]]); extended the same day to use Blender's own tools and a live Blender connection for more complex models (D13). Text is the owner's; "**Here:**" notes adapt it to this repo._

## Core rule

**All visible 3D assets are modelled, UV-unwrapped, textured and prepared in Blender. Godot handles scene assembly, gameplay, physics, lighting, shaders and rendering.**

Blender is the primary environment-art and asset-production tool; Godot is where finished assets are imported and integrated.

Nothing visible is built from primitive placeholder geometry inside Godot, except temporary prototypes and explicitly procedural gameplay effects. Invisible collision shapes, navigation meshes, spawn markers, triggers and gameplay helpers are created or configured in Godot.

> **Here:** much of the current world predates this rule and is still built from Godot primitives — see "Migration status" below and [[Technical Debt]].

## 1. Software & environment
- **Blender** 5.3 · **Godot** 4.4+ (Forward+) · **export** glTF 2.0 / GLB.
- Blender automation: Python scripts in background mode, `blender.exe -b --factory-startup --python <script> -- <args>`, using Blender's bundled Python.
- Live Blender: **BlendRelay** (`mcp__blendrelay__*`, D27): scene tools, checkpoints, viewport captures and registered reference images; official Blender MCP as fallback. See §1a and [[Development Environment]].
- Godot automation: GDScript and editor tooling where appropriate.

> **Here:** Blender is installed at `E:/SteamLibrary/steamapps/common/Blender/blender.exe` (the `C:\Program Files (x86)\Steam\…` path in the original text doesn't exist on this machine). See [[Development Environment]].

## 1a. Using Blender's tools
Models are getting more complex than hand-placed faces can carry. Build them with Blender's own modelling, UV and baking tools, driven by script or interactively, not by writing raw vertices for everything.

**Two ways to drive Blender**
| Mode | Use for | Requirements |
|---|---|---|
| **Headless script** (`tools/blender/*.py`, `blender -b`) | Anything that must be repeatable: generating kits and variants, batch export, texture generation, validation | Blender install only |
| **Live Blender (MCP)** | Inspecting a scene, viewport screenshots, iterating on shape/proportions, one-off fixes, checking UVs and materials by eye | Blender open, BlenderMCP addon connected, `blender` MCP server available to Claude Code |

Rule: live changes are never the only record. Once a model is right, capture it either back into its generator script or as a saved `.blend` source (§7). Nothing in the game may depend on manual state that only existed in an open Blender session.

**Modelling — prefer Blender's operators and modifiers**
- Primitives + edit tools (`bmesh.ops` / `bpy.ops.mesh`): extrude, inset, bevel, loop cut, bridge edge loops, spin/screw — instead of building faces by hand.
- Modifiers for non-destructive work, applied before export: **Mirror** (symmetry), **Array** + **Curve** (repeated trim, railings, chains), **Bevel** (catch-light edges, limited by angle), **Boolean** (exact; doors, windows, carved detail), **Solidify** (thin shells: cloth, armour), **Weighted Normal** where shading needs it.
- Organic or detailed forms (statues, creatures, hero props): block out → **Subdivision Surface** / sculpt the high-poly → retopologise or **Decimate** to budget → bake detail down (below). Stay inside the `lowpoly-style` budgets for the in-game mesh.
- Curves (bezier/path) for arches, tracery, banners, cables; convert to mesh before export.
- Clean-up before export: merge by distance, recalculate normals, delete loose, limited dissolve, triangulate problem n-gons, apply transforms.

**UVs**
- Mark seams along natural breaks, then **Unwrap**; **Smart UV Project** for hard-surface pieces; **Pack Islands** with margin; keep texel density consistent (Texel Density checker or a script).
- Tiling materials may keep projected UVs (as the current kits do); unique assets get proper unwraps.

**Texturing and baking**
- Painted look: tileable textures from `painted_textures.py`, Blender **Texture Paint** for unique touch-ups, or procedural node setups **baked** to images (glTF can't carry procedural nodes).
- **Bake** high→low: normal (subtle), AO (mild, per §6), and colour/emit where useful, into the asset's UV layout. Bake via `bpy.ops.object.bake` (Cycles) in scripts so it's repeatable.

**Rigging and animation** (characters, creatures, moving props): Armature + automatic/painted weights, actions as named clips (`godot-export` naming), checked in Godot. See [[Hero Models]], [[Bending Animations]].

**Validation** stays scripted: polygon counts vs budget, non-manifold/loose geometry, missing UVs, material names, scale and origin — run before every export.

> **Here:** live Blender is optional tooling, not a dependency — every asset must still rebuild from `tools/blender/` scripts or a committed `.blend` in `tools/blender/source/`. If the MCP tools aren't available in a session, use headless scripts. Existing generators build geometry largely by hand-placed faces (`Builder` in `build_castle_kit.py`); new or reworked complex models should move to operators/modifiers as above.

## 2. Coordinate system & scale
- Godot: right-handed, **Y up**, X right, forward −Z. Blender: **Z up**. The glTF exporter converts (+Y up); validate orientation, scale, normals and animation transforms in Godot after import.
- 1 Blender unit = 1 Godot unit ≈ 1 m. Apply rotation and scale before export; keep real-world proportions consistent.

## 3. Modelling
All visible geometry is made in Blender: castle and interior architecture, environment (trees, rocks, cliffs, grass), props (crates, barrels, furniture, torches, statues), decoration (banners, stained glass, ornaments), and water or other environment meshes where appropriate.

Rules:
- Readable silhouettes, low-poly geometry, deliberate polygon budgets for size and camera distance (budgets: `lowpoly-style` in [[Claude Skills]] — props/environment only, never the heroes).
- No unnecessary or overly dense geometry; selective bevels to catch light; bevel before booleans when needed; exact booleans for architectural openings.
- Inspect and triangulate problem concave faces; recalculate normals and check shading before export; no unnecessary modifiers or unapplied transforms.

**Visual direction:** stylised low-poly gothic fantasy — hand-painted textures, broad colour regions, angular surfaces, dark stone, muted vegetation, crimson accents. Geometry carries the shape and depth; textures support it rather than replace it. Must still read under our cel shading ([[Art Direction]]). Game-wide environment standard and per-map themes (e.g. the Japanese-inspired [[Grand Dojo]]): [[Environment Art Direction]].

## 4. UV mapping & texturing
Every visible asset has an intentional UV layout. Textures: stylised, hand-painted, low-poly-friendly detail, consistent palette, minimal noise, nothing photoreal.

| Asset type | Resolution |
|---|---|
| Small props | 512² |
| Standard environment assets | 1024² |
| Large architecture | 1024–2048² |
| Unique hero assets | 2048² when justified |

Texel density starting point: ~64–128 px per metre, adjusted for importance and performance.

Maps — only those that help: albedo, normal, roughness, metallic, AO. Prioritise well-painted albedo over complex PBR.

Workflow: reusable seamless tileables for stone, wood, dirt; unique UV textures for distinctive assets (banners, stained glass, decorative props); reuse materials; avoid one-off materials; consistent texture sizes; pack efficiently.

> **Here:** texture style reference: `ElementalArena_Texture_StarterPack/` (owner-supplied). `tools/blender/painted_textures.py` paints matching tileable textures (chamfered blocks, lit bevel rim, flat facets, restrained cracks); run it alone for PNGs plus a 3×3 seam check. We have no painting tool in the loop, so "hand-painted" textures are generated by our own scripts (Python/Blender bakes), as with the icons ([[Ability Icons]], D9). Existing models carry colour as vertex colours (`Col`) without UVs — they predate this rule.

## 5. Materials & Godot compatibility
- Author with Principled BSDF in a glTF-compatible setup; Godot imports geometry, UVs, textures and supported material properties.
- Godot-specific effects get Godot materials (StandardMaterial3D / ShaderMaterial): emissive crystals, glowing stained glass, water, dissolves, outlines, elemental VFX.
- Don't expect Blender procedural nodes to transfer — bake or recreate them.

> **Here:** at load, game code swaps imported materials by name for `ToonStyle` materials (cel shading + ink outline). `ToonStyle.world()` accepts an albedo texture, so painted textures plug into the toon shader rather than replacing it. Material names are the contract (e.g. `Bark`, `Leaves`, `Glow` in `ValleyBuilder._load_models`).

## 6. Ambient occlusion & lighting
Godot does real-time lighting (directional, point/spot, environment, shadows, SSAO, volumetric fog, emission/glow). Blender may bake AO into textures, but:
- no baked direct light or strong directional shadows in general-purpose textures;
- no excessive baked darkness, and no AO applied twice;
- materials must read under varied lighting. Final look is validated in Godot.

> **Here:** current vertex-coloured models bake a soft top-down light into `Col` (`tools/blender/build_props.py`). Keep it mild, or drop it once textured.

## 7. Export pipeline
Before export: apply transforms → verify normals → verify UVs → remove stray objects → check material assignments → apply modifiers → embed/reference textures correctly → validate object names → check duplicate geometry → run validation.

Separate GLBs for independently reusable assets; related architectural modules may share one. Keep `.blend` sources apart from exported game assets.

> **Here (adapted folder layout, no duplicate project dirs):**
> | Purpose | Location |
> |---|---|
> | Generator scripts | `tools/blender/` (e.g. `build_props.py`, `build_heroes.py`) |
> | Exported GLBs | `assets/environments/` (environment, props), `assets/characters/` |
> | Textures | `assets/materials/textures/` (when added) |
> | `.blend` sources | `tools/blender/source/` — outside `assets/` so Godot doesn't import them |
> Simple kits stay script-generated (the script is the source of truth). Complex models (sculpted, baked, rigged, or finished interactively) keep a committed `.blend` source next to any script that exports it. Asset list: [[Asset Inventory]].

## 8. Collision & gameplay integration
Visible meshes and collision are separate concerns: Blender makes the visuals, Godot the collision and physics.
- StaticBody3D for static objects; CollisionShape3D for simple shapes; ConcavePolygonShape3D for suitable static environment; ConvexPolygonShape3D for appropriate dynamic objects; Area3D for triggers.
- Prefer simple collision; it must match gameplay boundaries, not every visual detail; watch performance on large environments.

> **Here:** e.g. hill outcrops keep a `BoxShape3D` sized for wall-runs while the visible `Rock_Outcrop` is stretched to it; boulders use `Mesh.create_convex_shape()` (cached in `ValleyBuilder.model_shape`).

## 9. Procedural generation & validation
Generators (Python) should give consistent dimensions, modular wall/floor segments, reusable components, configurable materials, consistent names and repeatable output.

Layout generators validate overlaps, near-misses, door/window openings, stair clearances, traversal space, collision bounds, arena dimensions and spawn/gameplay locations — before export and before integration. Don't rely on visual inspection alone.

> **Here:** in-game layout checks live in the headless suites ([[Testing Strategy]]), e.g. `valley_test` walks into the castle hall and over the bridge.

## 10. Preview & QA
Every significant asset or batch is previewed before it counts as finished.
- **Blender:** topology, UVs, materials, normals and shading, renders from representative angles.
- **Godot:** import, scale and orientation, material look, lighting and shadows, collision, test in the real environment, performance, visual consistency.

The final authority is how it looks and performs in Godot. Previews go to the owner before integration ([[Owner Preferences]]); Godot screenshots per [[Preview Screenshots]].

## 11. Who does what
- **ChatGPT:** modelling breakdowns, visual direction, material/texture requirements, reviews of approach, troubleshooting, recommendations.
- **Claude Code:** inspects the repo; writes Blender Python automation; drives live Blender (MCP) when connected; models with Blender's operators and modifiers; UVs, baking and materials; exports into the project; Godot materials; validation and integration fixes; documents assets and workflows.
- **Blender:** source of truth for visible geometry and texture authoring.
- **Godot:** source of truth for gameplay, physics, scene assembly, rendering and runtime behaviour.

## Final rule
**Create in Blender. Export to Godot. Validate in Godot.** Keep a consistent low-poly gothic-fantasy look; never trade visual consistency, gameplay readability or performance for unnecessary geometric or material complexity.

## Migration status (2026-12-08)
| Content | Status |
|---|---|
| Heroes (`build_heroes.py`) | Blender ✔ · vertex colour / no UVs |
| Remade fighters (`source/<element>_fighter.blend` → `export_fighter_proto.py`) | Blender ✔ · flat material colours / Smart UVs |
| Valley trees, rocks, outcrops, props (`build_props.py`) | Blender ✔ · vertex colour / no UVs |
| Valley castle (`build_castle_kit.py` → `castle_kit.glb`) | Blender ✔ · UV-mapped, painted textures ✔ |
| Valley ruins (kit `Ruin_*` pieces) | Blender ✔ · textured ✔ |
| Valley lake bridge (kit `Lake_Bridge`) | Blender ✔ · textured ✔ |
| Valley shrines, waterfall | Godot primitives ✘ |
| Cinder Caldera, Frostbound Harbour, Stone Arena structures | Godot primitives ✘ |
| Valley rocks, reeds, giant statue (kit) | Blender ✔ · textured ✔ |
| Valley terrain, mountains | Shape procedural in Godot (gameplay heightmap); surface painted with script-made textures via `shaders/terrain_paint.gdshader` |
| Valley lake | Godot shader (painted toon water with depth foam) |
| Clouds | Procedural meshes in Godot |

Related: [[Hero Models]], [[Claude Skills]], [[Art Direction]], [[Add an Arena]].
