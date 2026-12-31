# Environments (always loaded)
- ENFORCED: `.claude/hooks/guard-bash.sh` blocks `git add -A`/`.`, `commit -a`, `git stash`, skipped git hooks (`--no-verify`, `core.hooksPath`), `sudo` and pushes naming the production branch, and asks the user before PROD writes, releases, publishes and deploys; `.githooks/pre-push` blocks any unapproved push to the production branch; `.githooks/pre-commit` blocks staged secret files; `.claude/hooks/check-file-growth.sh` owns file-size limits. Never route around a block.
- BRANCHES: Merge only into the development branch; feature branches may be pushed to open a PR into it.
- DEV-FIRST: Every database change lands on DEV first; PROD only with the operator's written approval this session.
- NAME-ENV: State the target environment before running any SQL.
- MIGRATIONS: Run on DEV, verify, ask the operator, then PROD.
- REPLAY-NO-PROD: Replaying a log never re-executes a PROD write.
- NO-SECRETS: Never print environment variables, keys or secrets into a transcript, log or report.
