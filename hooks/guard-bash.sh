#!/bin/bash
# PreToolUse[Bash] guard — mechanical enforcement of the CLAUDE.md ENVIRONMENTS and ACTIVE RULES 9/13.
# Blocks: (1) any git push to the production branch; (2) any `gh pr merge` whose PR base is the production branch,
# unless the command carries today's MAIN_APPROVED_<YYYY_MM_DD> token; (3) any write-shaped command that names a
# PROD identifier, unless it carries today's PROD_APPROVED_<YYYY_MM_DD> token; (4) `git add -A|.`, `git commit -a`
# and `git stash`. Configure in .claude/harness.env:
#   PROTECTED_BRANCH=main          PROD_MARKERS='prod-db-id|prod.example.com'   (extended regex; empty = off)
# Tokens are DATE-BOUND on purpose: yesterday's token is dead, so a pasted token cannot become a skeleton key.
# Exit 2 = block the tool call and tell the agent why.
set -u
input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0
cfg="${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}/.claude/harness.env"
[ -f "$cfg" ] && . "$cfg"
BR=${PROTECTED_BRANCH:-main}
block() { echo "BLOCKED (CLAUDE.md): $1" >&2; exit 2; }

# Git rules test the COMMAND TEXT ONLY: heredoc bodies and quoted spans (commit messages, echoes) are data.
# Known limit: a quoted ref ('git push origin "main"') slips this guard.
stripped=$(printf '%s' "$cmd" | perl -0777 -pe "s/(<<-?[ \t]*['\"]?(\w+)['\"]?)([^\n]*)\n.*?\n[ \t]*\2[ \t]*(?=\n|\z)/\$1\$3/gs; s/'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\"//gs")
printf '%s' "$stripped" | grep -qE "git[[:space:]]+push[^|;&]*[[:space:]:]$BR\b" &&
  block "pushing to $BR requires explicit written user approval. Open a PR and ask the operator."
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+add[[:space:]]+([^|;&]*[[:space:]])?(-A|--all|\.)([[:space:]]|$|[;&|])' &&
  block "stage explicit paths only: git add <file> ... (ACTIVE RULES 9)."
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+commit[^|;&]*[[:space:]](-[a-zA-Z]*a[a-zA-Z]*|--all)\b' &&
  block "no git commit -a; stage explicit paths (ACTIVE RULES 9)."
printf '%s' "$stripped" | grep -qE 'git[[:space:]]+stash\b' &&
  block "never use git stash; use a scratch worktree outside the repo (ACTIVE RULES 13)."

main_token="MAIN_APPROVED_$(date +%Y_%m_%d)"
if printf '%s' "$stripped" | grep -qE '(^|[;&|[:space:]])gh[[:space:]]+pr[[:space:]]+merge\b'; then
  if ! printf '%s' "$cmd" | grep -q "$main_token"; then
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
    if [ -z "$base" ] || [ "$base" = "$BR" ]; then
      block "merging into $BR (or a PR whose base could not be read) needs the operator's written yes; then carry today's token $main_token."
    fi
  else
    echo "[guard] merge into $BR ALLOWED — explicit token $main_token present." >&2
  fi
fi

# PROD check reads the RAW command (heredocs included): fail closed. RPC/POST calls are blocked too — they can write.
if [ -n "${PROD_MARKERS:-}" ] && printf '%s' "$cmd" | grep -qE "$PROD_MARKERS"; then
  if printf '%s' "$cmd" | grep -qiE '\b(insert|update|delete|upsert|alter|drop|truncate|grant|revoke)\b|-X[[:space:]]*(POST|PATCH|PUT|DELETE)|--request[[:space:]]*(POST|PATCH|PUT|DELETE)'; then
    today_token="PROD_APPROVED_$(date +%Y_%m_%d)"
    if printf '%s' "$cmd" | grep -q "$today_token"; then
      echo "[guard] PROD write ALLOWED — explicit token $today_token present." >&2; exit 0
    fi
    block "write-shaped command against PROD needs explicit written user approval. Target DEV first, or carry today's token $today_token."
  fi
fi
exit 0
