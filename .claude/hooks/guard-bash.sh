#!/bin/bash
# PreToolUse[Bash] guard: the one home of the mechanical rules that [ENFORCED] lists.
# BLOCKS (exit 2): `git add -A|.`, `git commit -a`, `git stash`; `sudo`; a push whose text names the production branch.
# ASKS THE USER (permissionDecision "ask": Claude Code shows the person a permission prompt the agent cannot answer;
# in a headless -p run nobody can answer, so the call is denied): a push carrying HARNESS_PROTECTED_PUSH=yes (the
# only spelling .githooks/pre-push lets through to the production branch), a `gh pr merge` whose PR base is the
# production branch or cannot be read, any write-shaped command naming a PROD identifier, and a publish or deploy.
# Configure in .claude/harness.env:  PROTECTED_BRANCH=main   PROD_MARKERS='prod-db-id|prod.example.com' (ERE; empty = off)
#   DEPLOY_ASK='<ERE>' replaces the publish/deploy list; set empty = that check off; unset = the default list below.
# Fails closed: without jq or perl nothing can be checked, so everything is blocked.
set -u
for t in jq perl; do   # fail closed: without them no command can be checked ([GUARDS-ON-OUTCOMES])
  command -v "$t" >/dev/null || { echo "BLOCKED (harness guard): $t is not installed, so no command can be checked." >&2; exit 2; }
done
input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0
cfg="${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}/.claude/harness.env"
[ -f "$cfg" ] && . "$cfg"
BR=${PROTECTED_BRANCH:-main}
block() { echo "BLOCKED (harness guard): $1" >&2; exit 2; }
ask() {   # bypassPermissions shows no prompt, and the docs do not say what "ask" does there: block instead
  [ "$(printf '%s' "$input" | jq -r '.permission_mode // empty')" = bypassPermissions ] &&
    block "$1 (Permission prompts are off in this session, so the call is blocked.)"
  jq -n --arg r "Harness guard: $1" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $r}}'
  exit 0
}

# Git rules test the COMMAND TEXT ONLY: heredoc bodies and quoted spans (commit messages, echoes) are data.
# The text check is a first catch; .githooks/pre-push is the home that sees the real destination ref.
stripped=$(printf '%s' "$cmd" | perl -0777 -pe "s/(<<-?[ \t]*['\"]?(\w+)['\"]?)([^\n]*)\n.*?\n[ \t]*\2[ \t]*(?=\n|\z)/\$1\$3/gs; s/'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\"//gs")
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+add[[:space:]]+([^|;&]*[[:space:]])?(-A|--all|\.)([[:space:]]|$|[;&|])' &&
  block "stage explicit paths only: git add <file> ... ([ENFORCED])."
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+commit[^|;&]*[[:space:]](-[a-zA-Z]*a[a-zA-Z]*|--all)\b' &&
  block "no git commit -a; stage explicit paths ([ENFORCED])."
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+stash\b' &&
  block "never use git stash; use a scratch worktree outside the repo ([ENFORCED])."

