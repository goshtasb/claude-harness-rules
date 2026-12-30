---
paths:
  - "**/*.md"
  - "docs/**"
---
# Documentation (loads when a markdown file is read or edited)

## Size and placement
- SPLIT-DOCS: Near the size limit, split a document into focused sub-documents linked from a parent index; an over-limit document may stay if cohesive but never grows.
- CO-LOCATE: Documentation about a module lives next to that module; cross-cutting documents live in the folders DOC_DIRS (PROJECT SETTINGS) names.
- Why: short, focused docs get read, have one owner and stay accurate; stale docs are worse than none.

## Slice README
- README-SECTIONS: A slice README has: Overview (one paragraph: what and why), Usage (the public API with an import example), Key Components, Dependencies, Related ADRs.
- SECTION-SPLIT: A README section over 50 lines becomes its own linked sub-document.
- ARCHITECTURE-DOC: A slice may add ARCHITECTURE.md for decisions specific to it.

## ADRs
- ADR-WHEN: Write an ADR to choose a framework or major dependency, define a new pattern or boundary, make a decision that is hard to reverse, or settle a technical disagreement.
- ADR-PLACE: ADRs live in ADR_DIR (PROJECT SETTINGS), numbered sequentially with unique numbers (ADR-001, ADR-002), listed in that folder's index.
- ADR-TEMPLATE: Sections: Status (Accepted / Superseded by ADR-NNN / Deprecated), Context, Decision, Consequences, Alternatives Considered.
- ADR-IMMUTABLE: An accepted ADR's body is never rewritten. Allowed edits: its Status line, and appended "Amendment An" sections; a changed decision is a new ADR that supersedes it.

## Comments and upkeep
- WHY-COMMENTS: Comments explain why, never what; self-explanatory code gets none.
- NO-MARKERS: No TODO or HACK markers in code; pending work is one parking-lot line [WIP].
- DOCS-IN-PR: A PR that changes a slice updates its README in the same PR.
- STALE-DOCS: A document found wrong is fixed or deleted, never left to mislead.
