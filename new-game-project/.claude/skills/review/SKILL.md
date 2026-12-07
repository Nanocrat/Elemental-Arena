---
name: review
description: Technical review of the current Elemental Arena changes - regressions, broken dependencies, conventions, complexity and test coverage, reported by severity. Read-only unless asked to fix.
disable-model-invocation: true
argument-hint: "[optional: commit range or paths]"
---

# Review (read-only)

**Do not modify code unless the owner explicitly asks.**

1. **Collect the changes**: `git status`, `git diff` (and `git diff <range>` if given). The git root is `E:\Godot`; the Godot project is `new-game-project/`.
2. **Understand intent**: related vault notes (`Documentation/00 - Dashboard/Current State.md`, the affected architecture note).
3. **Review each change for**:
   - Correctness and regressions (trace callers, signals, resources, scenes that reference changed code).
   - Online impact (`NetSync`, `Network.route_hit`, host authority) and AI impact (`ai_*` bands, hazards, navigation).
   - Conventions (`Documentation/04 - Technical Reference/Coding Standards.md`), art direction (`ToonStyle`), owner preferences.
   - Unnecessary complexity or duplication.
   - Leftover temp files (`scenes/tests/_*_tmp.tscn`, `scripts/tests/_*_tmp.gd`).
4. **Tests**: which suites cover the change; run them (or ask the `test-runner` subagent) and report results; note missing coverage.
5. **Report by severity** — Critical / Major / Minor / Nit — each with `path:line`, the problem, and a suggested fix. End with test results and an overall verdict.
