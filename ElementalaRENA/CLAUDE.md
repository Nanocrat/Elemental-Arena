# Elemental Arena — Claude instructions

Original Avatar-styled 1v1 elemental arena fighter. Godot 4.4 (Forward+), GDScript. Project root is this folder; the git root is `E:\Godot` (branch `online-foundation`).

## Where knowledge lives
- Obsidian vault: `Documentation/`. Start with `Documentation/00 - Dashboard/Current State.md`, then open **only** the notes the task needs (index: `00 - Dashboard/Home.md`).
- Owner rules: `Documentation/00 - Dashboard/Owner Preferences.md` — notably: commit only when the owner says "commit"; show previews before new art goes in; rebuild the exe when the owner says the game is closed.
- Never read the whole vault or whole directories by default; don't re-read unchanged notes.

## What is authoritative
1. Source code and `project.godot` decide what is implemented.
2. Test runs decide what works.
3. The vault records architecture, intent, decisions and history.
4. Session logs are history, not proof.
If docs and code disagree, inspect the code, report the discrepancy, and fix the doc.

## Working rules
- Inspect the actual implementation (targeted Grep/Read) before changing or describing anything.
- Follow `Documentation/04 - Technical Reference/Coding Standards.md`: static typing, `##` doc comments, data in `.tres`, behaviour in executors; input and AI use the same `CharacterMovement` / `AbilityController` APIs.
- Smallest change that does the job; preserve behaviour; no speculative abstractions.
- New art/visuals must fit the toon art direction (`ToonStyle`).
- All visible 3D art follows `Documentation/04 - Technical Reference/Workflows/Blender Workflow.md`: create in Blender, export GLB, validate in Godot. No new visible geometry from Godot primitives.

## Testing
Godot console: `C:/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64_console.exe` (call it `$GV`; quote it, the path has a space).
- While working and after each phase, run only the affected suites. Run all suites + `bash tools/run_online_test.sh "$GV"` once, at the end of normal or large work; small changes (tuning numbers, text, art-only swaps, narrow fixes) need only the affected suites (list in `Documentation/04 - Technical Reference/Testing Strategy.md`).
- After adding a `class_name` or assets: `"$GV" --headless --path . --import`.
- Never claim something works without a passing test or visible evidence; say what wasn't verified.

## After significant work
Update only the affected vault notes (Current State if status changed, architecture notes, Decision Log for real decisions, Known Bugs / Technical Debt), and add a short session log in `Documentation/08 - Development Logs/` using the template. Skip docs for trivial changes. The `/document` skill describes this.

## Reporting
Lead with what changed and whether it was verified; list files touched; flag anything untested or uncertain. Keep it concise.

## Skills and agents (use them without being asked)
| Task | Skill |
|---|---|
| How/why does X work, what would a change involve (no edits) | `investigate` |
| Build or change a feature, ability, element, arena, UI | `implement` |
| Something broken, failing, flaky | `debug` |
| After significant changes, or docs disagree with code | `document` |
| New map or environment art (staged: concept → greybox → art → in-game) | `environment-art` (routes to `level-design`, `blender-modeling`, `low-poly-texturing`, `godot-environment`) |
| Modelling props, trees, arena pieces in Blender | `blender-modeling` + `lowpoly-style` budgets; heroes: `Documentation/04 - Technical Reference/Workflows/Hero Models.md` |
| Exporting a Blender model to Godot | `godot-export` |
| Reviewing changes before a commit | `/review` (owner runs it) |

Caveats for the third-party skills (`lowpoly-style`, `godot-export`, shared `references/`): use their budgets for props/environment only, **never** to simplify the hero characters; ignore their horror/fog mood (keep our toon look); for materials follow the Blender Workflow note (painted albedo first, `ToonStyle` shades it); their "via MCP" steps can run through live Blender (Blender MCP) when it is connected, otherwise as headless Blender scripts; either way the result must rebuild from a script or a committed `.blend` (Blender Workflow §1a). Details: `Documentation/04 - Technical Reference/Claude Skills.md`.

Subagents in `.claude/agents/`: `codebase-researcher` (read-only sweeps), `test-runner` (runs suites, reports). Use them only for genuinely independent work.
