# Claude Code harness rules

A shared, project-agnostic rule set for Claude Code and its subagents: factual reporting, tested fixes, one source
of truth, small files, local gates and hard stops before production. It is split into small one-topic files
so the agent only carries what the current task needs, and every rule a machine can check is enforced by a hook.

## How it is built
Each kind of rule rides the Claude Code mechanism that fits it. Files sit at the same paths in this repo as in a
project, so this repo enforces its own rules.

| Kind of rule | Where | When Claude sees it |
|---|---|---|
| Laws, evidence, workflow, environments | `.claude/rules/harness/` (no `paths:`) | Every session (budget: 85 lines) |
| Code, architecture, tests, docs standards | `.claude/rules/harness/` (with `paths:`) | When it reads or edits a matching file |
| Gate, autonomous-run, coordinator procedures | `.claude/skills/harness-*/` | When invoked |
| Role behaviour (8 roles) | `.claude/agents/` | When that agent is spawned |
| Push/merge/PROD/staging/stash/size rules | `.claude/hooks/`, `.githooks/` | Enforced on every command, edit, stop and commit |
| Project values (branches, environments, commands) | the project's `CLAUDE.md` (40 lines max) | Every session |

Rules carry IDs (`- ONE-HOME: ...`); every other file cites them as `[ONE-HOME]` instead of repeating them.
`.claude/hooks/check-structure.sh` proves the layout holds: the always-loaded budget, front matter, no rule line
in two files, every pointer resolves, harness files unedited (lock), no legacy pointers, hooks wired.

## Install in a project
```bash
git clone <this repo> ~/dev/claude-harness-rules
~/dev/claude-harness-rules/install.sh /path/to/project            # first time
~/dev/claude-harness-rules/install.sh --update /path/to/project   # later versions
```
Then in the project: fill in PROJECT SETTINGS in `CLAUDE.md` (from `templates/CLAUDE.project.md`), edit
`.claude/harness.env` (from `templates/harness.env.example`), run `.claude/hooks/check-structure.sh`, and commit
the result as one PR. Each teammate runs `git config core.hooksPath .githooks` once per clone.

The installer copies the harness-owned files and pins them in `.claude/harness.lock`. It never overwrites the
project's `CLAUDE.md`, `.claude/harness.env`, `.claude/rules/project/` or an existing `core.hooksPath`; in
`.claude/settings.json` it replaces only the entries that run harness hooks. Project-only rules go in `.claude/rules/project/<topic>.md`.
Requires Claude Code 2.1.295 or later (`onFailure: "block"` on the guard), `bash`, `git`, `jq`, `perl` and `shasum`;
`gh` only for the merge guard. Also turn on branch protection with required review for the production branch on
your git host: it is the one control nobody can bypass locally.

## Running a session as coordinator
Start the top-level session that dispatches the role agents with `/harness-coordinator`. The skill is user-only
(`disable-model-invocation`), because dispatching has side effects, so Claude never loads it by itself; a project
command may instead tell Claude to Read `.claude/skills/harness-coordinator/SKILL.md`.

## Changing a rule
Change it here, in the one file that holds it, run the gate (`tests/hooks.sh`, `tests/structure.sh`,
`.claude/hooks/check-structure.sh`), tag a version, then run `install.sh --update` in each project. Editing a
harness file inside a project fails the lock check by design.

## Approving a release or a PROD write
The agent cannot approve these itself. A merge into the production branch, a push spelled
`HARNESS_PROTECTED_PUSH=yes git push ...`, and any write-shaped command naming a PROD identifier make Claude Code
show **you** a permission prompt (a PreToolUse hook `"ask"` decision). In a headless `-p` run nobody can answer it, so
the call is denied. `.githooks/pre-push` checks the real destination ref, so a push to the production branch without
that prefix is refused however it is spelled, for people and agents alike.

## Known limits
- A PROD write through a tool that never names a PROD identifier on the command line is not caught.
- Hooks only see Claude's Bash and PowerShell tools and git itself; a person can still bypass git hooks with `--no-verify`.
  Server-side branch protection is the only control nobody can skip.
- Shell edits (`sed -i`, scripts) skip the edit-time size hook and do not load path-scoped rules; the pre-commit
  hook and the gate catch size, unless someone commits with `--no-verify`.
- Subagents get the always-loaded rules at start and path-scoped rules when they touch matching files (Claude Code
  subagent docs, "What loads at startup"). Reviewers still Read the standards first, because they may rule before
  touching any source file.
- Open, not built yet: no hook limits what read-only roles run in Bash; no permission deny rules for secrets
  files (NO-SECRETS is prose); no measurement that the rules improve results.
- The duplicate check catches copied lines (8+ words), not paraphrases.
- Judgement rules (root cause, factual reporting, caps, decision rights) are followed by the agent, not enforced.
