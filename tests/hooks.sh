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
g() { local o rc; o=$(printf '{"tool_input":{"command":%s}}' "$(jq -Rn --arg c "$1" '$c')" | .claude/hooks/guard-bash.sh 2>/dev/null); rc=$?
      if printf '%s' "$o" | jq -e '.hookSpecificOutput.permissionDecision == "ask"' >/dev/null 2>&1; then echo ask; else echo $rc; fi; }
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
expect "PROD write asks the user"    ask "$(g 'psql prod-db-123 -c "delete from t"')"
expect "PROD read allowed"           0 "$(g 'psql prod-db-123 -c "select 1"')"
expect "approved-push spelling asks"  ask "$(g 'HARNESS_PROTECTED_PUSH=yes git push origin main')"
expect "push +main blocked by text"  2 "$(g 'git push origin +HEAD:main')"
# skipping git hooks (repro: --no-verify and -c core.hooksPath pushes reached main in the 2026-12-30 recheck)
expect "push --no-verify blocked"         2 "$(g 'git push --no-verify origin HEAD:dev')"
expect "commit -n blocked"                2 "$(g 'git commit -n -m x')"
expect "git -c hooksPath blocked"         2 "$(g 'git -c core.hooksPath=/dev/null push origin dev')"
expect "quoted -c hooksPath blocked"      2 "$(g 'git -c "core.hooksPath=/dev/null" push origin "main"')"
expect "setting hooksPath blocked"        2 "$(g 'git config core.hooksPath /tmp/x')"
expect "unsetting hooksPath blocked"      2 "$(g 'git config --unset core.hooksPath')"
expect "GIT_CONFIG_COUNT blocked"         2 "$(g 'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/x git push')"
expect "reading hooksPath allowed"        0 "$(g 'git config core.hooksPath')"
expect "reading hooksPath --get allowed"  0 "$(g 'git config --get core.hooksPath && echo ok')"
expect "grep for hooksPath allowed"       0 "$(g 'grep -n core.hooksPath install.sh')"
expect "push -n (dry run) allowed"        0 "$(g 'git push -n origin dev')"
expect "commit --signoff allowed"         0 "$(g 'git commit --signoff -m x')"
expect "git -C push --no-verify blocked"  2 "$(g 'git -C . push --no-verify origin dev')"
expect "flag after a message blocked"     2 "$(g 'git commit -m "x" --no-verify')"
expect "config set hooksPath blocked"     2 "$(g 'git config set core.hooksPath /x')"
expect "config unset hooksPath blocked"   2 "$(g 'git config unset core.hooksPath')"
expect "remove core section blocked"      2 "$(g 'git config --remove-section core')"
expect "--config-env hooksPath blocked"   2 "$(g 'git --config-env=core.hooksPath=HP push origin dev')"
expect "export GIT_CONFIG_COUNT blocked"  2 "$(g 'export GIT_CONFIG_COUNT=1')"
# harmless reads and messages stay allowed (repro: all five were blocked in v1.3.0, 2026-12-30 review)
expect "message naming --no-verify ok"    0 "$(g 'git commit -m "docs: never use --no-verify"')"
expect "--message naming hooksPath ok"    0 "$(g 'git commit --message="explain core.hooksPath in README"')"
expect "log --grep hooksPath ok"          0 "$(g 'git log --grep=core.hooksPath')"
expect "git grep hooksPath ok"            0 "$(g 'git grep -n core.hooksPath')"
expect "config --unset of another key ok" 0 "$(g 'git config --unset user.name')"
# no prompt can appear in bypassPermissions: every ask becomes a block
gb() { printf '{"permission_mode":"bypassPermissions","tool_input":{"command":%s}}' "$(jq -Rn --arg c "$1" '$c')" \
         | .claude/hooks/guard-bash.sh >/dev/null 2>&1; echo $?; }
