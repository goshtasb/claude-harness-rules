---
paths:
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.js"
  - "**/*.jsx"
  - "**/*.mjs"
  - "**/*.cjs"
  - "**/*.py"
  - "**/*.go"
  - "**/*.rb"
  - "**/*.java"
  - "**/*.kt"
  - "**/*.swift"
  - "**/*.rs"
---
# Architecture (loads when a source file is read or edited)

## Vertical slices
- SLICES: Code is organised by feature, not by technical layer: each feature is a self-contained slice under FEATURES_DIR (PROJECT SETTINGS) that owns its logic, data access, routes and types.
- SLICE-README: Every slice has a README.md (sections in the docs rules).
- Why: teams work in parallel with few conflicts; changes do not cascade; deleting a feature means deleting one folder; everything about a feature is in one place.

## Boundaries
- PUBLIC-API: Each slice exposes one public entry file (e.g. `index.ts`, `__init__.py`) that exports only what other slices may use; internals are never exported.
- NO-DEEP-IMPORTS: A slice never imports another slice's internal files, only its public entry.
- DEPENDENCY-DIRECTION: Slices depend inward on shared code; shared code never imports a slice. Slice-to-slice calls go only through the target's public entry or a shared event/state layer.
- SHARED-HOME: Infrastructure (HTTP clients, auth wrappers, logging, design primitives) lives in one shared directory, never inside a slice.
- PROMOTE-AT-THREE: Code starts inside a slice and moves to shared only when a third slice needs it; premature abstraction creates coupling, not reuse.

```ts
// BAD: deep import into another slice's internals
import { sendReminder } from '../notifications/services/reminder-sender';
// GOOD: through the slice's public entry
import { sendReminder } from '../notifications';
```

## Enforcement
- BOUNDARY-CHECK: Boundaries are checked mechanically by BOUNDARY_CHECK_CMD as a step of the local gate (harness-gate skill), never by review; CI (PROJECT SETTINGS) may run the same gate.
- BOUNDARY-DEBT: Existing violations are listed once by the check; the count may only go down.
