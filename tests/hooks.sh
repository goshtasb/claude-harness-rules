#!/bin/bash
# Self-test: installs the harness into a throwaway git repo and checks each hook's block/allow behaviour.
# Usage: tests/hooks.sh   (exit 0 = all pass). Does not call GitHub: the gh merge case is not tested here.
set -u
export HARNESS_ALLOW_DIRTY=1
src=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
expect() {  # expect <name> <want-exit> <actual-exit>
  [ "$2" = "$3" ] && ok "$1" || bad "$1 (want exit $2, got $3)"
}
cd "$tmp" && git init -q -b dev p && cd p
git config user.email t@example.com && git config user.name test
"$src/install.sh" "$tmp/p" >/dev/null || { echo "install failed"; exit 1; }
cat > .claude/harness.env <<'EOF'
PROTECTED_BRANCH=main
PROD_MARKERS='prod-db-123'
STOP_CHECK_CMD='test ! -f broken.flag'
STOP_CHECK_FILES='\.ts$'
EOF
export CLAUDE_PROJECT_DIR="$tmp/p"
g() { printf '{"tool_input":{"command":%s}}' "$(jq -Rn --arg c "$1" '$c')" | .claude/hooks/guard-bash.sh 2>/dev/null; echo $?; }
expect "push to main blocked"        2 "$(g 'git push origin main')"
expect "push HEAD:main blocked"      2 "$(g 'git push origin HEAD:main')"
expect "push to dev allowed"         0 "$(g 'git push origin dev')"
expect "commit msg mentioning main"  0 "$(g 'git commit -m "do not git push origin main"')"
expect "git add -A blocked"          2 "$(g 'git add -A')"
expect "git add . blocked"           2 "$(g 'git add .')"
expect "git add file allowed"        0 "$(g 'git add src/a.ts')"
expect "git add ./src/a.ts allowed"  0 "$(g 'git add ./src/a.ts')"
expect "git commit -am blocked"      2 "$(g 'git commit -am x')"
expect "git commit --amend allowed"  0 "$(g 'git commit --amend --no-edit')"
expect "git stash blocked"           2 "$(g 'git stash')"
expect "PROD write blocked"          2 "$(g 'psql prod-db-123 -c "delete from t"')"
expect "PROD read allowed"           0 "$(g 'psql prod-db-123 -c "select 1"')"
expect "PROD write with token"       0 "$(g "psql prod-db-123 -c \"delete from t\" # PROD_APPROVED_$(date +%Y_%m_%d)")"
expect "PROD write stale token"      2 "$(g 'psql prod-db-123 -c "delete from t" # PROD_APPROVED_2000_01_01')"
# size gate
seq 1 150 > a.ts && git add a.ts && git commit -qm base --no-verify
seq 1 210 > a.ts
printf '{"tool_input":{"file_path":"%s"}}' "$tmp/p/a.ts" | .claude/hooks/check-file-length.sh 2>/dev/null
expect "edit crossing 200 blocked" 2 $?
seq 1 180 > a.ts
printf '{"tool_input":{"file_path":"%s"}}' "$tmp/p/a.ts" | .claude/hooks/check-file-length.sh 2>/dev/null
expect "edit under 200 allowed" 0 $?
seq 1 210 > a.ts && git add a.ts && git commit -qm big --no-verify
seq 1 205 > a.ts && git add a.ts
.githooks/pre-commit 2>/dev/null; expect "pre-commit: oversized file shrinks" 0 $?
seq 1 211 > a.ts && git add a.ts
.githooks/pre-commit 2>/dev/null; expect "pre-commit: oversized file grows" 1 $?
git reset -q
# stop check
touch broken.flag b.ts
echo '{"stop_hook_active":false}' | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop blocked on failing check" 2 $?
echo '{"stop_hook_active":true}'  | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop yields on retry" 0 $?
rm broken.flag
echo '{"stop_hook_active":false}' | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop allowed when check passes" 0 $?
echo "---- $pass passed, $fail failed"
[ $fail -eq 0 ]
