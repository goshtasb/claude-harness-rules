#!/bin/bash
# STRUCTURE CHECK: proves the rule layout holds. Model-free; exit 1 on any FAIL. Runs in .githooks/pre-commit,
# tests/structure.sh and each project's gate. One home for the budgets: the constants below (harness.env may lower them).
#   S1 budget of always-loaded rule text   S2 rules front matter is strict   S3 path globs match files (WARN)
#   S4 no rule line in two files           S5 [ID] pointers and backticked paths resolve
#   S6 harness-owned files match .claude/harness.lock   S7 zero LEGACY_PATTERNS hits   S8 hooks and deny rules wired as shipped
#   S9 git runs this checkout's .githooks (pre-commit and pre-push are on)
# Limits: S4 catches copied lines (8+ words), not paraphrases. S5 checks backticked paths only when they contain "/"
# and end in a file name with a dot or in "/".
set -u
top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "check-structure: not a git repo" >&2; exit 1; }
cd "$top" || exit 1
[ -f .claude/harness.env ] && . .claude/harness.env
H_LINES=85;  H_CHARS=8000      # harness part (.claude/rules/harness, unscoped)
P_LINES=40;  P_CHARS=3500      # project part (CLAUDE.md, .claude/CLAUDE.md, other unscoped rules)
T_LINES=125; T_CHARS=11500     # total
SKILL_DESC_CHARS=1500          # descriptions of model-invocable skills, listed every session
fail=0
bad() { echo "$1"; fail=1; }
rules_files() { find .claude/rules -type f -name '*.md' 2>/dev/null | sort; }
scoped() { [ "$(head -1 "$1")" = "---" ]; }
lc() { if [ $# -eq 0 ]; then echo 0; else cat "$@" | wc -l | tr -d ' '; fi; }
mc() { if [ $# -eq 0 ]; then echo 0; else cat "$@" | wc -m | tr -d ' '; fi; }

# S1 BUDGET
hfiles=(); pfiles=()
for f in $(rules_files); do
  scoped "$f" && continue
  case "$f" in .claude/rules/harness/*) hfiles+=("$f") ;; *) pfiles+=("$f") ;; esac
done
for f in CLAUDE.md .claude/CLAUDE.md; do [ -f "$f" ] && pfiles+=("$f"); done
hl=$(lc ${hfiles[@]+"${hfiles[@]}"}); hm=$(mc ${hfiles[@]+"${hfiles[@]}"})
pl=$(lc ${pfiles[@]+"${pfiles[@]}"}); pm=$(mc ${pfiles[@]+"${pfiles[@]}"})
tl=$((hl + pl)); tm=$((hm + pm))
sd=0
for s in $(find .claude/skills -name SKILL.md 2>/dev/null); do
  grep -q '^disable-model-invocation: *true' "$s" && continue
  n=$(grep -m1 '^description:' "$s" | wc -m | tr -d ' '); sd=$((sd + n))
done
msg="harness $hl/$hm (max $H_LINES/$H_CHARS) project $pl/$pm (max $P_LINES/$P_CHARS) total $tl/$tm (max $T_LINES/$T_CHARS) skill-desc $sd (max $SKILL_DESC_CHARS)"
if [ "$hl" -gt $H_LINES ] || [ "$hm" -gt $H_CHARS ] || [ "$pl" -gt $P_LINES ] || [ "$pm" -gt $P_CHARS ] \
   || [ "$tl" -gt $T_LINES ] || [ "$tm" -gt $T_CHARS ] || [ "$sd" -gt $SKILL_DESC_CHARS ]; then bad "S1 FAIL $msg"
else echo "S1 PASS $msg"; fi
[ -f CLAUDE.local.md ] && echo "S1 NOTE CLAUDE.local.md loads too: $(lc CLAUDE.local.md) lines (not budgeted)"

# S2 FRONTMATTER: none, or exactly ---, paths:, one or more '  - "<glob>"' (no braces), ---.
s2=0
for f in $(rules_files); do
  scoped "$f" || continue
  awk 'NR==1{next} NR==2{if($0!="paths:")exit 1; next}
       /^---$/{if(n<1)exit 1; ok=1; exit 0}
       /^  - "[^"{}]+"$/{n++; next} {exit 1} END{if(!ok)exit 1}' "$f" || { bad "S2 FAIL $f: front matter must be ---, paths:, '  - \"glob\"' lines, ---"; s2=1; }
done
[ $s2 -eq 0 ] && echo "S2 PASS front matter"

# S3 GLOBS (warning only): a scoped rule none of whose globs match a file never loads in this repo.
ns=0; nw=0
for f in $(rules_files); do
  scoped "$f" || continue
  ns=$((ns + 1)); hit=0
  for g in $(awk 'NR>2 && /^---$/{exit} NR>2{gsub(/^  - "|"$/,""); print}' "$f"); do
    [ -n "$(git ls-files -co --exclude-standard -- ":(glob)$g" | head -1)" ] && { hit=1; break; }
  done
  [ $hit -eq 1 ] || { echo "S3 WARN $f: no glob matches a file here, so it never loads in this repo"; nw=$((nw + 1)); }
done
echo "S3 $( [ $nw -eq 0 ] && echo PASS || echo WARN ) $ns scoped rule files, $nw never load here"

# Files whose rule text is compared and whose pointers must resolve.
scope=$( { ls CLAUDE.md README.md .claude/CLAUDE.md 2>/dev/null; rules_files;
           find .claude/skills -name SKILL.md 2>/dev/null; ls .claude/agents/*.md .claude/commands/*.md 2>/dev/null; } | sort -u)

# S4 NO DUPLICATES: a normalised line of 8+ words may appear in one file only (front matter is config, not rules).
dups=$(for f in $scope; do
  awk -v F="$f" 'NR==1 && /^---$/{fm=1; next} fm{if (/^---$/) fm=0; next} /^```/{c=!c; next} c{next}
    {l=tolower($0); gsub(/[*_`#>|]/," ",l); gsub(/^[ \t]*-[ \t]*/,"",l); gsub(/[ \t]+/," ",l); sub(/^ /,"",l); sub(/ $/,"",l)
     if (split(l, w, " ") >= 8) print l "\t" F}' "$f"
done | sort -u | awk -F'\t' '{ if ($1==k && $2!=f0) print "  " $1 " | " f0 " + " $2; k=$1; f0=$2 }')
if [ -n "$dups" ]; then bad "S4 FAIL rule lines stated in two files:"; echo "$dups"; else echo "S4 PASS no duplicated rule lines"; fi

# S5 POINTERS: rule IDs unique; every [ID] resolves; every backticked repo path exists.
ids=$(for f in $(rules_files); do grep -oE '^ *- [A-Z][A-Z0-9-]{2,}:' "$f"; done | sed -E 's/^ *- //; s/:$//' | sort)
dupid=$(printf '%s\n' "$ids" | uniq -d | tr '\n' ' ')
[ -n "$dupid" ] && bad "S5 FAIL duplicate rule IDs: $dupid"
pscan="$scope $(ls .claude/hooks/*.sh .githooks/* 2>/dev/null | grep -v check-structure.sh) ${POINTER_SCAN_EXTRA:-}"
np=0; nd=0
for f in $pscan; do
  [ -f "$f" ] || continue
  for p in $(grep -oE '\[[A-Z][A-Z0-9-]{2,}\][^(]' "$f" | grep -oE '[A-Z][A-Z0-9-]{2,}'); do
    np=$((np + 1)); printf '%s\n' "$ids" | grep -qx "$p" || { bad "S5 FAIL $f: [$p] resolves to no rule"; nd=$((nd + 1)); }
  done
  [ "$f" = README.md ] && continue   # a README may describe paths of an installed project; [ID]s are still checked
  for p in $(grep -oE '`[^` <>*$~]+`' "$f" | tr -d '`'); do
    case "$p" in http*|/*|*:*) continue ;; */*) ;; *) continue ;; esac
    case "$p" in */) ;; *) case "${p##*/}" in *.*) ;; *) continue ;; esac ;; esac
    np=$((np + 1)); [ -e "$p" ] || { bad "S5 FAIL $f: path \`$p\` does not exist"; nd=$((nd + 1)); }
  done
