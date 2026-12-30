#!/bin/bash
# Self-test for .claude/hooks/guard-readonly.sh: installs the harness into a throwaway repo, opts two roles in,
# and checks block/allow per command. Usage: tests/readonly.sh   (exit 0 = all pass).
set -u
export HARNESS_ALLOW_DIRTY=1
src=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
expect() { [ "$2" = "$3" ] && { pass=$((pass+1)); echo "PASS $1"; } || { fail=$((fail+1)); echo "FAIL $1 (want exit $2, got $3)"; }; }
cd "$tmp" && git init -q -b dev p && cd p && git config user.email t@example.com && git config user.name test
"$src/install.sh" "$tmp/p" >/dev/null || { echo "install failed"; exit 1; }
mkdir -p "$tmp/reports" "$tmp/outside" && ln -s "$tmp/outside" "$tmp/reports/escape" && ln -s "$tmp/reports" "$tmp/alias"
cat > .claude/harness.env <<EOF
READONLY_ROLES='architect qa-verifier'
REPORT_DIR='$tmp/alias'
READONLY_EXTRA_qa_verifier='npx vitest run|git worktree (add|remove)'
EOF
export CLAUDE_PROJECT_DIR="$tmp/p"
h() {  # h <role> <tool> <command-or-path>
  local k=command; case "$2" in Write|Edit|NotebookEdit) k=file_path ;; esac
  jq -n --arg r "$1" --arg t "$2" --arg k "$k" --arg v "$3" --arg c "$tmp/p" '{agent_type:$r,tool_name:$t,cwd:$c,tool_input:{($k):$v}}' \
    | .claude/hooks/guard-readonly.sh 2>/dev/null; echo $?; }