# Skipping git hooks switches off pre-commit and pre-push. Read with quotes removed but kept (git -c "core.hooksPath=x"),
# except message values (-m/--message), which are data. Only the forms that skip or re-point hooks are blocked:
# --no-verify on a hook-running command, commit -n, -c/--config-env core.hooksPath, setting, unsetting or removing it,
# and GIT_CONFIG_PARAMETERS/COUNT assignments. Reading (git config [--get] core.hooksPath, log, grep) is allowed.
unq=$(printf '%s' "$cmd" | perl -0777 -pe 's/(<<-?[ \t]*[\x27\x22]?(\w+)[\x27\x22]?)([^\n]*)\n.*?\n[ \t]*\2[ \t]*(?=\n|\z)/$1$3/gs;
  s/((?:^|\s)(?:-m|--message)(?:=|\s+))(\x27[^\x27]*\x27|\x22(?:[^\x22\\]|\\.)*\x22)/$1MSG/g; s/[\x27\x22]//g')
printf '%s' "$unq" | grep -qE '(^|[;&|[:space:]])git[[:space:]]([^;&|]*[[:space:]])?(commit|push|merge|pull|rebase|am)[[:space:]]([^;&|]*[[:space:]])?--no-verify\b' ||
  printf '%s' "$stripped" | grep -qE 'git[[:space:]]+commit[^|;&]*[[:space:]]-[a-zA-Z]*n[a-zA-Z]*\b' &&
  block "never skip git hooks (--no-verify, commit -n) ([ENFORCED])."
G='git[^;&|]*[[:space:]]'
printf '%s' "$unq" | grep -qiE "${G}(-c[[:space:]]*|--config-env[=[:space:]])core\.hookspath|${G}config[[:space:]]([^;&|]*[[:space:]])?core\.hookspath[[:space:]]+[^[:space:];&|)-]|${G}config[^;&|]*(--unset(-all)?|[[:space:]]unset)[^;&|]*core\.hookspath|${G}config[^;&|]*--remove-section[[:space:]]+core([[:space:];&|]|$)|(^|[;&|[:space:]])(export[[:space:]]+)?GIT_CONFIG_(PARAMETERS|COUNT)=" &&
  block "never change or override core.hooksPath: it switches off pre-commit and pre-push ([ENFORCED])."

# sudo as a command word (start of a line or command, after | & ; ( { ` $( and after VAR=value or a wrapper word).
# Quoted text and heredoc bodies are data, so a message or a grep that names sudo passes.
printf '%s' "$stripped" | grep -qE '(^|[|&;({`])[[:space:]]*((then|do|else|!|time|exec|command|nohup|env|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*)[[:space:]]+)*sudo([[:space:];&|)]|$)' &&
  block "no sudo: ask the operator to run this command themselves ([ENFORCED])."

# PROD check reads the RAW command (heredocs included): fail closed. RPC/POST calls count too: they can write.
if [ -n "${PROD_MARKERS:-}" ] && printf '%s' "$cmd" | grep -qE "$PROD_MARKERS" &&
   printf '%s' "$cmd" | grep -qiE '\b(insert|update|delete|upsert|alter|drop|truncate|grant|revoke)\b|-X[[:space:]]*(POST|PATCH|PUT|DELETE)|--request[[:space:]]*(POST|PATCH|PUT|DELETE)'; then
  ask "this command can write to PROD. Approve only if you gave written approval for this exact write."
fi

if [ "$BR" != none ]; then   # none = no protected branch: the push and merge checks are off
  printf '%s' "$cmd" | grep -q 'HARNESS_PROTECTED_PUSH' &&
    ask "this push may update the production branch $BR. Approve only if you approved this release."
  printf '%s' "$stripped" | grep -qE "git[[:space:]]+push[^|;&]*[[:space:]:+]$BR\b" &&
    block "pushes to $BR need the operator: prefix the push with HARNESS_PROTECTED_PUSH=yes and the user is asked."

  if printf '%s' "$stripped" | grep -qE '(^|[;&|[:space:]])gh[[:space:]]+pr[[:space:]]+merge\b'; then
    # The PR is the first positional argument after `merge` (number, URL or branch), skipping flags and their
    # values; none = the current branch's PR, as gh resolves it. Quoted values become one placeholder token Q.
    argv=$(printf '%s' "$cmd" | perl -0777 -pe "s/(<<-?[ \t]*['\"]?(\w+)['\"]?)([^\n]*)\n.*?\n[ \t]*\2[ \t]*(?=\n|\z)/\$1\$3/gs; s/'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\"/Q/gs")
    seg=$(printf '%s' "$argv" | grep -oE 'gh[[:space:]]+pr[[:space:]]+merge[^;&|]*' | head -1 | sed -E 's/^gh[[:space:]]+pr[[:space:]]+merge//')
    pr=""; repo=""; skip=""
    for tok in $seg; do
      if [ -n "$skip" ]; then [ "$skip" = repo ] && repo=$tok; skip=""; continue; fi
      case "$tok" in
        -R|--repo) skip=repo ;;
        --repo=*) repo=${tok#--repo=} ;;
        -t|--subject|-b|--body|-F|--body-file|-A|--author-email|--match-head-commit) skip=val ;;
        -*) ;;
        *) [ -z "$pr" ] && pr=$tok ;;
      esac
    done
    base=$(gh pr view ${pr:+"$pr"} ${repo:+-R "$repo"} --json baseRefName -q .baseRefName 2>/dev/null)
    [ -z "$base" ] || [ "$base" = "$BR" ] &&
      ask "this merges a PR into $BR (or a PR whose base could not be read). Approve only if you approved this release."
  fi
fi

# Publish and production deploy: asks. LAST, so a block above always wins, and it runs with PROTECTED_BRANCH=none.
# Judged per command segment; a dry run is not a release. Tag pushes are not on the list.
W='[[:space:]]+((-[^[:space:]]+)([[:space:]]+[^-[:space:]][^[:space:]]*)?[[:space:]]+)*'   # flags before the subcommand
: "${DEPLOY_ASK=(^|[[:space:]])((npm${W}publish|gh${W}release[[:space:]]+(create|delete)|kubectl${W}apply|terraform${W}apply)([[:space:]]|\$)|vercel[[:space:]](.*[[:space:]])?--prod([[:space:]]|\$))}"
if [ -n "$DEPLOY_ASK" ]; then
  hit=$(printf '%s\n' "$stripped" | tr ';&|()`' '\n\n\n\n\n\n' |
    grep -vE '(^|[[:space:]])--dry-run([[:space:]]|$|=(client|server|true))' | grep -m1 -E -- "$DEPLOY_ASK"); rc=$?
  [ $rc -gt 1 ] && block "DEPLOY_ASK in .claude/harness.env is not a valid extended regex, so no command can be checked."
  [ -n "$hit" ] && ask "this publishes or deploys:$(printf '%s' "$hit" | tr -s '[:space:]' ' '). Approve only if you approved this release."
fi
exit 0
