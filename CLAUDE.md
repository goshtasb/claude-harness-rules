# claude-harness-rules: project file
The rules load from `.claude/rules/harness/`; this file holds only this repo's settings.

## PROJECT SETTINGS
- BRANCHES: the development branch is local `main` (unpushed commits); `main` on GitHub is the public release branch on GitHub (PROTECTED_BRANCH=main): every push to it is a release, asked of the user via HARNESS_PROTECTED_PUSH.
- PARKING_LOT: GitHub issues of this repo.
- STORE: none (no business data in this repo).
- PROBE: none (nothing deployed).
- GATE_CMD: `tests/hooks.sh && tests/structure.sh && .claude/hooks/check-structure.sh`
- BOUNDARY_CHECK_CMD: none (no slices).
- STATE_HOME / SCRATCH_DIR: `~/dev/wt-tmp`.
- FEATURES_DIR: none. FILE_NAMES: kebab-case. TEST_LAYOUT: `tests/`. DOC_DIRS: root README only. ADR_DIR: none.

## Repo-only rules
- HARNESS-SOURCE: Files under `.claude/` and `.githooks/` are the canonical harness. Every release (push to `main`) has a passing GATE_CMD and a new tag vX.Y.Z on its head commit; projects install tags only.
- HARNESS-AGNOSTIC: No project names, ids, people or product terms in harness files; project specifics belong in each project's own files.
