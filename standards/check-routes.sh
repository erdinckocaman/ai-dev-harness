#!/usr/bin/env bash
# check-routes.sh
#
# Checks that the route files, the routing tables and the rules of the two layers
# (the common tree and each Stack) are consistent:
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
#   - every file under standards/guidelines/ is named in standards/GUIDELINES.md,
#   - the same for the routing table of each Stack, stacks/<stack>/GUIDELINES.md: a
#     path in it starts at the Stack folder, and a Stack that has guidelines has a
#     routing table,
#   - no rule ID occurs twice in the whole tree (a rule line starts with - **<ID>**),
#   - each rule has one check tag: commit-check or review in the common tree,
#     stack-check or review in a Stack.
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

# check_table <folder from the root>
# The routing table <folder>/GUIDELINES.md names each guideline of <folder>/guidelines/,
# and each guidelines/<name>.md path that it names exists in <folder>. The table of a
# Stack can also name a file of the common tree, standards/guidelines/<name>.md: that
# file must exist too, but it is not a guideline of the Stack.
check_table() {
  local rel="$1" table="$1/GUIDELINES.md" named common path
  named="$(grep -oE '(^|[^A-Za-z0-9_./-])guidelines/[A-Za-z0-9_/-]+\.md' "$ROOT/$table" \
    | sed -E 's/^[^g]//' | sort -u)"
  for path in $named; do
    [ -f "$ROOT/$rel/$path" ] || problem "$table names $path, which does not exist"
  done
  if [ "$rel" != standards ]; then
    common="$(grep -oE '(^|[^A-Za-z0-9_./-])standards/guidelines/[A-Za-z0-9_/-]+\.md' "$ROOT/$table" \
      | sed -E 's/^[^s]//' | sort -u)"
    for path in $common; do
      [ -f "$ROOT/$path" ] || problem "$table names $path, which does not exist"
    done
  fi
  if [ -d "$ROOT/$rel/guidelines" ]; then
    for path in $(cd "$ROOT/$rel" && find guidelines -type f -name '*.md' | sort); do
      printf '%s\n' "$named" | grep -qxF "$path" || problem "$rel/$path is not named in $table"
    done
  fi
}

if [ ! -f "$GUIDE" ]; then
  problem "standards/GUIDELINES.md not found"
else
  check_table standards
fi
for stack_dir in "$ROOT"/stacks/*/; do
  [ -d "$stack_dir" ] || continue
  stack_dir="${stack_dir%/}"
  rel="stacks/${stack_dir##*/}"
  if [ -f "$stack_dir/GUIDELINES.md" ]; then
    check_table "$rel"
  elif [ -d "$stack_dir/guidelines" ] && [ -n "$(find "$stack_dir/guidelines" -type f -name '*.md')" ]; then
    problem "$rel/GUIDELINES.md not found: a Stack with guidelines has a routing table"
  fi
done

# The rules: each rule ID once in the whole tree, and one check tag of the layer of the
# file. The files of the common tree come first, so a duplicate names the earlier line.
# One awk run reads every file, so a duplicate across two files is found.
guideline_files=()
while IFS= read -r path; do
  guideline_files+=("$path")
done < <(
  cd "$ROOT" || exit
  [ ! -d standards/guidelines ] || find standards/guidelines -type f -name '*.md' | sort
  for stack_dir in stacks/*/guidelines; do
    [ ! -d "$stack_dir" ] || find "$stack_dir" -type f -name '*.md'
  done | sort
)
if [ "${#guideline_files[@]}" -gt 0 ]; then
  if ! findings="$(cd "$ROOT" && awk -v q="'" '
      /^- \*\*[A-Z]+-[0-9]+\*\*/ {
        id = $0; sub(/^- \*\*/, "", id); sub(/\*\*.*/, "", id)
        where = FILENAME ":" FNR
        if (id in seen) print where ": the rule ID " id " is also defined at " seen[id]
        else seen[id] = where
        rest = $0; sub(/^- \*\*[^*]*\*\*[ ]*/, "", rest)
        if (rest !~ /^`[^`]+`/) { print where ": " id " has no check tag"; next }
        tag = rest; sub(/^`/, "", tag); sub(/`.*/, "", tag)
        if (FILENAME ~ /^standards\//) {
          if (tag != "commit-check" && tag != "review")
            print where ": " id " has the tag " q tag q ": a rule of the common tree has the tag commit-check or review"
        } else if (tag != "stack-check" && tag != "review") {
          print where ": " id " has the tag " q tag q ": a rule of a Stack has the tag stack-check or review"
        }
      }' "${guideline_files[@]}")"; then
    problem "the check of the rule IDs and the tags could not run (awk failed)"
  fi
  while IFS= read -r finding; do
    [ -z "$finding" ] || problem "$finding"
  done <<< "$findings"
fi

if [ "$errors" -gt 0 ]; then
  echo "check-routes: $errors problem(s)"
  exit 1
fi
echo "check-routes: OK"
