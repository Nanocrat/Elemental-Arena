---
name: debug
description: Find and fix a bug in Elemental Arena - reproduce, trace the root cause, make a targeted fix, verify and check for regressions. Use when something is broken, failing, flaky or behaving wrongly.
argument-hint: "[symptom]"
---

# Debug

1. **Understand and reproduce.** Get the exact symptom. Reproduce with a test scene, an existing suite, or a small temp scene (`scenes/tests/_<name>_tmp.tscn`, deleted afterwards). If it can't be reproduced, say so and gather evidence (logs, prints) before changing code.
2. **Check history**: `Documentation/06 - Issues and Technical Debt/Known Bugs.md`, recent logs in `08 - Development Logs/`, and `git log -- <file>` for earlier attempts.
3. **Trace the cause** in the real code (Grep, targeted Read, temporary prints). Form one hypothesis at a time and confirm it with evidence. No speculative "might help" edits.
4. **Fix narrowly** at the root cause; keep behaviour elsewhere unchanged.
5. **Verify**: the repro now passes; run the affected suites (`04 - Technical Reference/Testing Strategy.md`). Run all suites + the online test once, at the end, only if the fix touches shared code (movement, damage, abilities, networking). Rebuild the exe when done (`bash tools/build_windows.sh`, game closed). Remove temporary prints and temp scenes.
6. **Document**: update `Known Bugs.md` (remove only if the fix is verified; otherwise record findings), note any debt found, add a short session log if significant.
7. **Report**: root cause, fix, evidence, residual risk.
