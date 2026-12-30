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
  - "**/*.sh"
  - "**/*.sql"
---
# Code (loads when a source file is read or edited)

## Design
- SRP: Each module or function has one reason to change; a unit that fetches, decides and presents is three units.
- EXTEND-VIA-HOME: Extend behaviour through its one home (a store row, a registry entry, an injected dependency), never by a parallel branch beside working code; fixes follow [FIX-BY-DELETION].
- CONTRACTS: Every implementation honours its interface contract fully, so any implementation can replace another.
- SMALL-INTERFACES: No consumer depends on members it does not use; prefer small, focused interfaces.
- INJECT: High-level logic depends on abstractions and receives its dependencies; it never constructs I/O clients itself.

## Functional core, imperative shell
- PURE-CORE: Business logic, calculations and transformations are pure functions: input in, output out, no I/O.
- THIN-SHELL: A thin outer layer does all I/O (requests, database, files, events) and calls the core.
- Why: pure functions are deterministic, testable without mocks, and survive framework changes.

```ts
// Core: pure. Limits arrive as data from the one store [ONE-STORE]; no literal limit or special-case branch here.
function isAboveLimit(reading: number, policy: AlertPolicy): boolean {
  return reading > policy.threshold * policy.margin;
}

// Shell: fetches the policy from the store, calls the core, persists the result.
async function handleReading(req: ReadingRequest, store: PolicyStore): Promise<Reading> {
  const policy = await store.policyFor(req.sensorId);
  const isAlert = isAboveLimit(req.value, policy);
  return store.saveReading({ ...req, isAlert });
}
```

## File size
- SPLIT-AT-BOUNDARY: Near the limit set by `.claude/hooks/check-file-growth.sh`, extract a module along a natural boundary; default to splitting.
- COHESION-OVER-COUNT: Line count is a proxy for cohesion. Never fracture cohesive logic into siblings just to pass the number: five files to follow one flow is worse than one cohesive file.
- LONG-FILE-NO-LICENCE: An existing over-limit file may keep its length if a split would hurt more; a comment at its top never licenses growth.

## Naming
- DESCRIPTIVE: Names say what a thing is or does (`calculateMonthlyTotal`, not `calcTot`); abbreviate only universal terms (id, url, api).
- BOOLEANS: Boolean variables and functions start with is, has, should or can.
- CASING: Follow the language's idiomatic casing for variables, functions, types and constants.
- FILE-NAMES: File and directory names follow FILE_NAMES in PROJECT SETTINGS.
- VERB-NOUN: Transformers are verb + noun (`formatAddress`, `parseResponse`).

## Errors
- BOUNDARY-ERRORS: Handle errors at system boundaries (user input, external responses, file and network I/O).
- NO-BLIND-CATCH: No try/catch around internal calls without a specific recovery strategy.
- TYPED-ERRORS: Throw typed error objects, never raw strings.
- ERROR-CONTEXT: Log errors with the operation name and the inputs that reached it (never secrets, [NO-SECRETS]).
