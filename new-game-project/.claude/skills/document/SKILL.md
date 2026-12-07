---
name: document
description: Maintain the Elemental Arena Obsidian vault in Documentation/ - update notes affected by code changes, record decisions, bugs and debt, write session logs, and check links. Use after significant changes or when docs and code disagree.
argument-hint: "[what changed]"
---

# Document

1. **Find what changed**: `git status` / `git diff` (git root is `E:\Godot`) or the task just completed.
2. **Inspect the implementation** behind each change — document only what the code actually does.
3. **Update only affected notes**, with small edits (don't rewrite whole notes):
   - `00 - Dashboard/Current State.md` if status, open work or verification changed (keep it short).
   - The relevant `02 - Architecture/`, `03 - Gameplay Systems/` or `04 - Technical Reference/` note.
   - `05 - Decisions/Decision Log.md` for real decisions only (reason or "_not recorded_"; never invent history).
   - `06 - Issues and Technical Debt/` for unresolved bugs/debt, with evidence.
   - `00 - Dashboard/Roadmap.md` if plans changed.
4. **Status words**: Verified working (only with a passing test/evidence), Implemented but not verified, Partial, Planned, Broken, Deprecated, Unknown.
5. **Session log** for significant work: copy `09 - Templates/Session Log Template.md` to `08 - Development Logs/Session - YYYY-MM-DD - Topic.md`; keep it short.
6. **Check links**: every `[[Note]]` must match an existing note name; file paths mentioned must exist.
7. Skip documentation for trivial changes.
