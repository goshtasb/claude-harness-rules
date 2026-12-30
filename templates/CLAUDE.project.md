# <project name>: project file (keep under 40 lines; the structure check enforces it)
Rules load from `.claude/rules/harness/` (shared, do not edit) and .claude/rules/project/ (yours, create it when needed).
Never restate a harness rule here: give its setting a value, or cite it as [ID].

## PROJECT SETTINGS
- BRANCHES: development `<dev>`, production `<main>` (deploys from it).
- ENVIRONMENTS: DEV `<id or URL>`; PROD `<id or URL>` (also PROD_MARKERS in `.claude/harness.env`).
- STORE: <the one store of business constants>; CONSTANTS: <kinds of constant never written in code, or none>;
  GUARDS: <safety checks that wrap the final output, or none>.
- CRITICAL_AREAS: <decisions that need the architect, or none>; RISKY_AREAS: <changes that need design review, or none>;
  CRITICAL_OUTPUT: <output only the operator may move, or none>; EDGE_INPUTS: <input shapes reviewers try, or none>.
- PRIORITY_CORRECTNESS: <correctness ranked just below a defect a user sees, or none>; MODELS: <role: model, or inherit>.
- PROBE: <the deployed check a live-path fix needs, and who approves its cost>.
- GATE_CMD: `<local gate script>`; BOUNDARY_CHECK_CMD: `<command or none>`; CI: <where GATE_CMD also runs, or none>.
- STATE_HOME: `<folder for state.json per task>`; SCRATCH_DIR: `<temp folder outside the repo>`.
- FEATURES_DIR: `<src/features>`; FILE_NAMES: <kebab-case | camelCase | snake_case>; TEST_LAYOUT: <adjacent | tests/>.
- DOC_DIRS: <folders for cross-cutting docs>; ADR_DIR: `<docs/adrs>`.
- PARKING_LOT: <one file or tracker where new findings go as one line each>.
- AUDIENCES: <who uses the product>; TRIAGE_GATE: <optional project triage rule or none>.

## Project-only rules
<!-- Only rules no harness file covers. Path-specific ones go in .claude/rules/project/<topic>.md with paths: -->

## COMMANDS
<install, dev, build, gate>
