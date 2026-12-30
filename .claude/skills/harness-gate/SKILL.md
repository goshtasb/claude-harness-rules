---
name: harness-gate
description: The local gate and QA procedure a change must pass before it merges to the development branch. Use before any merge, when writing or running the project's gate script, or when acting as qa-verifier.
---
# Gate and QA procedure ([GATE], [SHA-STAMP])

## The gate is a script, never an agent
The project's gate command (GATE_CMD in PROJECT SETTINGS) runs these steps, in this order, and stops at the first red:
1. Size gate: `.claude/hooks/check-file-growth.sh <base> HEAD`.
2. Structure check: `.claude/hooks/check-structure.sh`.
3. Deletion checklist (deletion batches only): each listed symbol has zero hits.
4. Typecheck, lint, and BOUNDARY_CHECK_CMD ([BOUNDARY-CHECK]).
5. Build.
6. Full test suite (in shards one at a time if the project splits it).
It writes a report whose first line is `GATE: PASS <sha>` or `GATE: FAIL <sha> <step>`, with the sha from
`git rev-parse HEAD`, and one line of counts per step.

## QA (qa-verifier), after GATE: PASS on the same sha
- Input: the problem statement (with its verbatim repro input), the branch, the sha, the gate report path. Never the
  engineer's reasoning.
- At most 10 minutes. Blind spots in the diff only; never re-run what the gate proved.
- Verdict PASS or FAIL, first line names the tested sha; FAIL findings follow [DEFECT-ONLY].
- After a FAIL: fix, re-run the gate, then QA re-checks the fix only. The third FAIL stops the task ([CAPS]).

## Merge
Merge only when the gate report and the QA PASS name the same sha and it is still HEAD; then record the merge in the
task's state.json ([STATE]).