expect "bypass mode: PROD write blocked"     2 "$(gb 'psql prod-db-123 -c "delete from t"')"
expect "bypass mode: approved push blocked"  2 "$(gb 'HARNESS_PROTECTED_PUSH=yes git push origin main')"
expect "bypass mode: plain command allowed"  0 "$(gb 'git status')"
# sudo is blocked as a command word (repro: `sudo apt-get install jq` and `echo $(sudo id)` passed in v1.4.2)
for c in 'sudo id' 'sudo apt-get install jq' 'echo $(sudo id)' 'ls | sudo tee /etc/x' 'FOO=1 sudo id' 'if true; then sudo id; fi'; do
  expect "sudo blocked: $c" 2 "$(g "$c")"; done
for c in 'git commit -m "do not use sudo"' 'grep sudo README.md' 'man sudo' 'echo pseudo sudoers'; do
  expect "sudo allowed: $c" 0 "$(g "$c")"; done
# publish and production deploy ask the user (repro: all passed in v1.4.2); dry runs, reads and tag pushes pass
for c in 'npm publish' 'vercel --prod' 'gh release create v1' 'gh release delete v1' 'vercel deploy --prod' 'terraform apply' \
    'kubectl apply -f x.yaml' 'kubectl -n prod apply -f x.yaml' 'terraform -chdir=infra apply' 'npm publish --dry-run && npm publish'; do
  expect "deploy asks: $c" ask "$(g "$c")"; done
for c in 'npm publish --dry-run' 'kubectl apply --dry-run=client -f x.yaml' 'git push origin v1.4.2' 'git push --tags' \
    'kubectl get pods' 'gh release view v1' 'git commit -m "npm publish"' 'terraform plan' 'vercel deploy'; do
  expect "deploy allowed: $c" 0 "$(g "$c")"; done
expect "bypass mode: publish blocked"        2 "$(gb 'npm publish')"
expect "push block wins over the deploy ask" 2 "$(g 'npm publish && git push origin main')"
expect "sudo block wins over the deploy ask" 2 "$(g 'npm publish; sudo id')"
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
# secret files may not be committed (repro: a force-added .env went through pre-commit in v1.4.2)
pc() { .githooks/pre-commit >/dev/null 2>&1; echo $?; git reset -q; }
mkdir -p certs "my dir" fixtures; for f in .env .env.production .env.example certs/server.pem "my dir/id_rsa" fixtures/t.key ok.txt; do echo x > "$f"; done
for f in .env .env.production certs/server.pem "my dir/id_rsa" fixtures/t.key; do
  git add -f "$f"; expect "pre-commit: staged $f blocked" 1 "$(pc)"; done
rm .env; git add -f ok.txt && git commit -qm ok --no-verify && git mv ok.txt .env; expect "pre-commit: rename to .env blocked" 1 "$(pc)"
mv .env ok.txt; git add -f .env.example ok.txt;   expect "pre-commit: .env.example and a source file allowed" 0 "$(pc)"
echo x > .env && git add -f .env && git commit -qm tracked-secret --no-verify && git rm -q --cached .env
expect "pre-commit: deleting a tracked .env allowed" 0 "$(pc)"; rm -rf .env .env.production .env.example certs "my dir"
echo "SECRET_FILES_ALLOW='fixtures/*'" >> .claude/harness.env; git add -f fixtures/t.key
expect "pre-commit: SECRET_FILES_ALLOW path allowed" 0 "$(pc)"; rm -rf fixtures
# settings reload guard: only a change that weakens the harness is kept out of the running session
cc() { printf '{"hook_event_name":"ConfigChange","source":"%s","file_path":"%s"}' "$1" "${2:-}" \
         | .claude/hooks/guard-config.sh 2>/dev/null; echo $?; }
