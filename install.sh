#!/bin/bash
# Install or update the harness in a project:
#   ./install.sh /path/to/project            first install
#   ./install.sh --update /path/to/project   overwrite harness-owned files with this checkout's version
# Harness-owned files (the list below) are copied and pinned in .claude/harness.lock (sha256 per file); the
# structure check fails if a project edits one. Project-owned files are created only when missing, never overwritten:
# CLAUDE.md, .claude/harness.env, .claude/rules/project/. Settings: each harness hook entry replaces a project entry
# that runs the same command; all other settings and hooks are kept. Install from a release tag (git checkout vX.Y.Z);
# HARNESS_ALLOW_DIRTY=1 (the harness's own tests only) also allows an untagged or uncommitted checkout.
set -eu
src=$(cd "$(dirname "$0")" && pwd)
mode=install; [ "${1:-}" = "--update" ] && { mode=update; shift; }
dst=${1:?usage: install.sh [--update] /path/to/project}
git -C "$dst" rev-parse --show-toplevel >/dev/null 2>&1 || { echo "not a git repo: $dst" >&2; exit 1; }
for t in jq perl shasum; do command -v $t >/dev/null || { echo "$t is required" >&2; exit 1; }; done
[ -z "$(git -C "$src" status --porcelain)" ] || [ -n "${HARNESS_ALLOW_DIRTY:-}" ] \
  || { echo "harness checkout has uncommitted changes; commit or tag first" >&2; exit 1; }
version=$(git -C "$src" describe --tags --exact-match 2>/dev/null) \
  || { [ -n "${HARNESS_ALLOW_DIRTY:-}" ] && version=$(git -C "$src" describe --tags --always); } \
  || { echo "harness checkout is not on a release tag; run: git -C $src checkout vX.Y.Z" >&2; exit 1; }

owned() {
  cd "$src" && { ls .claude/rules/harness/*.md .claude/skills/harness-*/SKILL.md .claude/agents/*.md \
    .claude/hooks/*.sh .githooks/pre-commit .githooks/pre-push; }
}
if [ "$mode" = install ] && [ -f "$dst/.claude/harness.lock" ]; then
  echo "already installed ($(head -1 "$dst/.claude/harness.lock")); use --update" >&2; exit 1
fi
ref="$dst/.claude/harness-settings.json"   # the harness settings as shipped: S8 compares with it; --update retracts from it
oldref=$([ -f "$ref" ] && cat "$ref" || echo '{}')
# In a project (not in the harness repo, which edits them) the harness's own files and the hooks' config are
# edit-denied: changing them is a person's job ([ENFORCED]); install.sh is a script, so updates still work.
mkdir -p "$dst/.claude" && jq '.permissions.deny += ["Edit(/.claude/hooks/**)", "Edit(/.claude/harness.env)",
  "Edit(/.claude/harness.lock)", "Edit(/.claude/harness-settings.json)", "Edit(/.githooks/**)"]' \
  "$src/.claude/settings.json" > "$ref"
lock="harness $version
$(cd "$dst" && shasum -a 256 .claude/harness-settings.json | sed 's/  / /')"
for f in $(owned); do
  mkdir -p "$dst/$(dirname "$f")"
  cp "$src/$f" "$dst/$f"
  case "$f" in *.sh|.githooks/*) chmod +x "$dst/$f" ;; esac
  lock="$lock
$(cd "$dst" && shasum -a 256 "$f" | sed 's/  / /')"
done
printf '%s\n' "$lock" > "$dst/.claude/harness.lock"
cur=$(git -C "$dst" config core.hooksPath || true)   # shared by every worktree of the repo: never overwrite it
if [ -z "$cur" ]; then git -C "$dst" config core.hooksPath .githooks; cur=.githooks
elif [ "$cur" != .githooks ]; then echo "kept core.hooksPath=$cur (shared by all worktrees); point it at .githooks yourself when every branch has the harness; until then check-structure S9 fails"; fi

# Project-owned files: create only when missing.
mkdir -p "$dst/.claude/rules/project"
[ -e "$dst/CLAUDE.md" ] && echo "kept CLAUDE.md (compare with templates/CLAUDE.project.md)" \
  || { cp "$src/templates/CLAUDE.project.md" "$dst/CLAUDE.md"; echo "added CLAUDE.md: fill in PROJECT SETTINGS"; }
[ -e "$dst/.claude/harness.env" ] || { cp "$src/templates/harness.env.example" "$dst/.claude/harness.env"; echo "added .claude/harness.env"; }

# Settings: each harness hook entry replaces any project entry that runs the same command (so matcher and
# onFailure stay current). Deny rules: the project's own are kept, rules an older harness shipped and this one
# dropped are retracted, the harness's are added in order, and project "!" carve-outs go last so they still apply.
# disableAllHooks is set false (a project false overrides a user true). Every other project setting is kept.
s="$dst/.claude/settings.json"; [ -f "$s" ] || echo '{}' > "$s"
tmp=$(mktemp)
jq --slurpfile h "$ref" --argjson old "$oldref" '
  reduce ($h[0].hooks | to_entries[]) as $e (.;
    reduce $e.value[] as $entry (.;
      .hooks[$e.key] = ([(.hooks[$e.key] // [])[] | select(([.hooks[]?.command] | index($entry.hooks[0].command)) | not)] + [$entry])))
  | ($h[0].permissions.deny // []) as $hd
  | ((.permissions.deny // []) - ($old.permissions.deny // []) - $hd) as $p
  | ($p | map(select(test("^[A-Za-z]+\\(!")))) as $neg
  | .permissions.deny = (($p - $neg) + $hd + $neg)
  | .disableAllHooks = false' \
  "$s" > "$tmp" && mv "$tmp" "$s"
echo "settings: harness hooks and deny rules merged, disableAllHooks=false (.claude/harness-settings.json is the locked reference)"

echo "$mode done: $version, $(($(wc -l < "$dst/.claude/harness.lock") - 1)) harness files locked, core.hooksPath=$cur"
echo "next: run .claude/hooks/check-structure.sh in the project, then commit the change as one PR"
