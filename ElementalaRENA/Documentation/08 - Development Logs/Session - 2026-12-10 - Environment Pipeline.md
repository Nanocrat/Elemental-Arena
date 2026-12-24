# Session - 2026-12-10 - Environment Pipeline

## Objective
Owner brief: expand beyond 1v1 (FFA, 2v2, 3v3), which needs bigger maps. Research dojo-style arena references and set up a repeatable environment production pipeline. Don't build the Grand Dojo yet.

## Investigation
- Godot 4.4, Forward+. Existing pipeline: [[Blender Workflow]] (D12/D13), `painted_textures.py`, castle kit, `lowpoly-style`/`godot-export` skills.
- Blender 5.3.1 at `E:/SteamLibrary/...`. The live MCP (`mcp__Blender__*`) is connected; add-ons present: `bl_ext.lab_blender_org.mcp`, `bl_ext.user_default.blendrelay_mcp`, `blender_mcp`.
- MCP test: inspected the scene, built a beveled 8-sided pillar with bmesh (60 tris), assigned a material, rendered a still via a temporary camera, removed everything. All worked. The owner's open scene was left untouched.
- Metrics from `character_movement.gd`: sprint 10 m/s, jump ~2.2 m, double jump ~3.9 m, capsule 0.42 × 1.8.
- Web research on multiplayer arena layout and stylised temple kits (sources in [[Grand Dojo]]).

## Changes Made
- [[Environment Art Direction]]: the central look standard + Grand Dojo theme sheet.
- [[Grand Dojo]]: brief with references, metrics, draft layout, open questions.
- Skills `environment-art`, `level-design`, `blender-modeling`, `low-poly-texturing`, `godot-environment` in `.claude/skills/`.
- Folders with READMEs: `tools/blender/grand_dojo/`, `tools/blender/source/grand_dojo/`, `assets/environments/grand_dojo/`, `assets/materials/textures/grand_dojo/`. Concept art copied to `references/concept_art/Grand Dojo/`.
- CLAUDE.md routing, [[Claude Skills]], [[Art Direction]], [[Blender Workflow]], [[Maps]], [[Decision Log]] (D26), [[Current State]].

## Files Modified
See above; no code or game assets changed.

## Tests Performed
MCP round-trip (above); `--import` for the new concept files. No suites run (no code changed).

## Results
The pipeline is ready. The skills register in Claude Code.

## Unresolved Issues
- BlendRelay add-on is installed, but the session's connected MCP is the official Blender one; BlendRelay itself was not exercised (its docs could not be found online).
- The brief asked for `.agents/skills/` (Codex); used `.claude/skills/`.

## Recommended Next Steps
Owner answers to the [[Grand Dojo]] open questions → greybox (stage 3). FFA/team mode rules and spawn handling in `ArenaMatch`/`OnlineDuel` are a separate piece of work.

## Part 2: Grand Dojo greybox (same day)
Owner answers: courtyard playable; balcony gaps; breakable/interactive hazards; 1v1 on the central hall; Claude's call on the rest (greybox first, modes later).
- `tools/blender/grand_dojo/greybox.py` → `dojo_greybox.glb` + Blender renders (`build/grand_dojo/greybox/`).
- `scripts/arena/grand_dojo/dojo_builder.gd` (`DojoBuilder`, `PlayArea` CENTRAL/FULL, markers), `scenes/arenas/dojo_environment.tscn`, `duel_dojo.tscn`; registered as map 4 in `MatchSettings` and `OnlineDuel`; card preview `assets/ui/maps/map_4.png`.
- `scripts/tests/dojo_test.gd` + scene (72 checks, stable over 3 runs). First run showed the path queries were made a frame before the baked mesh reached the navigation map; the test now waits for the map iteration to change.
- In-game screenshots: `build/grand_dojo/ingame/`. Not hand-played. Hazard behaviour, FFA/team spawning, roof and lighting are not done.
- Full run: all 20 suites + online test pass; exe rebuilt.

## Part 3: BlendRelay (same day)
- Owner asked to switch live Blender work to BlendRelay ([shefq/blendrelay-mcp](https://github.com/shefq/blendrelay-mcp)). Read the README and the MCP server/runtime source first (local runtime + Blender bridge; asset tools download from Poly Haven/Poly Pizza, not used).
- Registered in Claude Code: `uvx blendrelay-mcp==1.0.0 mcp` (local scope, matches the installed add-on).
- Verified over stdio: 24 tools; `blendrelay_blender_sessions` sees the open Blender; `get_scene_info` reads it; `blendrelay_register_source` registered `grand_dojo_interior.webp` after restarting the runtime from `E:\Godot` (it had been started with `C:\WINDOWS\system32` as its allowed reference root) and reconnecting the add-on with `bpy.ops.blendrelay.refresh()`.
- Greybox v1 backed up to `tools/blender/source/grand_dojo/backup_greybox_v1/` (script, GLB, `.blend`, renders, `.gdignore`).
- `mcp__blendrelay__*` tools load in the next Claude Code session; not yet used by Claude directly in a session.
