# Elemental Arena — Low-Poly Gothic Texture Starter Pack

## Visual direction
Stylized low-poly / hand-painted fantasy materials for a gothic castle in a valley. Keep large readable shapes, broad value changes, restrained surface noise, and a dark slate / muted purple stone palette with warm dark wood and selective crimson accents. Let the geometry do most of the work; textures should support the silhouette rather than compete with it.

## Included files

- `references/lowpoly_gothic_texture_atlas_reference.png` — the full generated visual reference sheet.
- `textures/castle_stone_albedo_reference.png` — cropped and enlarged castle-stone sample.
- `textures/floor_stone_albedo_reference.png` — cropped and enlarged floor-stone sample.
- `textures/dark_wood_albedo_reference.png` — cropped and enlarged dark-wood sample.
- `CLAUDE_PROMPT.md` — a ready-to-paste task prompt for Claude Code.

## Important limitations
These PNGs are **visual reference samples**, not finished production textures. They were cropped from a concept atlas and enlarged to 1024×1024; they are not guaranteed to tile seamlessly, and they do not include validated normal, roughness, metallic, or ambient-occlusion maps. Do not treat the labels or atlas layout as texture content. Use the images as style references while creating proper game-ready materials.

## Recommended first implementation
1. Inspect the existing project and identify its actual renderer, material workflow, texture conventions, and asset folders before changing anything.
2. Create three material prototypes: castle stone, floor stone, and dark wood.
3. Prefer seamless, tileable 1024×1024 base-color textures with restrained stylized detail. If generating procedural materials, use deterministic seeds and expose a few parameters for variation.
4. Create technically appropriate supporting maps only where useful. For a low-poly look, keep normal intensity subtle; flat-shaded geometry and vertex normals should provide most of the form.
5. Test the materials on representative wall, floor, and crate meshes under the game's actual lighting. Check tiling at normal gameplay distance and close up.
6. Avoid modifying unrelated gameplay code or replacing existing assets without approval. Keep originals and document every new file.

## Godot notes
For Godot StandardMaterial3D, use the base-color image as Albedo Texture. Set texture repeat/wrap to enabled for tiled surfaces. Use roughness values appropriate to the material (stone and wood generally fairly rough); do not add a normal map just for the sake of having one. For stained glass or emissive rune accents, use separate materials rather than baking glow into ordinary stone albedo.
