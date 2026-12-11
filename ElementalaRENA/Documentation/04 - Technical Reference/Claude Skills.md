# Claude Skills

Reusable procedures Claude loads when a task matches (all in `.claude/skills/`, loaded at session start). Routing table lives in `CLAUDE.md`.

## Project skills (ours)
| Skill | Use for | Edits code? |
|---|---|---|
| `investigate` | understanding a system, answering technical questions | no |
| `implement` | features and content end to end (plan → change → tests → docs) | yes |
| `debug` | reproducing and fixing bugs | yes |
| `document` | keeping this vault current, session logs | docs only |
| `review` | reviewing changes by severity — **manual only** (`/review`) | no |

### Environment pipeline (added 2026-12-10, D26)
One lead skill plus four stage skills. Each points to [[Environment Art Direction]] (the look) and [[Blender Workflow]] (tooling rules) instead of repeating them.
| Skill | Use for |
|---|---|
| `environment-art` | the 11-stage map process, owner preview gates, review checklist; routes to the others |
| `level-design` | metrics from code, multiplayer layout rules, spawns, greybox + traversal tests |
| `blender-modeling` | live MCP / headless modelling, modular grid, naming, validation, capture to scripts or `.blend` |
| `low-poly-texturing` | script-painted PNG tileables, UVs and texel density, material names for the `ToonStyle` swap |
| `godot-environment` | GLB import, `ArenaBuilder` integration, collision, lighting, registration, map tests |

Live Blender work in these skills uses BlendRelay (`mcp__blendrelay__*`, D27).

The owner's brief asked for `.agents/skills/` (a Codex path). Claude Code loads project skills from `.claude/skills/`, so they live there.

## Third-party skills
From `arjun988/blender-skills` (MIT), copied in 2026-12-08: `lowpoly-style`, `godot-export`, shared `references/`. Plain Markdown (no scripts). Read and checked before use.

| Skill | Useful for us | Ignore / override |
|---|---|---|
| `lowpoly-style` | triangle budgets (props 50–500, environment modules 100–800, trees 200–800), no subdivision / micro-bevels, merge coplanar faces, silhouette test at gameplay distance | character budget (500–3,000 tris) — **don't simplify the heroes** ([[Hero Models]]); PS1/horror mood and fog — keep [[Art Direction]] |
| `godot-export` | GLB, +Y up, apply modifiers, `COL_`/`UCX_` collision names, `AN_` clip names, verify-in-Godot checklist | heavy PBR setups — follow [[Blender Workflow]] §4–5 (painted albedo first; `ToonStyle` shades it at load); keep vertex colours on models that still use them |

Both assume Blender MCP. We use live Blender (MCP) when it is connected and headless scripts otherwise; repeatable output always comes from `tools/blender/` scripts or committed `.blend` sources ([[Blender Workflow]] §1a). `references/mcp-*.md` apply only to live sessions.

## Agents
`codebase-researcher` (read-only research) and `test-runner` (runs the suites in [[Testing Strategy]]) in `.claude/agents/`.

Related: [[Add an Arena]], [[Hero Models]], [[Decision Log]].