jq '.permissions.deny -= ["Read(~/.ssh/**)"]' .claude/settings.json > "$tmp/weak.json"
echo '{"permissions":{"allow":["Bash(npm test)"]}}' > "$tmp/approve.json"; echo '{"disableAllHooks":true}' > "$tmp/off.json"
expect "config: intact project settings reload"   0 "$(cc project_settings "$tmp/p/.claude/settings.json")"
expect "config: weakened project settings kept out" 2 "$(cc project_settings "$tmp/weak.json")"
expect "config: local approval reloads"            0 "$(cc local_settings "$tmp/approve.json")"
expect "config: local hooks-off kept out"          2 "$(cc local_settings "$tmp/off.json")"
expect "config: user settings change passes"       0 "$(cc user_settings)"
mkdir -p "$tmp/empty"; nj=$(printf '{"source":"project_settings"}' | PATH="$tmp/empty" /bin/bash .claude/hooks/guard-config.sh 2>/dev/null; echo $?)
expect "config guard blocks without jq"            2 "$nj"
expect "project denies edits to harness config"    1 "$(jq '[.permissions.deny[] | select(. == "Edit(/.claude/harness.env)")] | length' .claude/settings.json)"
# stop check
touch broken.flag b.ts
echo '{"stop_hook_active":false}' | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop blocked on failing check" 2 $?
echo '{"stop_hook_active":true}'  | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop yields on retry" 0 $?
rm broken.flag
echo '{"stop_hook_active":false}' | .claude/hooks/stop-check.sh 2>/dev/null; expect "stop allowed when check passes" 0 $?
# skip list must not glob against the disk (repro: a top-level seed file made nested seed files count)
echo "SIZE_GATE_SKIP='seed/*'" >> .claude/harness.env
mkdir -p seed/batches && seq 1 5 > seed/top.sql && seq 1 300 > seed/batches/b.sql
git add seed && git commit -qm seed --no-verify && seq 1 400 > seed/batches/b.sql && git add seed/batches/b.sql
.githooks/pre-commit >/dev/null 2>&1; expect "skip list covers nested files" 0 $?
git reset -q --hard
# guard fails closed without jq
mkdir -p "$tmp/nojq" && ln -sf "$(command -v perl)" "$tmp/nojq/perl"
nojq=$(printf '{"tool_input":{"command":"git status"}}' | PATH="$tmp/nojq" /bin/bash .claude/hooks/guard-bash.sh 2>/dev/null; echo $?)
expect "guard blocks when jq is missing" 2 "$nojq"
# pre-push sees the real destination ref, however the push is spelled
git init -q --bare "$tmp/remote.git" && git remote add origin "$tmp/remote.git"
git push -q origin HEAD:dev 2>/dev/null;                    expect "push to dev allowed by pre-push" 0 $?
git push -q origin HEAD:main 2>/dev/null;                   expect "push HEAD:main blocked by pre-push" 1 "$(( $? != 0 ))"
git push -q origin "HEAD:refs/heads/main" 2>/dev/null;      expect "push refs/heads/main blocked" 1 "$(( $? != 0 ))"
git push -q origin +HEAD:main 2>/dev/null;                  expect "push +main blocked" 1 "$(( $? != 0 ))"
HARNESS_PROTECTED_PUSH=yes git push -q origin HEAD:main 2>/dev/null; expect "approved push to main allowed" 0 $?
git push -q origin :main 2>/dev/null;                       expect "deleting main blocked" 1 "$(( $? != 0 ))"
# PROTECTED_BRANCH=none switches the push checks off in both hooks
cp .claude/harness.env "$tmp/env.bak" && echo 'PROTECTED_BRANCH=none' >> .claude/harness.env
expect "none: guard allows a push to main"   0 "$(g 'git push origin main')"
git push -q origin HEAD:main 2>/dev/null;    expect "none: pre-push allows a push to main" 0 $?
expect "none: sudo still blocked"            2 "$(g 'sudo id')"
expect "none: publish still asks"            ask "$(g 'npm publish')"
echo "DEPLOY_ASK=''" >> .claude/harness.env; expect "DEPLOY_ASK empty: publish allowed" 0 "$(g 'npm publish')"
echo "DEPLOY_ASK='fly[[:space:]]+deploy'" >> .claude/harness.env
expect "DEPLOY_ASK set: its command asks"    ask "$(g 'fly deploy')"
expect "DEPLOY_ASK set: replaces the list"   0 "$(g 'npm publish')"
echo "DEPLOY_ASK='('" >> .claude/harness.env; expect "DEPLOY_ASK invalid: blocked" 2 "$(g 'git status')"
cp "$tmp/env.bak" .claude/harness.env
# install keeps an existing (shared) core.hooksPath
git init -q -b dev "$tmp/q" && git -C "$tmp/q" config core.hooksPath /shared/hooks
"$src/install.sh" "$tmp/q" >/dev/null 2>&1
expect "install keeps existing core.hooksPath" /shared/hooks "$(git -C "$tmp/q" config core.hooksPath)"
# install --update refreshes a stale harness hook entry and keeps the project's own hooks
jq '.hooks.PreToolUse = [{"matcher":"Bash","hooks":[{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/guard-bash.sh"}]},
    {"matcher":"Bash","hooks":[{"type":"command","command":"project-own.sh"}]}]' "$tmp/q/.claude/settings.json" > "$tmp/s.json" \
  && mv "$tmp/s.json" "$tmp/q/.claude/settings.json"
