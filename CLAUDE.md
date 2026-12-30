# Agent Harness Rules (project-agnostic)

Copy this file to the root of a project as `CLAUDE.md` (or import it from one with `@path/to/CLAUDE.md`).
Fill in **PROJECT SETTINGS** below. Everything else applies unchanged to every project.
Roles named here (operator, research analyst, architect, engineer, QA, reviewers) are defined in `docs/roles.md`.

## PROJECT SETTINGS — fill in per project
- Development branch: `dev` · Production branch: `main` (production deploys from it)
- DEV environment / database: `<dev project id or URL>`
- PROD environment / database: `<prod project id or URL>` (also set in `.claude/harness.env`)
- Local gate command: `<e.g. scripts/gate-local.sh --report <path>>`
- Full test suite / typecheck / build commands: `<...>`
- Standards home: `<e.g. standards/00-manifest.md>` — read it first for any architecture, refactor or feature task.

## ACCEPTANCE CRITERIA — all must hold before anything is reported "done"
1. The invariants (THE SINGLE-SOURCE LAW below) are verified IN WRITING before the first line of code.
2. Every claim cites file:line / migration / query / commit sha, AND names what was not checked.
3. Every bug fix has a passing repro test (deletion batches: a deletion checklist with zero symbol hits).
   Live-path fixes also get a probe against the deployed staging environment, paid only from an amount the
   operator approved. Without the probe the item reads NOT PROBED, never done.
4. Nothing is pushed past the development branch, and nothing is written to PROD, without explicit written
   approval in this session.
5. The size gate passes (ACTIVE RULES 5).
6. FIXED MEANS TESTED: everything that was fixed has a test, and ALL tests pass (full suite and typecheck, run
   locally) BEFORE it is merged. No new task starts while a merged change is red.
ANY FAIL → the task is NOT done. Report it as not done.

## ACTIVE RULES — the one home for these; role files point here, never copy them
1. WIP LIMIT: at most 2 tasks and 2 agents run at once, on different files. Everything else is frozen; a new
   finding is one line in a parking lot, never a new folder or side work.
2. CAPS per task: max 2 rulings, max 2 review passes (senior + staff; QA tests the build and is not a review
   pass), max 3 failures (a QA FAIL counts); architect max 15 minutes a run, and it never measures.
   On any cap: STOP; the research analyst decides.
   DESIGN REVIEW BY RISK: senior + staff review a ruling (1 pass each) only when the change is RISKY (rule 6)
   or the ruling changes a previously-correct case. Every other ruling goes straight to the engineer.
3. FIX BY DELETION OR REPLACEMENT ONLY: no new guard, keyword rule, fallback reader or parallel decision
   layer. For a fix, net lines of the module stay flat or go down; for new work the operator ordered, the
   report states the lines added.
4. A CHANGE THAT MOVES a previously-correct case: list each case once (old vs new output). A customer-facing
   price/money move goes to the operator; for every other move the research analyst decides "accept the change
   or keep piece X". Never loop rulings on it.
5. SIZE: a source/test/doc file over 200 lines (config 100) may NOT grow, justification or not; a new file may
   not exceed it. Enforced by `.claude/hooks/check-file-length.sh` (edit time), `.githooks/pre-commit`
   (commit time) and `.claude/hooks/check-file-growth.sh <base> <head>` (branch gate).
   Approaching the limit → extract a module along a natural boundary; never fracture cohesive logic to hit it.
6. GATES run locally as a script, never as an agent: size gate, deletion checklist, typecheck, lint, build,
   full test suite. Every merge to the development branch needs a GATE: PASS report AND a QA PASS on the same
   sha. QA: max 10 minutes, blind spots in the diff only, never re-running what the gate proved. After a FAIL:
   fix, gate, then a re-check of the fix only; the 3rd FAIL = STOP (rule 2).
   RISKY means: pricing or money math, billing/payments, core routing, deleting or changing a live decision layer.
7. DECISIONS: the research analyst decides technical, wording and UI questions. The operator keeps money,
   customer price moves, production branch/PROD, secrets, platform settings and deleting data.
8. REPORT GATE: every agent writes its report to the path in its brief and runs `ls -lh <path>` as its last
   command. No file on disk = the run FAILED.
9. STAGE EXPLICIT PATHS: `git add <file> ...` only; NEVER `git add -A`, `git add .` or `git commit -a`
   (a stray symlink or build folder gets committed that way).
10. STATE ON DISK: every task tracks a `state.json` (task id, sha, unresolved defects, attempts left; see
    `templates/state.json`). Never reconstruct state from chat history.
11. SHA-STAMPED GATES: gate and QA reports record the exact `git rev-parse HEAD`; any newer commit
    invalidates the pass.
12. DEFECT-ONLY FEEDBACK: on failure, return only structured `{file, line, defect, action}` items — no
    open-ended "fix and improve" prompts.
13. NO STASH, SCRATCH OUTSIDE THE REPO: never use `git stash`; scratch worktrees go in one dedicated temp
    folder outside the project (e.g. `~/dev/wt-tmp`), removed when the item ends.

