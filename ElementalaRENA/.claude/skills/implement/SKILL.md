---
name: implement
description: Implement a new Elemental Arena feature or change an existing system end to end - plan, smallest change, tests, docs. Use for feature work, tuning changes and new content (abilities, elements, arenas, UI).
argument-hint: "[feature or change]"
---

# Implement

**Size it first**, and say which size you picked. If it grows, move up a size.

| Size | Examples | Steps |
|---|---|---|
| Small | damage, cooldown, text, an art-only swap | Edit, run the affected suites, rebuild, report. Update a note only if it states the old value |
| Normal | a new or reworked ability, a UI screen | All steps below |
| Large | a new fighter, map or mode; several systems | All steps below, split into phases. Get a playable version to the owner before polishing |

1. **Pin down the behaviour.** Restate what should happen; ask only if a real ambiguity changes the design. If the owner has already approved a design, don't write a separate design or plan document.
2. **Read only what you need**: the matching architecture/workflow note (e.g. `04 - Technical Reference/Workflows/Add an Ability.md`), and `Owner Preferences.md` for visual/UI work.
3. **Inspect the code you will touch and its callers**: Grep first, then Read the relevant ranges. Reuse existing patterns (definitions + executors, `ToonStyle`, `ArenaBuilder`, `UiKit`).
4. **Plan briefly**: files to change, risks (online sync, AI, animation states, HUD/menu text), suites affected.
5. **Make the smallest appropriate change.** Preserve existing behaviour; static typing; `##` docs; no speculative abstractions; new art goes through `ToonStyle`; show previews of new art before integrating it.
6. **Test** (suite list: `04 - Technical Reference/Testing Strategy.md`). Add or extend a test for new behaviour. Visual changes → screenshots (`Workflows/Preview Screenshots.md`). Effects: capture before and after with `--mode=clash` (`Workflows/Painted VFX.md`), and keep the loudness order there.
   - At most two Godot runs at a time, low graphics for captures: the owner uses the computer meanwhile.
   - While building, and after each phase: only the affected suites, with filtered output.
   - Once, after the last phase of normal/large work: all suites + the online test. Until then, say the full run is pending.
   - After a fix: re-run what failed and what the fix touches, not everything.
7. **Document** (normal/large): follow `/document` for the affected notes; one short session log per piece of work, not per phase.
8. **Rebuild the exe** once per finished batch, after its tests pass: `bash tools/build_windows.sh` (it replaces `build/ElementalArena/`, so the game must be closed).
9. **Report**: what changed, test results, anything unverified. Do not commit unless the owner says "commit".
