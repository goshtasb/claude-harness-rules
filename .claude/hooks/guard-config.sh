#!/bin/bash
# ConfigChange ([ENFORCED]): a settings file edited during a session is not reloaded when the edit weakens the
# harness: project settings that drop a harness hook or deny rule or turn hooks off (check-wiring.sh), or local
# settings that turn hooks off. Every other change reloads (approvals, a pulled harness update). The edit stays on
# disk; S8 fails it at commit. Claude Code shows nobody this block (docs): only the debug log has it.
# Fails closed: without jq the change cannot be judged, so the reload is blocked.
set -u
command -v jq >/dev/null || { echo "guard-config: jq is not installed; reload blocked" >&2; exit 2; }
input=$(cat)
src=$(printf '%s' "$input" | jq -r '.source // empty')
file=$(printf '%s' "$input" | jq -r '.file_path // empty')
case "$src" in
  project_settings) bad=$("$(dirname "$0")/check-wiring.sh" ${file:+"$file"}) ;;
  local_settings)   bad=$([ -n "$file" ] && jq -e '.disableAllHooks == true' "$file" >/dev/null 2>&1 && echo "disableAllHooks is true") ;;
  *) exit 0 ;;
esac
[ -z "$bad" ] && exit 0
printf 'harness: %s change not reloaded:\n%s\n' "$src" "$bad" >&2
exit 2
