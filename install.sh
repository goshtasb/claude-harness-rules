#!/bin/bash
# Install the harness into a project:  ./install.sh /path/to/project
# Never overwrites an existing CLAUDE.md, settings.json or harness.env: it prints what to merge by hand instead.
set -eu
src=$(cd "$(dirname "$0")" && pwd)
dst=${1:?usage: install.sh /path/to/project}
git -C "$dst" rev-parse --show-toplevel >/dev/null 2>&1 || { echo "not a git repo: $dst" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq is required by the hooks (brew install jq / apt install jq)" >&2; exit 1; }
mkdir -p "$dst/.claude/hooks" "$dst/.githooks"
cp "$src"/hooks/*.sh "$dst/.claude/hooks/" && chmod +x "$dst"/.claude/hooks/*.sh
cp "$src/githooks/pre-commit" "$dst/.githooks/pre-commit" && chmod +x "$dst/.githooks/pre-commit"
git -C "$dst" config core.hooksPath .githooks
place() {  # place <from> <to>
  if [ -e "$2" ]; then echo "KEPT existing $2 — merge $1 into it by hand"; else cp "$1" "$2"; echo "added $2"; fi
}
place "$src/CLAUDE.md" "$dst/CLAUDE.md"
place "$src/templates/settings.json" "$dst/.claude/settings.json"
place "$src/templates/harness.env.example" "$dst/.claude/harness.env"
echo "hooks installed in .claude/hooks and .githooks (core.hooksPath set)."
echo "NEXT: fill PROJECT SETTINGS in CLAUDE.md and edit .claude/harness.env."
