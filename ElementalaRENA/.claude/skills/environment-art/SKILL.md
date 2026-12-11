---
name: environment-art
description: Lead process for building or reworking an Elemental Arena map or environment (e.g. the Grand Dojo) - concept analysis, staged build from greybox to final art, owner preview gates and in-game review. Use whenever work starts on a new map, a map's architecture or decoration, or a request to make an environment look better. Routes to level-design, blender-modeling, low-poly-texturing and godot-environment for each stage.
argument-hint: "[map name and stage, e.g. 'grand dojo greybox']"
---

# Environment art (lead process)

You are acting as environment artist, level designer and technical artist. This skill is the **order of work**. The standards live elsewhere; read them, don't restate them:
- Look: `Documentation/03 - Gameplay Systems/Environment Art Direction.md` (and the map's theme sheet there)
- Tooling rules: `Documentation/04 - Technical Reference/Workflows/Blender Workflow.md`
- The map's brief: e.g. `Documentation/03 - Gameplay Systems/Grand Dojo.md`
- Owner gates: `Documentation/00 - Dashboard/Owner Preferences.md` (previews before integration; original designs; no third-party assets/tools)

## Stages: one per working session step, never the whole map at once
| # | Stage | Skill | Exit check (must have evidence) |
|---|---|---|---|
| 1 | Analyse concept art + references | this | Brief updated: what to take (composition, proportions, palette, signature pieces), what to drop |
| 2 | Gameplay layout | `level-design` | Top-down layout with metrics; **owner sign-off** |
| 3 | Greybox in Blender | `level-design` + `blender-modeling` | `*_greybox.glb` exported; Blender top + eye-level renders |
| 4 | Scale, combat space, traversal in Godot | `level-design` + `godot-environment` | Headless test: spawns grounded, nav paths, every stair/balcony reachable; screenshots |
| 5 | Major architecture modules | `blender-modeling` | Kit renders (turntable angles) + validation report; **owner preview** |
| 6 | Materials and textures | `low-poly-texturing` | Individual PNGs, 3×3 seam sheets, renders with materials; **owner preview** |
| 7 | Props and decoration | `blender-modeling` + `low-poly-texturing` | Prop sheet render; budgets pass; **owner preview** |
| 8 | Lighting and atmosphere | `godot-environment` | In-game screenshots at gameplay camera, day/interior angles |
| 9 | Export and integrate | `godot-environment` (+ `godot-export`) | Map registered; touched suites pass |
| 10 | In-game test | `godot-environment` | Map test + full suites + online test (per CLAUDE.md) |
| 11 | Screenshot review and refine | this | Compare against concept + art direction checklist below; list fixes; loop to the stage that owns them |

Rules:
- Inspect after every stage (render or screenshot, then look at it) before starting the next. Don't continue past a failed exit check.
- Stop at **owner gates** and show the previews; don't integrate unapproved art.
- Concept art guides composition, proportions, palette. Never trace it, project it or use it as a texture.
- Live Blender (MCP) is for building and looking; whatever ends up in the game must rebuild from `tools/blender/<map>/` scripts or a committed `.blend` (Blender Workflow §1a).
- Don't touch gameplay systems or other maps' assets unless the stage needs it. Never overwrite existing assets: new files or the owner's OK.

## Review checklist (stage 11, and at every owner gate)
- [ ] Silhouettes angular and layered (base / body / cap), not stacked boxes
- [ ] Bevels where light catches, none elsewhere; no smooth/rounded forms
- [ ] Palette matches the theme sheet; floor calm; elemental VFX colours still pop
- [ ] Interior and exterior share pillar, roof and railing families
- [ ] Greyscale screenshot reads floor / cover / walls / out-of-bounds
- [ ] Fighters at gameplay distance look like they belong (toon shading + outlines on both)
- [ ] Budgets and validation pass; no Godot-primitive visible geometry

## Finish
Update the map brief (stage status), [[Maps]] / Asset Inventory when assets land, and write a session log (`document` skill). Rebuild the exe after a change batch (Owner Preferences).
