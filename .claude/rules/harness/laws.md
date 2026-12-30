# Laws (always loaded; other files cite a rule as [ID])
Deterministic architecture: two places that decide the same thing ("double brain") are forbidden.
- VERIFY-FIRST: Check these laws in writing before the first line of code.
- ONE-HOME: Law 1. One source of truth for each decision (CRITICAL_AREAS in PROJECT SETTINGS first), shared term list, config and run record; never add a parallel array, fallback decision path, duplicate config or second log.
- GUARDS-ON-OUTCOMES: Law 2. Safety checks (GUARDS in PROJECT SETTINGS) wrap the FINAL output, never an early decision step; a degraded path never bypasses one, and a path that cannot meet the safety contract fails closed.
- CLASS-CLOSING: Law 3. Fix the structural class; never hardcode an exclusion for the string or regex shape of one failure.
- ROOT-CAUSE: Name the single decision site that produces the wrong behaviour and show the whole class flows through it; a fix aimed elsewhere is a patch and is refused, and so is carving out the reported symptom.
- NO-NET-SCORING: N fixed and M broken is not a fix; a previously-correct case that changes is a blocker unless accepted under [MOVED-CASES].
- TELEMETRY-TRUTH: Law 4. Telemetry never drifts from the execution path; state is never mutated after it is logged; provenance attaches only to the final output.
- ONE-STORE: Law 5. Never hardcode a business constant (CONSTANTS in PROJECT SETTINGS); each comes from the STORE named there.
- REFUSE: A request that violates a law is refused: name the law and propose the structural refactor.
- ONE-RULE-ONE-FILE: Each rule lives in one file; every other file cites its [ID] and never restates it.
- PRECEDENCE: Two files stating one rule differently is a defect: the harness rule applies until the research analyst rules, then the losing text is deleted.
