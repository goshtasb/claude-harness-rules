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
| Push/merge/PROD/staging/stash/size rules, sudo, publish and deploy, secret files (deny rules, commit check), read-only roles (opt-in) | `.claude/hooks/`, `.githooks/`, `.claude/settings.json` | Enforced on every command, edit, stop, settings reload and commit |
| Project values (branches, environments, commands) | the project's `CLAUDE.md` (40 lines max) | Every session |

Rules carry IDs (`- ONE-HOME: ...`); every other file cites them as `[ONE-HOME]` instead of repeating them.
`.claude/hooks/check-structure.sh` proves the layout holds: the always-loaded budget, front matter, no rule line
in two files, every pointer resolves, harness files unedited (lock), no legacy pointers, hooks wired, git hooks on.

## Install in a project
```bash
git clone https://github.com/goshtasb/claude-harness-rules.git ~/dev/claude-harness-rules
git -C ~/dev/claude-harness-rules checkout vX.Y.Z                  # a release tag: the installer refuses anything else
~/dev/claude-harness-rules/install.sh /path/to/project            # first time
~/dev/claude-harness-rules/install.sh --update /path/to/project   # later versions (fetch, check out the new tag first)
```
Then in the project: fill in PROJECT SETTINGS in `CLAUDE.md` (from `templates/CLAUDE.project.md`), edit
`.claude/harness.env` (from `templates/harness.env.example`), run `.claude/hooks/check-structure.sh`, and commit
the result as one PR. PROJECT SETTINGS names what the generic rules point at (CONSTANTS, CRITICAL_AREAS, RISKY_AREAS,
CRITICAL_OUTPUT, EDGE_INPUTS, PRIORITY_CORRECTNESS, MODELS, CI); `none` is a valid value. Each teammate runs `git config core.hooksPath .githooks` once per clone; check S9 fails until
git runs the project's own `.githooks/` files (a hook manager must run those same files).

The installer copies the harness-owned files and pins them in `.claude/harness.lock`. It never overwrites the
project's `CLAUDE.md`, `.claude/harness.env`, `.claude/rules/project/` or an existing `core.hooksPath`; in
`.claude/settings.json` it replaces only the entries that run harness hooks and the deny rules it shipped before, keeps
the project's own deny rules, and sets `disableAllHooks` to false. Project-only rules go in `.claude/rules/project/<topic>.md`.
In a project, Claude may not edit `.claude/hooks/`, `.githooks/`, `.claude/harness.env` or `.claude/harness.lock`
(deny rules): a person edits them. The seven read-only roles may write only their report: under `REPORT_DIR` when
`.claude/harness.env` sets it, otherwise only outside every git repository. Listing a role in `READONLY_ROLES` also
limits its Bash to read-only commands.
Requires Claude Code 2.1.295 or later (`onFailure: "block"` on the guard), `bash`, `git`, `jq`, `perl` and `shasum`;
`gh` only for the merge guard. Required: branch protection with required review for the production branch on
your git host. It is the one control nobody can bypass locally, person or agent.

## Running a session as coordinator
Start the top-level session that dispatches the role agents with `/harness-coordinator`. The skill is user-only
(`disable-model-invocation`), because dispatching has side effects, so Claude never loads it by itself; a project
command may instead tell Claude to Read `.claude/skills/harness-coordinator/SKILL.md`.

## Changing a rule
Change it here, in the one file that holds it, run the gate (`tests/hooks.sh`, `tests/readonly.sh`, `tests/structure.sh`,
`.claude/hooks/check-structure.sh`), tag a version, then run `install.sh --update` in each project. Editing a
harness file inside a project fails the lock check by design.

## Approving a release or a PROD write
The agent cannot approve these itself. A merge into the production branch, a push spelled
`HARNESS_PROTECTED_PUSH=yes git push ...`, any write-shaped command naming a PROD identifier, and a publish or deploy
command (`DEPLOY_ASK` in `.claude/harness.env`) make Claude Code show **you** a permission prompt (a PreToolUse hook `"ask"` decision). In a headless `-p` run nobody can answer it, so
the call is denied. `.githooks/pre-push` checks the real destination ref, so a push to the production branch without
that prefix is refused however it is spelled, for people and agents alike.

## Known limits
- A PROD write through a tool that never names a PROD identifier on the command line is not caught.
- Hooks only see Claude's Bash and PowerShell tools and git itself. The guard blocks `--no-verify`, `commit -n` and
  `core.hooksPath` changes in the commands it sees, but a person, or an agent writing `.git/config` through a file
  edit or a script, can still switch git hooks off. Server-side branch protection is the only control nobody can skip.
- In `bypassPermissions` mode nobody is asked, so every "ask" case (PROD writes, releases, publishes, deploys) is blocked instead.
- The `sudo` block and the publish/deploy ask read the command text with quoted spans and heredoc bodies removed:
  `bash -c "sudo ..."`, `xargs sudo`, a script or a heredoc is not caught, and an unquoted `echo npm publish` asks.
  The default publish/deploy list is short (no `pnpm publish`, `yarn publish` or other deploy tools): add yours with `DEPLOY_ASK`.
- The secret-file commit check goes by file name only: a secret pasted into another file is not caught, nor is a
  commit made with git hooks off.
- Shell edits (`sed -i`, scripts) skip the edit-time size hook and do not load path-scoped rules; the pre-commit
  hook and the gate catch size, unless someone commits with `--no-verify`.
- Subagents get the always-loaded rules at start and path-scoped rules when they touch matching files (Claude Code
  subagent docs, "What loads at startup"). Reviewers still Read the standards first, because they may rule before
  touching any source file.
- `claude --settings '{"disableAllHooks": true}'` turns every hook off for one run (Claude Code hooks docs); no file
  check can see it. Branch protection still holds.
- The secrets deny rules cover Claude's file tools and the file commands Claude Code recognizes. They do not stop
  `grep -r`, a script, `node --env-file=...`, `jq -n env`, `export -p` or `set`. NO-SECRETS still relies on the agent.
- The settings-reload guard blocks a weakened `.claude/settings.json` silently: the session keeps its old hooks and
  shows no message. A `git pull` that brings in a new harness version also needs a session restart to take effect.
- The read-only guard limits the Write and Edit tools of the shipped read-only roles always, but their Bash only for
  roles in `READONLY_ROLES`: without that opt-in a read-only role can still change files through Bash. The Bash limit
  checks command text; it is not a sandbox. With it on, `awk`, `xargs`, `gh`, `curl`, project scripts and `$(...)`
  are refused unless a role's `READONLY_EXTRA_<role>` allows them.
- Not built yet: a hook that checks each agent's report exists ([REPORT-GATE] is followed, not enforced; a
  `SubagentHandback` hook cannot read the agent's brief through any documented field); no measurement that the
  rules improve results.
- The duplicate check catches copied lines (8+ words), not paraphrases.
- Judgement rules (root cause, factual reporting, caps, decision rights) are followed by the agent, not enforced.
