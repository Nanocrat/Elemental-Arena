---
name: blender-modeling
description: Modelling Elemental Arena environment pieces in Blender (live via the Blender MCP or headless scripts) - modular architecture kits, props, statues, greyboxes - with angular low-poly forms, clean geometry, naming, budgets, validation and capture back to repeatable sources. Use for any Blender geometry work on environments or props (not hero characters, see Hero Models).
argument-hint: "[asset or kit to model]"
---

# Blender modelling (environment)

Rules of record: `Blender Workflow.md` §1a–3, §7, §9 (tooling, modifiers, export, layout validation). Look: `Environment Art Direction.md`. Triangle budgets: `.claude/skills/references/polycount-budgets.md` / `lowpoly-style` (props and environment only). This skill adds the **how-to-run-it**.

## Connect and check
- **Live Blender = BlendRelay** (owner's choice 2026-12-10, D27): the `mcp__blendrelay__*` tools, registered in Claude Code (local scope) as `uvx blendrelay-mcp==1.0.0 mcp`, matching the v1.0.0 add-on in Blender 5.3. Setup and troubleshooting: `Documentation/04 - Technical Reference/Development Environment.md` → BlendRelay.
  1. `blendrelay_blender_sessions`: get the `instance_id` (empty = the add-on isn't connected: ask the owner to click **Connect** in the N-panel BlendRelay tab).
  2. `get_scene_info` / `inspect_scene` before changing anything. If the owner's scene is open, **work in a new collection** (`<MAP>_<Stage>`) or a new file; never edit or delete their objects.
  3. `create_scene_checkpoint` before each stage; `restore_scene_version` to undo.
  4. **Design references:** `blendrelay_register_source` with a project path (e.g. `references/concept_art/Grand Dojo/*.webp`) and use it as visual context; say per image what it guides (shape / composition / palette). References guide, they aren't traced.
  5. Build with `build_scene_batch` for plain blocks/materials/cameras and `execute_blender_python` for operator/bmesh work; `mesh_edit` for Edit-Mode selections; `validate_mesh_selection` before export.
  6. Look with `capture_viewport` (view `camera` or `around`) / `capture_focused_view`, and read the image.
  - **Never** use `search_assets` / `import_asset` (third-party downloads; Owner Preferences: we make our own assets).
- Fallback: the official Blender MCP (`mcp__Blender__*`) still works for the same open Blender if BlendRelay is down.
- Headless: `E:/SteamLibrary/steamapps/common/Blender/blender.exe -b --factory-startup --python tools/blender/<map>/<script>.py -- <args>`.
- Live work must end up captured: port the operations into the map's generator script, or save a `.blend` to `tools/blender/source/<map>/`.

## Build modular, on a grid
- Pick the map's module grid first (Grand Dojo: 4 m pillar bay, 4 m storey, 1 m railing) and make every architectural piece snap to it. Origin at the piece's base centre (or the snap corner for walls/railings).
- One piece = one object = one reusable mesh: `DOJO_Pillar_Main`, `DOJO_Beam_4m`, `DOJO_WallBay_Window`, `DOJO_Railing_4m`, `DOJO_Stair_4m`, `DOJO_Roof_Eave_Corner`. Props: `DOJO_Prop_Lantern_Hanging`. Naming details: `references/naming-conventions.md`.
- Use linked duplicates in assembly scenes; export the **kit** (one copy of each piece) and assemble the map in Godot, unless a piece is unique (e.g. the altar).

## Modelling recipe (angular style)
1. Block the silhouette with primitives at real size; check it against the concept proportions from a gameplay camera angle.
2. Shape with operators (`bmesh.ops` / `bpy.ops.mesh`): extrude, inset, bridge, spin with few steps (roof sweeps 3–5 segments, pillars 8 sides).
3. One-segment bevels on light-catching edges only (bevel modifier limited by angle ~30°, width 2–6 cm by piece size). No subdivision on architecture.
4. Layer every big piece: stone plinth → body → cap/bracket. Add detail only where it changes the silhouette or catches light.
5. Organic hero props (guardian statues): block → sculpt or subdivide the high poly → decimate/retopo to budget → keep facets visible. Original designs only.
6. Clean up: merge by distance, recalc normals outward, delete loose, limited dissolve, no n-gons with concave outlines (triangulate them), apply transforms.

## Validate before export (script it, return a dict)
Per object: triangle count vs budget, non-manifold edges, loose verts, zero-area faces, has UV map (`UVMap`), material slots named (no `Material.001`), scale = 1, origin placement, name matches the convention. Report failures; fix them; don't export with failures.

## Look at it
Render the piece or kit from 3 angles (front ¾, side, gameplay-camera height) into `build/<map>/<stage>/`, then open the PNG and check it against the art-direction review checklist. Live: `render_viewport_to_path` or `get_screenshot_of_window_as_image`.

Materials/UVs → `low-poly-texturing`. Export + Godot side → `godot-environment` (and `godot-export` for exporter flags).
