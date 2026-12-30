#!/bin/bash
# Stop hook — the turn may not end with a failing fast check when matching files changed ([FIXED-MEANS-TESTED]).
# Configure in .claude/harness.env:  STOP_CHECK_CMD="npm run typecheck"   STOP_CHECK_FILES='\.tsx?$'
# Keep it FAST (typecheck/lint); the full suite belongs to the local gate, not to every stop.
# stop_hook_active guard prevents an infinite block loop (one retry, then yield).
set -u
input=$(cat)
active=$(printf '%s' "$input" | jq -r '.stop_hook_active // false')
[ "$active" = "true" ] && exit 0
cd "${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}" || exit 0
[ -f .claude/harness.env ] && . .claude/harness.env
[ -z "${STOP_CHECK_CMD:-}" ] && exit 0
git status --porcelain 2>/dev/null | grep -qE "${STOP_CHECK_FILES:-.}" || exit 0
out=$(sh -c "$STOP_CHECK_CMD" 2>&1)
if [ $? -ne 0 ]; then
  {
    echo "'$STOP_CHECK_CMD' is FAILING — the task is not done ([FIXED-MEANS-TESTED]). Fix before stopping:"
    printf '%s\n' "$out" | tail -20
  } >&2
  exit 2
fi
exit 0
