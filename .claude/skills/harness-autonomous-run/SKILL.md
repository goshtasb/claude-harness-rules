---
name: harness-autonomous-run
description: Resume-and-checkpoint protocol for any long or autonomous agent run (an engineer build, a headless job, a session resumed after compaction). Use at the start of such a run and before any risky command in it.
---
# Autonomous run protocol (resume, never redo; [MILESTONE-PROOF], [TIMESTAMP-TRUTH])

## Start
1. Read the task's state.json ([STATE]) and the run log named in the brief. Name the last milestone and the sha it
   stands on.
2. Compare with the tree: `git rev-parse HEAD` and `git status --short`. If HEAD differs from the milestone's sha,
   that milestone is history, not a fact about this tree.
3. Continue at the next step. Never redo a milestone whose inputs are unchanged.

## What re-arms
- Any state change (a commit, checkout, merge, rebase, generated-file refresh) re-arms every gate that reads the tree:
  typecheck, suite, size, the live probe, and the [SEARCH-ALL] search before any "I did not find".
- A checkout or merge counts as modifying the files its diff names: re-read those before relying on them.
- The no-redo rule governs continuity only; it never skips a verification gate.

## During the run
- Edit with hunks. Write a whole file only when it is new, or when a rewrite is needed and the reason is one line
  in the log.
- Before any risky command (deleting files, migrations, force operations, long jobs, anything paid), append a line
  to the run log: `[CHECKPOINT: Step X of Y - <intent>]`.
- After each step, append the state delta (what changed, the number or sha proving it).
- On a failure: record the error verbatim, fix the isolated cause, resume from the last checkpoint. Never restart
  from the beginning, and never re-run passing steps "to be sure".

## Finish
Write the report to the path in the brief, then `ls -lh` it ([REPORT-GATE]).