"$src/install.sh" --update "$tmp/q" >/dev/null 2>&1
expect "update refreshes the guard entry" "Bash|PowerShell block" \
  "$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | contains("guard-bash")) | .matcher + " " + .hooks[0].onFailure' "$tmp/q/.claude/settings.json")"
expect "update keeps the project's own hook" 1 "$(jq '[.hooks.PreToolUse[] | select(.hooks[0].command == "project-own.sh")] | length' "$tmp/q/.claude/settings.json")"
# deny rules: harness rules added, project rules kept, project carve-outs last, retracted harness rules removed
jq '.permissions = {"deny":["Bash(rm -rf *)","Read(!.env.ci)","Read(old-harness-rule)"]} | .disableAllHooks = true' \
  "$tmp/q/.claude/settings.json" > "$tmp/s.json" && mv "$tmp/s.json" "$tmp/q/.claude/settings.json"
jq '.permissions.deny += ["Read(old-harness-rule)"]' "$tmp/q/.claude/harness-settings.json" > "$tmp/s.json" \
  && mv "$tmp/s.json" "$tmp/q/.claude/harness-settings.json"     # as if an older release had shipped that rule
"$src/install.sh" --update "$tmp/q" >/dev/null 2>&1
sq="$tmp/q/.claude/settings.json"
expect "update adds every harness deny rule" 0 \
  "$(jq -n --slurpfile a "$src/.claude/settings.json" --slurpfile b "$sq" '($a[0].permissions.deny - $b[0].permissions.deny) | length')"
expect "update keeps project deny rules"   2 "$(jq '[.permissions.deny[] | select(. == "Bash(rm -rf *)" or . == "Read(!.env.ci)")] | length' "$sq")"
expect "project carve-out stays last"      'Read(!.env.ci)' "$(jq -r '.permissions.deny[-1]' "$sq")"
expect "retracted harness rule removed"    0 "$(jq '[.permissions.deny[] | select(. == "Read(old-harness-rule)")] | length' "$sq")"
expect "update turns disableAllHooks off"  false "$(jq '.disableAllHooks' "$sq")"
cp "$sq" "$tmp/s1.json"; "$src/install.sh" --update "$tmp/q" >/dev/null 2>&1
cmp -s "$tmp/s1.json" "$sq"; expect "settings merge is idempotent" 0 $?
# install refuses a harness checkout that is not on a release tag (only these self-tests may skip that)
# A fresh repo, never a copy of .git: in a worktree .git points at the real repo, so tags would land there.
git -C "$src" ls-files -co --exclude-standard > "$tmp/files" && cp -R "$src" "$tmp/h" && rm -rf "$tmp/h/.git" \
  && git init -q "$tmp/h" && git -C "$tmp/h" add --pathspec-from-file="$tmp/files" \
  && git -C "$tmp/h" -c user.email=t@example.com -c user.name=t commit -qm x --no-verify
git init -q "$tmp/r"
expect "install refuses an untagged checkout" 1 \
  "$(env -u HARNESS_ALLOW_DIRTY "$tmp/h/install.sh" "$tmp/r" 2>&1 | grep -c 'not on a release tag')"
git -C "$tmp/h" tag v0.0.0-test && env -u HARNESS_ALLOW_DIRTY "$tmp/h/install.sh" "$tmp/r" >/dev/null 2>&1
expect "install accepts a tagged checkout" 0 $?
echo "---- $pass passed, $fail failed"
[ $fail -eq 0 ]
