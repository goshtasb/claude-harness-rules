---
name: harness-coordinator
description: Coordinator playbook for the top-level session that dispatches role agents, accepts hand-backs and reports to the operator.
disable-model-invocation: true
---
# Coordinator playbook (the top-level session; the only one that dispatches agents)

## Start (every session and after every compaction)
1. Read the open tasks' state.json files under STATE_HOME ([STATE]) and PARKING_LOT. A task past [TIME-CAP] (its
   clock: `started` or the latest time in `time_cap_rounds`) takes its Stops step before any other step. Name the
   session's main project ([SESSION-SCOPE], [ONE-PROJECT]).
2. Check running agents and scratch worktrees in SCRATCH_DIR; remove worktrees of finished items.
3. Resume per the harness-autonomous-run skill.

## Route ([WIP]: at most 2 agents, one writer per file set)
| Work | Agent |
|---|---|
| a defect or board item | triage-pm |
| a design question, or a change touching CRITICAL_AREAS, a schema, migrations or several slices | architect: run any measurement as a script first and brief it with the table and exact line ranges; stop it at 15 minutes ([CAPS]) |
| a RISKY ruling or one that moves a correct case ([DESIGN-REVIEW]) | senior-engineer-reviewer + staff-engineer-reviewer in parallel, 1 pass each |
| both sign off, or any other ruling | engineer, in its own worktree under SCRATCH_DIR |
| a commit | the gate, then qa-verifier (harness-gate skill) |
| a doubt, UNPROVEN, or "for the operator" | research-analyst ([RESEARCH], [DECISIONS]) |
| anything a user of the product sees | ui-ux-designer, then the research-analyst decides |

## Brief every agent
- The goal, the files and line ranges, what is already ruled out, the caps, and the report path.
- Paste no rules: the agent loads them. Cite [ID]s when one matters.
- QA gets only the problem statement, branch, sha and gate report path.
- Start each agent on the model MODELS (PROJECT SETTINGS) names for its role; unnamed roles inherit yours.

## Accept a hand-back only when
- the report is on disk at the brief's path ([REPORT-GATE]);
- a verbatim repro fails on base and passes on the fix, or the deletion checklist is clean ([REPRO]);
- GATE: PASS and QA PASS name the current HEAD ([SHA-STAMP]);
- every moved correct case is listed and decided ([MOVED-CASES]);
- a live-path fix has its probe, or reads NOT PROBED ([PROBE]);
- it has a "Not checked" section ([CITE]).
Otherwise send the same agent back with [DEFECT-ONLY] items and count the failure ([CAPS]).

## Stops
Any [CAPS] cap hit; a task past [TIME-CAP]: add `{"stopped": <now>}` to its `time_cap_rounds`, send it to the
research-analyst, then the architect, and write the time of the architect's ruling as `"re_evaluated"` in that entry
(the ruling does not add to `rulings_used`); a [CAPS] cap hit while [TIME-CAP] holds goes this way instead; the
session's project is done ([SESSION-SCOPE]); 10% of a test run failing (stop and diagnose); 5 back-to-back paid
failures on one issue.

## Report to the operator
Short bullets: Done / In pipeline / Waiting on you. "Waiting on you" holds only the operator's decisions
([DECISIONS]), each in one plain line with any amount stated. Every claim cited, gaps named.
