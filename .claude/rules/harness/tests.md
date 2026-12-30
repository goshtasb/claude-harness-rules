---
paths:
  - "**/*.test.*"
  - "**/*.spec.*"
  - "**/test_*.py"
  - "**/*_test.go"
  - "tests/**"
  - "test/**"
---
# Tests (loads when a test file is read or edited)
- UNIT-CORE: Unit tests cover the functional core (pure logic) without mocks.
- INTEGRATION-SHELL: Integration tests cover the imperative shell (routes, data flow, I/O).
- BEHAVIOUR-NOT-IMPL: Tests assert behaviour a caller can observe, never implementation details.
- ONE-CLUSTER: One test file holds one behaviour cluster.
- TEST-PLACEMENT: Tests sit where TEST_LAYOUT in PROJECT SETTINGS says; new tests follow the existing layout of their folder.
- NEVER-WEAKEN: Never re-pin, weaken or skip a test the work order does not name; report it and stop.
- Bug-fix repro tests: [REPRO].
