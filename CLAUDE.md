# claude-harness-rules: project file
The rules load from `.claude/rules/harness/`; this file holds only this repo's settings.

## PROJECT SETTINGS
- BRANCHES: development `main` (local), production none; releases are git tags.
- STORE: none (no business data in this repo).
- PROBE: none (nothing deployed).
- GATE_CMD: `tests/hooks.sh && tests/structure.sh && .claude/hooks/check-structure.sh`
- BOUNDARY_CHECK_CMD: none (no slices).
- STATE_HOME / SCRATCH_DIR: `~/dev/wt-tmp`.
- FEATURES_DIR: none. FILE_NAMES: kebab-case. TEST_LAYOUT: `tests/`. DOC_DIRS: root README only. ADR_DIR: none.

## Repo-only rules
- HARNESS-SOURCE: Files under `.claude/` are the canonical harness; every change ships with a passing GATE_CMD and a version tag.
- HARNESS-AGNOSTIC: No project names, ids, people or product terms in harness files; project specifics belong in each project's own files.
