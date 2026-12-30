#!/bin/bash
# WIRING (one home; used by check-structure S8 and guard-config.sh): prints one line per way a settings file differs
# from the harness settings as shipped (.claude/harness-settings.json, locked; in the harness repo its own
# settings.json): a harness hook entry missing or changed, a harness deny rule missing, the guard not on
# Bash|PowerShell with onFailure block, or disableAllHooks true. No output = wired. Usage: check-wiring.sh [settings]
set -u
top=$(git rev-parse --show-toplevel 2>/dev/null) || top=${CLAUDE_PROJECT_DIR:-.}
s=${1:-$top/.claude/settings.json}
ref=$top/.claude/harness-settings.json; [ -f "$ref" ] || ref=$top/.claude/settings.json
command -v jq >/dev/null || { echo "jq is not installed, so the wiring cannot be checked"; exit 0; }
jq -r --slurpfile h "$ref" '. as $s
  | ($h[0].hooks // {} | to_entries[] | .key as $k | .value[] as $e
      | select([($s.hooks[$k] // [])[] | select(. == $e)] | length == 0)
      | "hook entry \($k) [\($e.matcher // "*")] \($e.hooks[0].command | sub(".*/"; "")) missing or changed"),
    (($h[0].permissions.deny // []) - ($s.permissions.deny // []) | .[] | "deny rule \(.) missing"),
    (if [$s.hooks.PreToolUse[]? | select(.matcher == "Bash|PowerShell") | .hooks[]?
         | select((.command // "" | contains("guard-bash.sh")) and .onFailure == "block")] | length == 0
     then "guard-bash.sh is not on matcher Bash|PowerShell with onFailure block" else empty end),
    (if $s.disableAllHooks == true then "disableAllHooks is true in \(input_filename | sub(".*/"; ""))" else empty end)' \
  "$s" 2>&1
