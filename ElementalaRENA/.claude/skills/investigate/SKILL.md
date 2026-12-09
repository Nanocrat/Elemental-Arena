---
name: investigate
description: Understand an Elemental Arena system or answer a technical question without changing code. Use when asked how something works, why it behaves a certain way, or what a change would involve.
argument-hint: "[system or question]"
---

# Investigate (read-only)

Goal: an accurate, sourced answer. **Do not edit any files.**

1. **Docs first, selectively.** Read `Documentation/00 - Dashboard/Current State.md`, then only the 1–3 vault notes that cover the topic (find them via `Documentation/00 - Dashboard/Home.md` or Grep over `Documentation/`).
2. **Inspect the real implementation.** Grep for the class/function/signal; Read only the relevant ranges. Code beats docs.
3. **Trace dependencies** that matter: callers, signals, resources (`.tres`), scenes, autoloads, online paths (`NetSync`, `Network`).
4. **Check evidence of behaviour**: which test in `scenes/tests/` covers it; run it if the question is "does it work".
5. **Report**:
   - Answer in a few sentences.
   - Key findings with `path:line` references.
   - Risks / architectural implications.
   - Possible approaches (with a recommendation) if a change is implied.
   - Doc/code discrepancies found (suggest `/document`).

For a broad sweep across many files, delegate to the `codebase-researcher` subagent instead of reading everything yourself.
