#!/bin/bash
# PreToolUse guard for read-only roles ([ENFORCED]). Two levels, by the hook input's agent_type:
# ALWAYS, for the read-only roles the harness ships (SHIPPED below; they hold Write/Edit only for their report):
#   Write/Edit only under REPORT_DIR (.claude/harness.env), compared after symlinks are resolved; when REPORT_DIR is
#   unset, only outside every git repository (report folders live there). NotebookEdit: refused.
# OPT-IN, for roles listed in READONLY_ROLES (empty by default): the same write limit (REPORT_DIR required), plus
# PowerShell refused and Bash limited as follows. Every other agent and the main session pass untouched.
# Bash: every segment must start with a read-only program on the list below, or match READONLY_EXTRA_<role> (role
# with - as _; an ERE of allowed command prefixes). Refused outright: command/process substitution, here-documents,
# `<>`, output redirection except to /dev/null, leading VAR= assignments, $VAR expansion (it can print secrets).
# This checks command text: it narrows mistakes, it is not a sandbox. Fails closed without jq or perl.
set -uf   # -f: no globbing when a segment is split into words
for t in jq perl; do command -v "$t" >/dev/null || { echo "BLOCKED (read-only guard): $t is not installed." >&2; exit 2; }; done
input=$(cat)
printf '%s' "$input" | jq -e 'type == "object"' >/dev/null 2>&1 || { echo "BLOCKED (read-only guard): unreadable hook input." >&2; exit 2; }
role=$(printf '%s' "$input" | jq -r '.agent_type // empty')
[ -z "$role" ] && exit 0
cfg="${CLAUDE_PROJECT_DIR:-$(dirname "$0")/../..}/.claude/harness.env"
[ -f "$cfg" ] && . "$cfg"
SHIPPED='architect qa-verifier research-analyst senior-engineer-reviewer staff-engineer-reviewer triage-pm ui-ux-designer'
strict=0; case " ${READONLY_ROLES:-} " in *" $role "*) strict=1 ;; esac
case " $SHIPPED " in *" $role "*) ;; *) [ $strict = 1 ] || exit 0 ;; esac
block() { echo "BLOCKED (read-only role $role): $1" >&2; exit 2; }
# Real path of a file that may not exist yet: resolve the nearest existing ancestor, then append the rest.
real() { perl -MCwd=realpath -e 'my ($p,@r)=(shift); while (!-e $p) { exit 1 if -l $p; $p=~s{/([^/]*)$}{} or last; unshift @r,$1; $p="/" if $p eq "" }
  print join "/", grep { length } (realpath($p) // exit 1), @r' "$1"; }
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty')
case "$tool" in
  Write|Edit)
    # Same path reading as Claude Code: trim, expand only ~ and ~/ (~name stays relative), join a relative path to cwd.
    p=$(printf '%s' "$input" | jq -r '.tool_input.file_path // "" | gsub("^\\s+|\\s+$"; "")')
    [ -n "$p" ] || block "no file path."
    case "$p" in "~") p=$HOME ;; "~/"*) p=$HOME/${p#\~/} ;; esac
    case "$p" in /*) ;; *) cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
      case "$cwd" in /*) p="$cwd/$p" ;; *) block "relative path without a working directory: $p" ;; esac ;; esac
    case "/$p/" in */../*) block "path contains a '..' component: $p" ;; esac
    rp=$(real "$p") || block "cannot resolve $p (a dangling symlink is refused)"
    if [ -n "${REPORT_DIR:-}" ]; then
      d=$(real "${REPORT_DIR/#\~/$HOME}") || block "REPORT_DIR does not exist: $REPORT_DIR"
      case "$rp" in "$d"/?*) exit 0 ;; esac
      block "you may write only your report under $REPORT_DIR, not $p."
    fi
    [ $strict = 1 ] && block "REPORT_DIR is not set in .claude/harness.env, so no report may be written."
    d=$(dirname "$rp"); while [ ! -d "$d" ]; do d=$(dirname "$d"); done
    env -u GIT_DIR -u GIT_WORK_TREE git -C "$d" rev-parse --git-dir >/dev/null 2>&1 \
      && block "you may not write inside a repository ($p); write your report outside it, or set REPORT_DIR in .claude/harness.env."
    exit 0 ;;
  NotebookEdit) block "NotebookEdit is not available to read-only roles." ;;
  Bash) [ $strict = 1 ] || exit 0 ;;
  *) [ $strict = 1 ] || exit 0; block "$tool is not available to read-only roles." ;;
esac
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
printf '%s' "$cmd" | grep -qE '\$\(|`|<\(|>\(' && block "command or process substitution."
printf '%s' "$cmd" | grep -qE '<<|<>' && block "here-documents and read-write redirection (<>)."
printf '%s' "$cmd" | perl -pe "s/'[^']*'//g" | grep -qE '\$[A-Za-z_{]' && block "variable expansion (it can print the environment)."
# Quoted text is data: its separators, redirections and spaces become _ so it cannot split or redirect.
flat=$(printf '%s' "$cmd" | perl -0777 -pe 's{\x27([^\x27]*)\x27|"((?:[^"\\]|\\.)*)"}{my $s=defined $1?$1:$2; $s=~tr/;&|<>() \t\n/_/; $s}ges')
printf '%s' "$flat" | perl -ne 'exit 1 if /(^|[^0-9&<>])[0-9]?>>?(?!\s*(\/dev\/null(?![^\s;&|)])|&[0-9]))/' || block "output redirection to a file."
extra_var="READONLY_EXTRA_$(printf '%s' "$role" | tr '-' '_')"; extra=${!extra_var:-}
has() { local re=$1; shift; for a; do [[ $a =~ $re ]] && return 0; done; return 1; }
gitcheck() {  # git with read-only subcommands only; branch/tag/remote only in list form
  while :; do case "${1:-}" in -C) shift 2 ;; --no-pager) shift ;; -*) block "git global option $1: $seg" ;; *) break ;; esac; done
  local sub=${1:-}; shift
  case "$sub" in
    status|log|show|diff|blame|ls-files|ls-tree|rev-parse|describe|merge-base|cat-file|show-ref|for-each-ref|rev-list|shortlog)
      has '^--(ou|ext)' "$@" && block "git --output/--ext-diff: $seg" ;;
    grep) has '^-[^-]*O|^--op' "$@" && block "git grep -O runs a program: $seg" ;;
    branch|tag) local lists='^(--list|--contains|--no-contains|--merged|--no-merged|--points-at)$' a
      [ "$sub" = branch ] && lists='^(-[avrl]*l[avrl]*|--list|--contains|--no-contains|--merged|--no-merged|--points-at)$'
      for a; do case "$a" in -*) [[ $a =~ ^(-[avrl]+|-n[0-9]*|--all|--remotes|--verbose|--show-current|--column|--no-column|--no-color|--color(=.*)?|--sort=.*|--format=.*)$ || $a =~ $lists ]] \
        || block "git $sub may only list: $seg"
        [ "$sub" = tag ] && [[ $a =~ ^-[^-]*[avr] ]] && block "git tag $a is not a list flag: $seg" ;; esac; done
      for a; do case "$a" in -*) ;; *) has "$lists" "$@" || block "git $sub with a name creates or changes it: $seg" ;; esac; done ;;
    remote) [ "${1:-}" = get-url ] && return 0
      for a; do case "$a" in -v|--verbose) ;; *) block "git remote may only list: $seg" ;; esac; done ;;
    worktree) [ "${1:-}" = list ] || block "git worktree may only list: $seg" ;;
    *) block "git $sub is not read-only: $seg" ;;
  esac; }
while IFS= read -r seg; do   # one segment per ; && || | & or newline
  seg=$(printf '%s' "$seg" | sed -E 's/^[[:space:]({]*//; s/[[:space:])}]*$//')
  [ -z "$seg" ] && continue
  [ -n "$extra" ] && printf '%s' "$seg" | grep -qE "^($extra)([[:space:]]|$)" && continue
  set -- $seg; prog=$1; shift
  case "$prog" in
    *=*) block "leading variable assignment: $seg" ;;
    ls|cat|head|tail|grep|wc|cut|tr|diff|cmp|comm|stat|du|pwd|echo|printf|date|which|test|'['|true|false|basename|dirname|realpath|shasum|nl|cd|column) ;;
    rg) has '^--pre(=|$)' "$@" && block "rg --pre runs a program: $seg" ;;
    file) has '^-[^-]*C|^--com' "$@" && block "file -C writes a file: $seg" ;;
    sort) has '^-[^-]*o|^--o|^--co' "$@" && block "sort -o / --compress-program: $seg" ;;
    find) has '^-(exec|execdir|ok|okdir|delete|fprint|fprint0|fprintf|fls)$' "$@" && block "find action that runs or writes: $seg" ;;
    jq) has '(^|[^[:alnum:]])(env|\$ENV)([^[:alnum:]]|$)' "$@" && block "jq env prints the environment: $seg" ;;
    sed) [ "${1:-}" = -n ] && [[ ${2:-} =~ ^[0-9]+(,([0-9]+|\$))?p$ ]] || block "sed is allowed only as sed -n 'A,Bp' FILE: $seg" ;;
    uniq) n=0; for a; do case "$a" in -*) ;; *) n=$((n+1)) ;; esac; done; [ $n -le 1 ] || block "uniq with an output file: $seg" ;;
    git) gitcheck "$@" ;;
    *) block "'$prog' is not on the read-only list ($extra_var in .claude/harness.env adds role commands): $seg" ;;
  esac
done < <(printf '%s\n' "$flat" | perl -pe 's/[0-9]?>&[0-9]//g; s/(\|\||&&|;|\||&)/\n/g')
exit 0
