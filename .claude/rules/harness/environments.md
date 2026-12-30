# Environments (always loaded)
- ENFORCED: `.claude/hooks/guard-bash.sh` blocks push/merge to the production branch, PROD writes without the operator's dated token, `git add -A`/`.`, `commit -a` and `git stash`; `.claude/hooks/check-file-growth.sh` owns file-size limits. Never route around a block.
- BRANCHES: Merge only into the development branch; feature branches may be pushed to open a PR into it.
- DEV-FIRST: Every database change lands on DEV first; PROD only with the operator's written approval this session.
- NAME-ENV: State the target environment before running any SQL.
- MIGRATIONS: Run on DEV, verify, ask the operator, then PROD.
- REPLAY-NO-PROD: Replaying a log never re-executes a PROD write.
- NO-SECRETS: Never print environment variables, keys or secrets into a transcript, log or report.