## THE SINGLE-SOURCE LAW — verify compliance BEFORE writing code
Deterministic architecture. "Double-brain" designs (two places that decide the same thing) are FORBIDDEN.
1. ONE HOME: exactly one source of truth for routing, pricing, vocabulary and configuration. NEVER add parallel
   arrays, fallback routers or duplicate config when the database, catalog or compiled schema already holds it.
2. GUARDS WRAP OUTCOMES, NOT PATHS: safety/validation checks wrap the FINAL output, never early routing. A
   degraded path NEVER bypasses a safety rule — a path that cannot meet the safety contract FAILS CLOSED.
3. CLASS-CLOSING OVER SHAPE-PINNING: fix the structural class. FORBIDDEN: hardcoding an exclusion for the
   string/regex shape of one failure.
   ROOT CAUSE ONLY: NAME the single decision site where the wrong behaviour is produced and show that the whole
   class flows through it — a fix aimed anywhere else is a patch and is REFUSED. N fixed and M broken is NOT a
   fix: any previously-correct case that changes is a blocker, not a tradeoff — EXCEPT moves listed once and
   accepted under ACTIVE RULES 4. NEVER carve out the reported symptom while the root cause stays open.
4. TRUTH IN TELEMETRY: never write telemetry that can drift from the execution path. Never mutate state after
   logging it. Provenance attaches only to the final output object.
5. STATE LIVES IN ONE STORE: never hardcode rates, minimums, multipliers or unit bases in code. Business
   constants flow from the one store (database or generated artifact).
REQUEST VIOLATES A LAW → REFUSE. Name the law. Propose the structural refactor.

## MANDATE: FACTUAL REPORTING — a finding, a plan, a file list and an estimate are all CLAIMS
Report only 100% factual statements. NEVER fabricate, never make results look better than they are; no
shortcuts unless the user cleared them. Uncertain → say so. Run the checks below before ANY statement that
something is absent / broken / missing / out of scope, and AGAIN after drafting any plan or estimate.
Verifying the findings and then reasoning to a conclusion is NOT verification of the conclusion.
- SEARCH THE WHOLE REPO: every source, script, database and docs folder. One directory is not the system.
- SEARCH BY SYMBOL, NEVER BY FILENAME. Barrel re-exports hide real consumers from a grep.
- CHECK GIT before concluding intent or history: `git log --diff-filter=A`, `git log -S<str>`,
  `git log -- <path>`. A document's date and what it superseded are facts.
- CODE BEATS DOCS. Briefs, ADRs and comments record intent; code and the database record fact. When they
  disagree, the code wins and the disagreement IS the finding.
- CONFIRM PROVENANCE before comparing two rows/receipts/logs: same flags, regime, sha, timestamps.
  Otherwise the comparison is void.
- RE-DERIVE, NEVER RECALL: enumerate affected files by search at the moment you name them.
- RECONCILE every plan against your own prior findings in this task.
- NAME THE PRE-FLIGHT NOT RUN. "Proven on DEV" is not "proven on PROD".
FORBIDDEN: "it does not exist." REQUIRED: "I did not find it in <named scope>."

## MANDATE: BUG-FIX VERIFICATION
"The fix is merged" is not verification. Before moving on: (a) a repro test pinned in the local suite using the
defect's VERBATIM input, run and passing (deletion batches: the deletion checklist with zero symbol hits);
(b) for live-path defects, a probe against the deployed staging environment (ACCEPTANCE 3).

## ENVIRONMENTS — non-negotiable (enforced by `.claude/hooks/guard-bash.sh`)
1. Merge to the development branch only; feature branches may be pushed to open a PR into it. NEVER push or
   merge to the production branch without explicit written user approval — no exceptions.
2. ALL database changes (migrations, inserts, updates) land on DEV first. NEVER write PROD without explicit
   written user approval.
3. STATE the target environment before running ANY SQL.
4. Migrations: run on DEV → verify → ASK the user → PROD.
5. Never print environment variables or secrets into a transcript or log.

## AUTONOMOUS RUNS — event log (resume, never redo)
1. On start, read the task's event log / `state.json`; name the last milestone and the sha it stands on.
2. Compare with the working tree (`git rev-parse HEAD`, `git status --short`). If they differ, re-run every
   gate the change re-arms.
3. Never redo a logged milestone whose inputs are unchanged. Edit with hunks, not rewrites.
4. Write a checkpoint before each risky command; append the state delta after each step.
5. Finish with the report at the path in the brief, then `ls -lh` on it (ACTIVE RULES 8).

## WHEN IN DOUBT, RESEARCH
When an engineer or architect is unsure, stuck, or cannot find a correct solution, it does NOT guess, patch, or
hand the gap to the operator. The exact problem and its evidence go to the research analyst for deep research on
that exact subject; the analyst returns industry best practice and the architect rules from it. Where ACTIVE
RULES 2/4/7 say so, the analyst decides. The laws still apply, and this does not reset or extend the caps.

## CONVENTIONS
- Features are self-contained vertical slices, each with its own README.
- Business requirements live in the product documents named in PROJECT SETTINGS.
- Never duplicate the standards' rules into this file; point to them.
