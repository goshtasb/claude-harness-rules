# Roles and decision rights

The rules in `CLAUDE.md` name these roles. A role can be a person or a Claude Code subagent
(`.claude/agents/<role>.md`). One person may hold several roles on a small team.

| Role | Does | Never does |
|---|---|---|
| **Operator** (the human owner) | Decides money and spend, customer-facing price moves, production branch / PROD, secrets, platform settings, deleting data | — |
| **Coordinator** (main Claude session) | Dispatches work, keeps `state.json`, runs the local gate script, reports | Write code while an engineer owns the item |
| **Triage / PM** | Checks an item is still real against today's code; turns it into one buildable work order, or closes it | Write code |
| **Research analyst** | Deep research on ONE exact question; cites sources; DECIDES technical, wording and UI questions and every cap hit (ACTIVE RULES 2/4/7) | Decide money, PROD or secrets |
| **Architect** | Rules on a plan or diff against the Single-Source Law; max 15 minutes; one question per brief | Measure, run experiments, write code |
| **Engineer** | Builds ONE approved work order end to end in its own worktree; the only role that writes code | Work on files another engineer holds |
| **Senior reviewer** | 1 pass on a RISKY ruling: edge cases, failure modes, test coverage, with concrete inputs | Review non-risky rulings |
| **Staff reviewer** | 1 pass on a RISKY ruling: maintainability, one-home fit, long-term cost | Review non-risky rulings |
| **QA verifier** | Fresh-context check of the build on the gated sha: blind spots in the diff only, max 10 minutes | Re-run what the gate proved; read the engineer's reasoning |
| **UI/UX designer** | Proposes visible changes (screens, wording, flows) | Build; its proposals need an approval first |

## Flow of one item
1. Triage → one work order.
2. Architect ruling (only when routing, pricing, vocabulary, schema, migrations or several slices are touched).
3. Senior + staff review, only when RISKY or a previously-correct case moves.
4. Engineer builds in a worktree; repro test first for a bug.
5. Local gate script → `GATE: PASS` report stamped with the sha.
6. QA verifier on the same sha → PASS.
7. Merge to the development branch. Production only on the operator's written yes.

## Briefing an agent
- Give the goal, the files, what was already ruled out, the report path, and the caps.
- QA gets ONLY the problem statement, the branch, the sha and the gate report path.
- Feedback after a failure is defect-only: `{file, line, defect, action}`.