b() { expect "$1" 2 "$(h architect Bash "$2")"; }   # blocked
a() { expect "$1" 0 "$(h architect Bash "$2")"; }   # allowed
# Off unless opted in
expect "main session untouched"        0 "$(jq -n '{tool_name:"Bash",tool_input:{command:"rm -rf x"}}' | .claude/hooks/guard-readonly.sh; echo $?)"
expect "engineer not listed: untouched" 0 "$(h engineer Bash 'rm -rf x')"
# The five confirmed bypasses (REVIEW 2026-12-30) and their neighbours
b "git tag -a creates a tag"           'git tag -a v9 -m x'
b "git tag -la"                        'git tag -la v9'
b "git branch -v -D deletes"           'git branch -v -D side'
b "git branch -a -m renames"           'git branch -a -m main2'
b "git branch NAME creates"            'git branch newone'
b "git remote -v add"                  'git remote -v add evil https://example.invalid/x'
b "git grep -O runs a program"         'git grep -O"touch pwn" foo'
b "git grep --open abbreviation"       'git grep --open=touch foo'
b "git grep -nO cluster"               'git grep -nOtouch foo'
b "<> read-write redirect"             'cat 3<>/tmp/x'
b "jq env"                             'jq -n env'
b "jq \$ENV"                           "jq -n '\$ENV'"
b "sort --compress-program"            'sort --compress-program=sh f'
b "sort --comp abbreviation"           'sort --comp=sh f'
b "sort -uo cluster"                   'sort -uo out f'
# Other write and exec paths
b "rm"                                 'rm -rf x'
b "redirect to a file"                 'echo hi > f'
b "redirect /dev/null/.. escape"       'echo hi > /dev/null/../f'
b "&> to a file"                       'ls &> f'
b "quoted > is data, unquoted is not"  'grep ">" a > f'
b "command substitution"               'cat $(echo f)'
b "backticks"                          'cat `echo f`'
b "here-doc"                           'cat <<EOF'
b "variable expansion"                 'echo $API_KEY'
b "leading assignment"                 'X=1 ls'
b "find -delete"                       'find . -name x -delete'
b "find -exec"                         'find . -exec rm {} ;'
b "git -c"                             'git -c core.pager=sh log'
b "git diff --output"                  'git diff --output=f'
b "git log --out abbreviation"         'git log --out=f'
b "git checkout"                       'git checkout -b x'
b "git worktree add"                   'git worktree add ../x'
b "sed -i"                             "sed -i '' s/a/b/ f"
b "xargs"                              'rg -l x | xargs cat'
b "awk is not listed"                  'awk 1 f'
b "chained write after a read"         'ls; touch f'
b "eval"                               'eval ls'
# Normal reading work
a "git --no-pager log"                 'git --no-pager log -1'
a "git remote --verbose"               'git remote --verbose'
a "git branch -a"                      'git branch -a'
a "git branch --list pattern"          "git branch --list 'crew/*'"
a "git tag -l"                         'git tag -l'
a "git log -S"                         "git log -S'foo bar' --oneline -- src"
a "git grep -n"                        'git grep -n foo'
a "git worktree list"                  'git worktree list'
a "pipe and 2>&1"                      'git log --oneline 2>&1 | head -5'
a "redirect to /dev/null"              'ls x 2>/dev/null'
a "quoted ; and > are data"            "grep -n 'a; b > c' f"
a "sed -n A,Bp"                        "sed -n '1,\$p' f"
a "rg with a dollar regex"             "rg -n 'foo\$' src"
a "jq field named environment"         "jq .environment f"
# Per-role extras
expect "qa extra: vitest"              0 "$(h qa-verifier Bash 'npx vitest run src/x.test.ts')"
expect "qa extra: worktree add"        0 "$(h qa-verifier Bash 'git worktree add ../wt-x')"
expect "architect has no vitest extra" 2 "$(h architect Bash 'npx vitest run src/x.test.ts')"
# Writes: the report folder only, after symlinks resolve
expect "report via REPORT_DIR alias"   0 "$(h architect Write "$tmp/alias/R.md")"
expect "report via the real folder"    0 "$(h architect Write "$tmp/reports/sub/R.md")"
expect "edit the report"               0 "$(h architect Edit "$tmp/reports/R.md")"
expect "symlink out of REPORT_DIR"     2 "$(h architect Write "$tmp/reports/escape/x.md")"
expect ".. in the path"                2 "$(h architect Write "$tmp/reports/../outside/x.md")"
expect "write in the repo"             2 "$(h architect Write "$tmp/p/src/x.ts")"
expect "relative path in the repo"     2 "$(h architect Write "src/x.ts")"
expect "NotebookEdit refused"          2 "$(h architect NotebookEdit "$tmp/reports/n.ipynb")"
expect "PowerShell refused"            2 "$(h architect PowerShell 'Get-ChildItem')"
# Shipped read-only roles that a project did NOT opt in: writes are still limited, Bash is as before
expect "shipped role: edit in repo"        2 "$(h triage-pm Edit "$tmp/p/src/x.ts")"
expect "shipped role: report in REPORT_DIR" 0 "$(h triage-pm Write "$tmp/reports/R.md")"
expect "shipped role: outside REPORT_DIR"  2 "$(h triage-pm Write "$tmp/outside/x.md")"
expect "shipped role: Bash not limited"    0 "$(h triage-pm Bash 'npm test')"
expect "shipped role: NotebookEdit"        2 "$(h triage-pm NotebookEdit "$tmp/reports/n.ipynb")"
expect "engineer edits the repo"           0 "$(h engineer Edit "$tmp/p/src/x.ts")"
expect "project's own agent untouched"     0 "$(h builder Edit "$tmp/p/src/x.ts")"
grep -v '^REPORT_DIR' .claude/harness.env > e.tmp && mv e.tmp .claude/harness.env
expect "no REPORT_DIR: opted-in role blocked"   2 "$(h architect Write "$tmp/reports/R.md")"
ln -s "$tmp/p" "$tmp/outside/link"
expect "no REPORT_DIR: report outside any repo" 0 "$(h triage-pm Write "$tmp/reports/new/R.md")"
expect "no REPORT_DIR: source file in the repo" 2 "$(h triage-pm Edit "$tmp/p/src/x.ts")"
expect "no REPORT_DIR: file under .git"         2 "$(h triage-pm Write "$tmp/p/.git/config")"
expect "no REPORT_DIR: symlink into the repo"   2 "$(h triage-pm Write "$tmp/outside/link/src/x.ts")"
expect "no REPORT_DIR: relative path in repo"   2 "$(h triage-pm Write "src/x.ts")"
# Path reading must match Claude Code's (ATTACK-2, 2026-12-30): trim, only ~ and ~/ expand, .. only as a component
hj() { printf '%s' "$1" | .claude/hooks/guard-readonly.sh 2>/dev/null; echo $?; }   # raw hook input
j() { jq -n --arg r "$1" --arg c "$2" --arg p "$3" '{agent_type:$r,tool_name:"Write",cwd:$c,tool_input:{file_path:$p}}'; }
expect "~name is a folder under cwd, in the repo" 2 "$(hj "$(j triage-pm "$tmp/p" '~zz/x.ts')")"
expect "~/ expands to home, outside any repo"     0 "$(HOME="$tmp/outside" hj "$(j triage-pm "$tmp/p" '~/r/R.md')")"
expect "leading space, cwd outside a repo"        2 "$(hj "$(j triage-pm "$tmp/outside" " $tmp/p/src/x.ts")")"
expect "leading tab, cwd outside a repo"          2 "$(hj "$(j triage-pm "$tmp" "$(printf '\t')$tmp/p/.git/hooks/pre-push")")"
expect "report name with two dots"                0 "$(hj "$(j triage-pm "$tmp/p" "$tmp/reports/QA..9.md")")"
expect ".. as a path component"                   2 "$(hj "$(j triage-pm "$tmp/p" "$tmp/reports/a/../R.md")")"
ln -s "$tmp/p/src/not-yet.ts" "$tmp/outside/dangling"
expect "dangling symlink into the repo"           2 "$(hj "$(j triage-pm "$tmp/p" "$tmp/outside/dangling")")"
expect "empty file path"                          2 "$(hj "$(j triage-pm "$tmp/p" '')")"
expect "relative path without cwd"                2 "$(hj '{"agent_type":"triage-pm","tool_name":"Write","tool_input":{"file_path":"src/x.ts"}}')"
expect "unreadable hook input"                    2 "$(hj 'not json')"
expect "main session, valid input, untouched"     0 "$(hj '{"tool_name":"Write","tool_input":{"file_path":"src/x.ts"}}')"
for a in "$src"/.claude/agents/*.md; do r=$(basename "$a" .md); [ "$r" = engineer ] && continue
  grep -q "^SHIPPED=.*[' ]$r[' ]" "$src/.claude/hooks/guard-readonly.sh"; expect "SHIPPED lists $r" 0 $?; done
echo "---- $pass passed, $fail failed"
[ $fail -eq 0 ]
