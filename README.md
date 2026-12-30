# Claude Code harness rules

A project-agnostic rule set for running Claude Code (and its subagents) on real codebases:
factual reporting, tested fixes, one source of truth, small files, local gates, and hard stops
before production. The rules are in [`CLAUDE.md`](CLAUDE.md); the hooks enforce the ones a machine can check.

## What is in here
| Path | What it is |
|---|---|
| `CLAUDE.md` | The rules. Copy into a project and fill in **PROJECT SETTINGS**. |
| `docs/roles.md` | The roles the rules name (operator, research analyst, architect, engineer, QA, reviewers) and the flow of one item. |
| `hooks/guard-bash.sh` | Blocks pushes/merges to the production branch, writes that name a PROD identifier, `git add -A`/`.`, `git commit -a`, `git stash`. Date-bound approval tokens let a command through once you approve it. |
| `hooks/check-file-growth.sh` | Size gate: a file over 200 lines (config 100) may not grow. Works on staged files, a branch range, or one file. |
| `hooks/check-file-length.sh` | Runs the size gate after every Claude `Write`/`Edit`. |
| `hooks/stop-check.sh` | Claude cannot end a turn while a fast check (e.g. typecheck) fails. |
| `githooks/pre-commit` | Size gate (and an optional fast lint) at commit time, for edits made outside Claude. |
| `templates/` | `settings.json` (hook wiring), `harness.env.example` (per-project config), `state.json` (task state on disk). |
| `install.sh` | Copies all of the above into a project. |

## Install in a project
```bash
git clone <this repo> ~/dev/claude-harness-rules
~/dev/claude-harness-rules/install.sh /path/to/your/project
```
Then, in the project:
1. Fill in **PROJECT SETTINGS** at the top of `CLAUDE.md`.
2. Edit `.claude/harness.env`: production branch, PROD identifiers, the fast stop check.
3. Commit `CLAUDE.md`, `.claude/settings.json`, `.claude/hooks/`, `.githooks/` so teammates get them.
   Decide per project whether `.claude/harness.env` is committed (it must hold identifiers only, never secrets).
4. Each teammate runs `git config core.hooksPath .githooks` once per clone.

`install.sh` never overwrites an existing `CLAUDE.md`, `settings.json` or `harness.env`; it tells you to merge by hand.
Requires `bash`, `jq`, `perl`, `git`; `gh` only for the merge guard.

### Use it everywhere instead
Put a line `@~/dev/claude-harness-rules/CLAUDE.md` in `~/.claude/CLAUDE.md` to load the rules in every
project on your machine. Hooks still need installing per project (or in `~/.claude/settings.json`).

## Approving a blocked action
When you approve a production push/merge or a PROD write in writing, the command must carry today's token:
`MAIN_APPROVED_YYYY_MM_DD` or `PROD_APPROVED_YYYY_MM_DD` (e.g. as a trailing comment `# PROD_APPROVED_2027_01_05`).
The token expires at midnight.

## Known limits (stated, not hidden)
- The guard reads command text. A quoted ref (`git push origin "main"`) slips the push check; a write to PROD
  through a tool that does not name a PROD identifier on the command line is not caught.
- Shell edits (sed, scripts) skip the edit-time size hook; the pre-commit hook and a branch-range run catch them
  unless someone commits with `--no-verify`.
- Rules that need judgement (root cause only, factual reporting, caps, decision rights) are enforced by the
  agent following `CLAUDE.md` and by review, not by a hook.
- The hooks were adapted from one production project; the generalized versions here are tested by
  `tests/run.sh`, not yet run in a second real project.

## Customizing
Change rules in `CLAUDE.md` through a PR so the team sees the diff. Keep each rule in ONE place: role or agent
files point to `CLAUDE.md`, never copy it.
