#!/bin/bash
# PostToolUse[Write|Edit] — size gate at edit time (CLAUDE.md ACTIVE RULES 5). The limits and the rule live in ONE
# place: check-file-growth.sh --file. Shell edits (sed, git apply) bypass this hook; .githooks/pre-commit and the
# branch gate catch them. Exit 2 = blocking error shown to the agent.
set -u
fp=$(jq -r '.tool_input.file_path // empty')
{ [ -z "$fp" ] || [ ! -f "$fp" ]; } && exit 0
"$(dirname "$0")/check-file-growth.sh" --file "$fp" || exit 2
exit 0
