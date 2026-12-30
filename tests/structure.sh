#!/bin/bash
# Self-test of .claude/hooks/check-structure.sh and install.sh: a fresh install must PASS; each known-bad fixture
# must FAIL on the check it targets; --update must restore a locked file. Usage: tests/structure.sh (exit 0 = all pass)
set -u
export HARNESS_ALLOW_DIRTY=1
src=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
cd "$tmp" && git init -q -b dev p && cd p
git config user.email t@example.com && git config user.name test
"$src/install.sh" "$tmp/p" >/dev/null || { echo "install failed"; exit 1; }
printf 'node_modules/\n' > .gitignore
git add .gitignore CLAUDE.md .claude .githooks && git commit -qm install || { echo "setup commit failed"; exit 1; }
chk() { .claude/hooks/check-structure.sh 2>&1; }
# expect_fail <name> <check id>: the check must exit 1 AND report FAIL on that check id
expect_fail() {
  out=$(chk); rc=$?
  if [ $rc -eq 1 ] && printf '%s\n' "$out" | grep -q "^$2 FAIL"; then ok "$1"; else bad "$1 (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/    /'; fi
  git checkout -q -- . && git clean -qfd -e node_modules
}
out=$(chk) && ok "fresh install passes" || { bad "fresh install passes"; printf '%s\n' "$out"; }

mkdir -p .claude/rules/project && seq 1 60 | sed 's/^/- PAD: filler line /' > .claude/rules/project/big.md
expect_fail "unscoped project rules over budget" S1

mkdir -p .claude/rules/project && printf -- '---\npaths: src/**\n---\n# x\n' > .claude/rules/project/bad.md
expect_fail "malformed front matter" S2

grep -m1 '^- ONE-HOME:' .claude/rules/harness/laws.md >> CLAUDE.md
expect_fail "harness rule line copied into CLAUDE.md" S4

grep -m1 '^- ONE-HOME:' .claude/rules/harness/laws.md >> .claude/agents/engineer.md
expect_fail "rule line copied below an agent's front matter" S4

echo 'See [NO-SUCH-RULE] for details.' >> CLAUDE.md
expect_fail "pointer to a missing rule id" S5

echo 'Run `scripts/missing-gate.sh` first.' >> CLAUDE.md
expect_fail "backticked path that does not exist" S5

echo '- EXTRA: local edit' >> .claude/rules/harness/laws.md
expect_fail "edited harness-owned file" S6

echo "LEGACY_PATTERNS='ACTIVE RULES [0-9]'" >> .claude/harness.env
echo 'Obey ACTIVE RULES 5.' >> CLAUDE.md
expect_fail "legacy pointer left behind" S7

jq 'del(.hooks.Stop)' .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "stop hook not wired" S8
# repro: v1.3.1's S8 only grepped hook file names, so each of these passed
g='.hooks.PreToolUse |= map(if (.hooks[0].command | contains("guard-bash")) then'
jq "$g .matcher = \"Bash\" else . end)" .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "guard matcher narrowed to Bash" S8
jq "$g del(.hooks[0].onFailure) else . end)" .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "guard onFailure dropped" S8
jq '.permissions.deny -= ["Read(~/.ssh/**)"]' .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "secrets deny rule removed" S8
jq 'del(.hooks.ConfigChange)' .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "config guard not wired" S8
jq '.permissions.deny -= ["Edit(/.claude/harness.env)"]' .claude/settings.json > s.tmp && mv s.tmp .claude/settings.json
expect_fail "project edit-deny rule removed" S8
echo '{"disableAllHooks":true}' > .claude/settings.local.json
expect_fail "local settings turn hooks off" S8
rm -f .claude/settings.local.json   # often git-ignored globally, so the fixture's git clean leaves it

git config core.hooksPath "$tmp/elsewhere"
expect_fail "git hooks not armed (core.hooksPath elsewhere)" S9
git config --unset core.hooksPath
expect_fail "git hooks not armed (core.hooksPath unset)" S9
git config core.hooksPath .githooks

echo '- EXTRA: local edit' >> .claude/rules/harness/laws.md
"$src/install.sh" --update "$tmp/p" >/dev/null && out=$(chk) && ok "--update restores a locked file" \
  || { bad "--update restores a locked file"; printf '%s\n' "$out"; }
git checkout -q -- . && git clean -qfd -e node_modules

"$src/install.sh" "$tmp/p" >/dev/null 2>&1 && bad "second plain install refused" || ok "second plain install refused"
echo "---- $pass passed, $fail failed"
[ $fail -eq 0 ]
