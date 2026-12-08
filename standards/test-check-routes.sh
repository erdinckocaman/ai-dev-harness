#!/usr/bin/env bash
# test-check-routes.sh
#
# Tests standards/check-routes.sh at its outer seam: the exit status and the
# output for a given harness tree. Each case builds a small tree in a temp folder
# (a common tree in standards/ and fixture Stacks in stacks/), runs the check
# against it, and asserts pass or fail plus a fragment of the message. The last
# case runs the check against the real tree of this repository.
#
# Run: bash standards/test-check-routes.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$SCRIPT_DIR/check-routes.sh"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/test-check-routes.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

failures=0
cases=0

# A minimal valid tree: a routing file that names both common guideline files, a
# common route file with the base rows, and two fixture Stacks. stack-one routes to a
# guideline of its own folder and to one of the common tree; stack-two has one row.
make_valid() {
  local dir="$1"
  mkdir -p "$dir/standards/guidelines" "$dir/stacks/stack-one/guidelines" "$dir/stacks/stack-two/guidelines"
  printf '# Guide\n\n| When | Read |\n|---|---|\n| Any task | `guidelines/core.md` |\n| Tests | `guidelines/tests.md` |\n' > "$dir/standards/GUIDELINES.md"
  printf '# Core\n' > "$dir/standards/guidelines/core.md"
  printf '# Tests\n' > "$dir/standards/guidelines/tests.md"
  printf '# One\n' > "$dir/stacks/stack-one/guidelines/one.md"
  printf '# Two\n' > "$dir/stacks/stack-two/guidelines/two.md"
  cat > "$dir/standards/gate-routes.txt" <<'ROUTES'
# pattern | guideline | reason

*      | standards/GUIDELINES.md       | the routing table
*      | standards/guidelines/core.md  | where every task starts
ROUTES
  cat > "$dir/stacks/stack-one/gate-routes.txt" <<'ROUTES'
# The routes of stack-one.
*.one      | stacks/stack-one/guidelines/one.md  | you are editing a .one file
*/tests/*  | standards/guidelines/tests.md       | you are editing a test
ROUTES
  cat > "$dir/stacks/stack-two/gate-routes.txt" <<'ROUTES'
*.two | stacks/stack-two/guidelines/two.md | you are editing a .two file
ROUTES
}

# expect <name> <pass|fail> <message fragment or empty> <dir>
expect() {
  local name="$1" want="$2" fragment="$3" dir="$4" out status
  cases=$((cases + 1))
  out="$(bash "$CHECK" "$dir" 2>&1)"
  status=$?
  if [ "$want" = pass ] && [ "$status" -ne 0 ]; then
    echo "FAIL $name: expected pass, got exit $status"; echo "$out" | sed 's/^/    /'
    failures=$((failures + 1)); return
  fi
  if [ "$want" = fail ] && [ "$status" -eq 0 ]; then
    echo "FAIL $name: expected fail, got exit 0"; echo "$out" | sed 's/^/    /'
    failures=$((failures + 1)); return
  fi
  if [ -n "$fragment" ] && ! printf '%s' "$out" | grep -qF -- "$fragment"; then
    echo "FAIL $name: output lacks '$fragment'"; echo "$out" | sed 's/^/    /'
    failures=$((failures + 1)); return
  fi
  echo "ok   $name"
}

case_dir() { local d="$WORK/$1"; make_valid "$d"; echo "$d"; }

d="$(case_dir valid)"
expect "valid tree passes; comments and blank lines are skipped" pass "" "$d"

# The common route file.
d="$(case_dir missing-guideline)"
echo '*.sql | standards/guidelines/sql.md | you are editing a .sql file' >> "$d/standards/gate-routes.txt"
expect "row naming a missing guideline fails with file and line" fail "standards/gate-routes.txt:5: standards/guidelines/sql.md does not exist" "$d"

d="$(case_dir two-fields)"
echo '*.sql | standards/guidelines/core.md' >> "$d/standards/gate-routes.txt"
expect "row with two fields fails" fail "standards/gate-routes.txt:5: expected 3 fields" "$d"

d="$(case_dir four-fields)"
echo '*.sql | standards/guidelines/core.md | reason | extra' >> "$d/standards/gate-routes.txt"
expect "row with four fields fails" fail "standards/gate-routes.txt:5: expected 3 fields" "$d"

d="$(case_dir empty-reason)"
echo '*.sql | standards/guidelines/core.md |   ' >> "$d/standards/gate-routes.txt"
expect "row with an empty reason fails" fail "standards/gate-routes.txt:5: empty field" "$d"

d="$(case_dir space-in-pattern)"
echo '*.s ql | standards/guidelines/core.md | reason' >> "$d/standards/gate-routes.txt"
expect "pattern with whitespace fails" fail "standards/gate-routes.txt:5: pattern contains whitespace" "$d"

d="$(case_dir escaping-path)"
echo '*.sql | standards/guidelines/../../etc.md | reason' >> "$d/standards/gate-routes.txt"
expect "guideline path that leaves the tree fails" fail "standards/gate-routes.txt:5: bad guideline path" "$d"

d="$(case_dir old-path-form)"
echo '*.sql | guidelines/core.md | reason' >> "$d/standards/gate-routes.txt"
expect "guideline path that does not start at the harness root fails" fail "standards/gate-routes.txt:5: bad guideline path" "$d"

d="$(case_dir common-names-stack)"
echo '*.one | stacks/stack-one/guidelines/one.md | reason' >> "$d/standards/gate-routes.txt"
expect "common route naming a guideline of a Stack fails" fail "standards/gate-routes.txt:5: a common route names a guideline of the Stack 'stack-one'" "$d"

d="$(case_dir no-base)"
sed -i.bak '/GUIDELINES\.md/d' "$d/standards/gate-routes.txt"
expect "common route file without a base row for GUIDELINES.md fails" fail "no '*' row names standards/GUIDELINES.md" "$d"

d="$(case_dir no-route-file)"
rm "$d/standards/gate-routes.txt"
expect "missing common route file fails" fail "standards/gate-routes.txt not found" "$d"

# The route file of each Stack.
d="$(case_dir stack-missing-guideline)"
echo '*.one | stacks/stack-one/guidelines/gone.md | reason' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row naming a missing guideline of its folder fails" fail "stacks/stack-one/gate-routes.txt:4: stacks/stack-one/guidelines/gone.md does not exist" "$d"

d="$(case_dir stack-missing-common)"
echo '*.one | standards/guidelines/gone.md | reason' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row naming a missing guideline of the common tree fails" fail "stacks/stack-one/gate-routes.txt:4: standards/guidelines/gone.md does not exist" "$d"

d="$(case_dir stack-names-other)"
echo '*.one | stacks/stack-two/guidelines/two.md | reason' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row naming a guideline of another Stack fails" fail "stacks/stack-one/gate-routes.txt:4: a route of the Stack 'stack-one' names a guideline of the Stack 'stack-two'" "$d"

d="$(case_dir stack-two-fields)"
echo '*.one | stacks/stack-one/guidelines/one.md' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row with two fields fails" fail "stacks/stack-one/gate-routes.txt:4: expected 3 fields" "$d"

d="$(case_dir stack-bad-path)"
echo '*.one | guidelines/one.md | reason' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row with a path that does not start at the harness root fails" fail "stacks/stack-one/gate-routes.txt:4: bad guideline path" "$d"

d="$(case_dir stack-no-route-file)"
rm "$d/stacks/stack-two/gate-routes.txt"
expect "Stack with no route file fails" fail "stacks/stack-two/gate-routes.txt not found" "$d"

d="$(case_dir stack-no-rows)"
printf '# No path-certain route yet.\n' > "$d/stacks/stack-two/gate-routes.txt"
expect "Stack route file with no rows passes" pass "" "$d"

d="$(case_dir stack-base-row)"
printf '# Stack\n' > "$d/stacks/stack-one/GUIDELINES.md"
echo '* | stacks/stack-one/GUIDELINES.md | the routing table of the Stack' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row naming the GUIDELINES.md of its folder passes" pass "" "$d"

# The routing table of the common tree.
d="$(case_dir table-names-missing)"
printf '| Kafka | `guidelines/kafka.md` |\n' >> "$d/standards/GUIDELINES.md"
expect "GUIDELINES.md naming a missing file fails" fail "GUIDELINES.md names guidelines/kafka.md, which does not exist" "$d"

d="$(case_dir orphan)"
printf '# Orphan\n' > "$d/standards/guidelines/orphan.md"
expect "guideline file that GUIDELINES.md never names fails" fail "guidelines/orphan.md is not named in GUIDELINES.md" "$d"

expect "the real tree of this repository passes" pass "" "$(cd "$SCRIPT_DIR/.." && pwd)"

echo
echo "$((cases - failures))/$cases passed"
[ "$failures" -eq 0 ]