done
[ $nd -eq 0 ] && [ -z "$dupid" ] && echo "S5 PASS $(printf '%s\n' "$ids" | grep -c .) rule IDs, $np pointers resolve"

# S6 LOCK (projects that installed the harness)
if [ -f .claude/harness.lock ]; then
  bad6=$(tail -n +2 .claude/harness.lock | while read -r sum path; do
    [ -f "$path" ] || { echo "  missing $path"; continue; }
    [ "$(shasum -a 256 "$path" | cut -d' ' -f1)" = "$sum" ] || echo "  edited $path"
  done)
  if [ -n "$bad6" ]; then bad "S6 FAIL harness-owned files differ from .claude/harness.lock (change them in the harness repo):"; echo "$bad6"
  else echo "S6 PASS $(head -1 .claude/harness.lock), $(($(wc -l < .claude/harness.lock) - 1)) files match"; fi
else echo "S6 SKIP no .claude/harness.lock (harness repo itself)"; fi

# S7 LEGACY pointers (patterns from harness.env, one ERE)
if [ -n "${LEGACY_PATTERNS:-}" ]; then
  hits=$(git grep -nE "$LEGACY_PATTERNS" -- ${LEGACY_SCOPE:-CLAUDE.md README.md .claude .githooks scripts} \
         ':!.claude/hooks/check-structure.sh' ':!.claude/harness.env' 2>/dev/null)
  if [ -n "$hits" ]; then bad "S7 FAIL $(printf '%s\n' "$hits" | wc -l | tr -d ' ') legacy pointers:"; printf '%s\n' "$hits" | head -20
  else echo "S7 PASS 0 legacy pointers"; fi
