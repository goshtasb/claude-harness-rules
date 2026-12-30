#!/bin/bash
# SIZE GATE (the one home of the file-size rule, [ENFORCED]): a file over its limit may NOT grow, justification or not, and a new or
# changed file may not cross it. Limits: source/test/doc 200 (.ts .tsx .js .jsx .mjs .cjs .md .sh .html .css .py
# .sql .go .rb .java .kt .swift .rs), config 100 (.json .yml .yaml .toml at the repo root, in .github/ or config/).
# Other .json is treated as data and skipped. Extra skips: SIZE_GATE_SKIP in .claude/harness.env (space-separated
# shell globs, e.g. "db/seed/* fixtures/*"). Renames compare against the old path.
# Compares git content, so it catches every edit path (editor, sed, git apply, scripts).
#   check-file-growth.sh              staged index vs HEAD (used by .githooks/pre-commit)
#   check-file-growth.sh <base> [<head>]  base..head (branch gate)
#   check-file-growth.sh --file PATH  one working-tree file vs HEAD (used by check-file-length.sh)
set -u
if [ "${1:-}" = "--file" ]; then
  real="$(cd -P "$(dirname "$2")" 2>/dev/null && pwd)/$(basename "$2")"   # resolve symlinks
  top=$(git -C "$(dirname "$real")" rev-parse --show-toplevel 2>/dev/null) || exit 0
  cd "$top" || exit 0
  rel=${real#"$top"/}
  changes=$(printf 'M\t%s' "$rel")
  new_of() { wc -l < "$1" | tr -d ' '; }
  old_of() { git show "HEAD:$1" 2>/dev/null | wc -l | tr -d ' '; }
elif [ $# -eq 0 ]; then
  changes=$(git diff --cached --name-status -M --diff-filter=AMR)
  new_of() { git show ":$1" 2>/dev/null | wc -l | tr -d ' '; }
  old_of() { git show "HEAD:$1" 2>/dev/null | wc -l | tr -d ' '; }
else
  BASE=$1; HEAD_REF=${2:-HEAD}
  changes=$(git diff --name-status -M --diff-filter=AMR "$BASE" "$HEAD_REF")
  new_of() { git show "$HEAD_REF:$1" 2>/dev/null | wc -l | tr -d ' '; }
  old_of() { git show "$BASE:$1" 2>/dev/null | wc -l | tr -d ' '; }
fi
top=$(git rev-parse --show-toplevel 2>/dev/null) && [ -f "$top/.claude/harness.env" ] && . "$top/.claude/harness.env"
SIZE_LIMIT_SOURCE=${SIZE_LIMIT_SOURCE:-200}; SIZE_LIMIT_CONFIG=${SIZE_LIMIT_CONFIG:-100}
limit_of() {
  set -f; for g in ${SIZE_GATE_SKIP:-}; do case "$1" in $g) set +f; echo 0; return ;; esac; done; set +f   # no disk globbing
  case "$1" in
    */node_modules/*|*/dist/*|*/build/*|*/coverage/*|*vendor/*|*package-lock.json|*yarn.lock|*pnpm-lock.yaml) echo 0 ;;
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.md|*.sh|*.html|*.css|*.py|*.sql|*.go|*.rb|*.java|*.kt|*.swift|*.rs)
      echo "$SIZE_LIMIT_SOURCE" ;;
    *.json|*.yml|*.yaml|*.toml)
      case "$1" in */*) case "$1" in .github/*|config/*) echo "$SIZE_LIMIT_CONFIG" ;; *) echo 0 ;; esac ;;
                   *) echo "$SIZE_LIMIT_CONFIG" ;; esac ;;
    *) echo 0 ;;
  esac
}
fail=0
while IFS=$'\t' read -r status a b; do
  [ -z "${status:-}" ] && continue
  case "$status" in R*) old_path=$a; f=$b ;; *) old_path=$a; f=$a ;; esac
  lim=$(limit_of "$f"); [ "$lim" -eq 0 ] && continue
  new=$(new_of "$f"); old=$(old_of "$old_path"); old=${old:-0}
  if [ "$new" -gt "$lim" ] && [ "$new" -gt "$old" ]; then
    echo "SIZE GATE: $f $old -> $new lines (limit $lim; over it and grew)" >&2
    fail=1
  fi
done <<< "$changes"
[ $fail -eq 0 ] || { echo "SIZE GATE FAILED: shrink these files or extract a module ([SPLIT-AT-BOUNDARY])." >&2; exit 1; }
exit 0
