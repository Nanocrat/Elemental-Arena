# Task for Claude Code — Elemental Arena texture material starter set

You are working on my existing game, **Elemental Arena**, a low-poly 3D elemental arena game set in a valley dominated by a gothic castle.

I have supplied a small visual reference pack in this folder:
- `references/lowpoly_gothic_texture_atlas_reference.png`
- `textures/castle_stone_albedo_reference.png`
- `textures/floor_stone_albedo_reference.png`
- `textures/dark_wood_albedo_reference.png`

## Goal
Create a small, coherent, game-ready material set inspired by these references:
1. Gothic castle stone — walls, towers, pillars.
2. Castle floor stone — corridors, halls, stairs and paving.
3. Dark medieval wood — doors, crates and furniture.

The references establish the art direction only. They are cropped concept-art samples, **not production-ready seamless textures**. Do not simply apply them to the game and call the task complete.

## Art direction
- Stylized low-poly geometry with hand-painted / faceted material treatment.
- Large readable shapes and broad color regions; low-frequency detail.
- Dark slate and muted purple-grey stone, warm dark brown wood.
- Restrained cracks, bevel highlights and wear; avoid photorealistic grunge, tiny noisy detail, and excessive bump.
- Geometry and lighting should provide most of the depth. Materials should reinforce the low-poly style.
- Keep the visual language consistent across all three materials.

## Work carefully
1. First inspect the repository, engine version, renderer, current asset structure, material conventions, and any existing texture-generation tools. Do not assume paths or versions.
2. Report the proposed output paths and workflow before making broad changes. Keep the scope limited to this material task.
3. Create genuinely seamless/tileable 1024×1024 base-color textures for the three materials. If you have access to an image-generation tool, use the supplied references as style guidance and generate each material as a separate texture (not a labeled atlas, not a mockup, and not a material sphere). If no image-generation capability is available, say so clearly and create a procedural texture-generation workflow or Blender Python script that produces coherent stylized results; do not pretend procedural output is equivalent to the reference artwork.
4. Make tile edges match. Validate by repeating each texture in a 3×3 grid and inspect for visible seams. If possible, include a small preview image for each material.
5. Create supporting maps only when technically justified: subtle tangent-space normal, roughness, and optional AO. Do not fabricate a normal map by renaming the albedo or use an arbitrary grayscale image as a physically meaningful map. Keep normal strength subtle for the low-poly style.
6. Integrate materials using the project's actual engine conventions. For Godot, use suitable StandardMaterial3D resources and ensure texture repeat is enabled where needed. Do not alter unrelated gameplay systems.
7. Test on representative meshes (stone wall, floor plane, wooden crate) under existing game lighting. Check readability at gameplay distance, tiling, scale, and performance.
8. Keep source/reference images unchanged. Use clear filenames and document texture resolution, color space, map purpose, tileability, and material settings.

## Deliverables
- Three separate game-ready material folders or resources for castle stone, floor stone, and dark wood.
- Base-color maps at 1024×1024 minimum (2048 only if justified).
- Optional validated normal/roughness/AO maps where appropriate.
- A preview showing each texture tiled 3×3 and applied to a representative mesh.
- A concise README explaining import settings, material parameters, and how to add variations.
- A clear report stating what was generated, what was tested, and any limitations.

## Constraints
- Do not overwrite or delete existing assets.
- Do not install dependencies or invoke external services without asking first.
- Do not change gameplay code, scene structure, or project settings unrelated to material import.
- If the project is not Godot, adapt to the actual engine after inspection.
- Be honest about whether you generated image textures, procedural textures, or only reference previews.