else echo "S7 SKIP no LEGACY_PATTERNS"; fi

# S8 WIRING: every hook entry and deny rule of the harness settings (.claude/harness-settings.json, locked; in the
# harness repo its own settings.json) is in .claude/settings.json unchanged; the guard is Bash|PowerShell with
# onFailure block; no settings file turns hooks off. Not visible here: a --settings flag given at launch.
s8=$(.claude/hooks/check-wiring.sh .claude/settings.json 2>&1)   # the one home of the wiring rules
[ -f .claude/settings.local.json ] && jq -e '.disableAllHooks == true' .claude/settings.local.json >/dev/null 2>&1 \
  && s8="${s8:+$s8
}disableAllHooks is true in settings.local.json"
if [ -n "$s8" ]; then bad "S8 FAIL hook or deny wiring differs from the harness (change it in the harness repo):"
  printf '%s\n' "$s8" | sed 's/^/  /'
else echo "S8 PASS hooks and deny rules wired"; fi

# S9 GIT HOOKS ARMED: core.hooksPath leads to this checkout's pre-commit and pre-push (a shared path passes only
# when its copies are identical). Relative paths resolve from the work tree root, as git resolves them.
hp=$(git config core.hooksPath); s9=""
if [ -z "$hp" ]; then s9="core.hooksPath is not set"
else
  case "$hp" in /*) hd=$hp ;; "~"*) hd="$HOME${hp#\~}" ;; *) hd="$top/$hp" ;; esac
  for h in pre-commit pre-push; do { [ -x "$hd/$h" ] && cmp -s "$hd/$h" ".githooks/$h"; } || s9="$s9 $h"; done
  [ -n "$s9" ] && s9="core.hooksPath=$hp does not run this checkout's .githooks/:$s9"
fi
if [ -n "$s9" ]; then bad "S9 FAIL $s9 (fix: git config core.hooksPath .githooks)"; else echo "S9 PASS git hooks armed ($hp)"; fi
[ $fail -eq 0 ] && echo "STRUCTURE: PASS" && exit 0
echo "STRUCTURE: FAIL"; exit 1
