---
name: implement
description: Implement a new Elemental Arena feature or change an existing system end to end - plan, smallest change, tests, docs. Use for feature work, tuning changes and new content (abilities, elements, arenas, UI).
argument-hint: "[feature or change]"
---

# Implement

1. **Pin down the behaviour.** Restate what should happen; ask only if a real ambiguity changes the design.
2. **Read the relevant docs**: `Documentation/00 - Dashboard/Current State.md` and the matching architecture/workflow note (e.g. `04 - Technical Reference/Workflows/Add an Ability.md`, `Add an Arena.md`). Check `Owner Preferences.md` for visual/UI work.
3. **Inspect existing code** you will touch and its callers; reuse existing patterns (definitions + executors, `ToonStyle`, `ArenaBuilder`, `UiKit`).
4. **Plan briefly**: files to change, risks (online sync, AI, animation states), tests to run or add.
5. **Make the smallest appropriate change.** Preserve existing behaviour; static typing; `##` docs; no speculative abstractions; new art goes through `ToonStyle`; show previews of new art before integrating it.
6. **Verify**: run the relevant suites, then all suites + online test before calling it done (`04 - Technical Reference/Testing Strategy.md`). Add or extend a test for new behaviour. Visual changes → screenshots (`Workflows/Preview Screenshots.md`).
7. **Document**: follow the `/document` steps for affected notes; add a session log for significant work.
8. **Report**: what changed, files, test results, anything unverified. Do not commit unless the owner says "commit".
