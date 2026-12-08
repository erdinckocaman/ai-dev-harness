#!/usr/bin/env bash
# check-routes.sh
#
# Checks that the route files and the routing table of the common tree are
# consistent:
#   - standards/gate-routes.txt (the common routes) and stacks/<stack>/gate-routes.txt
#     (the routes of each Stack) are well formed (format: the header of
#     standards/gate-routes.txt),
#   - each Stack folder has a route file (the gate blocks each edit of a Service
#     whose Stack has none),
#   - every guideline that a route row names exists,
#   - a common route names a guideline of the common tree only, and a route of a
#     Stack names a guideline of its own folder or of the common tree, never one
#     of another Stack,
#   - a '*' row of the common route file names standards/GUIDELINES.md (the gate's
#     base set starts there),
#   - every guidelines/*.md path that standards/GUIDELINES.md names exists,
#   - every file under standards/guidelines/ is named in standards/GUIDELINES.md.
#
# Usage: bash standards/check-routes.sh [harness-root]
# The default root is the parent folder of the folder that holds this script.
# Exit 0 when all checks pass, 1 otherwise. Each problem is one line on stdout,
# as <file>:<line>: <message> where a line number applies, the file named from
# the harness root.
# Runs on the macOS bash 3.2 and the BSD tools, and on the GNU tools.

set -uo pipefail
export LC_ALL=C

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
DIR="$ROOT/standards"
GUIDE="$DIR/GUIDELINES.md"
ROUTE_FILE=gate-routes.txt
# A guideline path from the harness root, of the common tree or of a Stack folder.
NAME_RE='[A-Za-z0-9_-]+'
GUIDELINE_RE="(GUIDELINES\.md|guidelines/$NAME_RE(/$NAME_RE)*\.md)"
COMMON_RE="^standards/$GUIDELINE_RE\$"
STACK_RE="^stacks/[a-z0-9-]+/$GUIDELINE_RE\$"
errors=0

problem() { echo "$1"; errors=$((errors + 1)); }

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# check_route_file <path from the root> <stack name, or empty for the common file>
check_route_file() {
  local rel="$1" stack="$2" file="$ROOT/$1" line n=0 rows=0 base_has_guide=0 stripped where \
    bars pattern guideline reason owner
  if [ ! -f "$file" ]; then
    if [ -n "$stack" ]; then
      problem "$rel not found: each Stack has a route file, or the gate blocks each edit of its Services"
    else
      problem "$rel not found"
    fi
    return
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    stripped="$(trim "$line")"
    case "$stripped" in ''|'#'*) continue ;; esac
    rows=$((rows + 1))
    where="$rel:$n"

    bars="${stripped//[^|]/}"
    if [ "${#bars}" -ne 2 ]; then
      problem "$where: expected 3 fields separated by '|', got $(( ${#bars} + 1 ))"
      continue
    fi
    IFS='|' read -r pattern guideline reason <<< "$stripped"
    pattern="$(trim "$pattern")"
    guideline="$(trim "$guideline")"
    reason="$(trim "$reason")"
    if [ -z "$pattern" ] || [ -z "$guideline" ] || [ -z "$reason" ]; then
      problem "$where: empty field"
      continue
    fi
    case "$pattern" in
      *[[:space:]]*) problem "$where: pattern contains whitespace"; continue ;;
    esac
    if printf '%s' "$guideline" | grep -qE "$STACK_RE"; then
      owner="${guideline#stacks/}"
      owner="${owner%%/*}"
      if [ -z "$stack" ]; then
        problem "$where: a common route names a guideline of the Stack '$owner': a common route names only standards/"
        continue
      fi
      if [ "$owner" != "$stack" ]; then
        problem "$where: a route of the Stack '$stack' names a guideline of the Stack '$owner': name a guideline of stacks/$stack/ or of standards/"
        continue
      fi
    elif ! printf '%s' "$guideline" | grep -qE "$COMMON_RE"; then
      problem "$where: bad guideline path '$guideline' (want standards/GUIDELINES.md, standards/guidelines/<name>.md, stacks/<stack>/GUIDELINES.md or stacks/<stack>/guidelines/<name>.md)"
      continue
    fi
    if [ ! -f "$ROOT/$guideline" ]; then
      problem "$where: $guideline does not exist"
    fi
    if [ "$pattern" = '*' ] && [ "$guideline" = standards/GUIDELINES.md ]; then
      base_has_guide=1
    fi
  done < "$file"

  if [ -z "$stack" ]; then
    [ "$rows" -gt 0 ] || problem "$rel: no route rows"
    [ "$base_has_guide" -eq 1 ] || problem "$rel: no '*' row names standards/GUIDELINES.md"
  fi
}

check_route_file "standards/$ROUTE_FILE" ""
for stack_dir in "$ROOT"/stacks/*/; do
  [ -d "$stack_dir" ] || continue
  stack_dir="${stack_dir%/}"
  check_route_file "stacks/${stack_dir##*/}/$ROUTE_FILE" "${stack_dir##*/}"
done

if [ ! -f "$GUIDE" ]; then
  problem "GUIDELINES.md not found in $DIR"
else
  named="$(grep -oE 'guidelines/[A-Za-z0-9_/-]+\.md' "$GUIDE" | sort -u)"
  for path in $named; do
    [ -f "$DIR/$path" ] || problem "GUIDELINES.md names $path, which does not exist"
  done
  if [ -d "$DIR/guidelines" ]; then
    for path in $(cd "$DIR" && find guidelines -type f -name '*.md' | sort); do
      printf '%s\n' "$named" | grep -qxF "$path" || problem "$path is not named in GUIDELINES.md"
    done
  fi
fi

if [ "$errors" -gt 0 ]; then
  echo "check-routes: $errors problem(s)"
  exit 1
fi
echo "check-routes: OK"
