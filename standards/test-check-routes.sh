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
# common route file with the base rows, and two fixture Stacks, each with a routing
# table that names its guideline. stack-one routes to a guideline of its own folder and
# to one of the common tree, and its table also names a file of the common tree;
# stack-two has one row. Each guideline holds rule lines with unique rule IDs and the
# tags of its layer.
make_valid() {
  local dir="$1"
  mkdir -p "$dir/standards/guidelines" "$dir/stacks/stack-one/guidelines" "$dir/stacks/stack-two/guidelines"
  printf '# Guide\n\n| When | Read |\n|---|---|\n| Any task | `guidelines/core.md` |\n| Tests | `guidelines/tests.md` |\n' > "$dir/standards/GUIDELINES.md"
  printf '# Core\n\n- **CORE-1** `review` — a rule.\n- **CORE-2** `commit-check` — a rule.\n' > "$dir/standards/guidelines/core.md"
  printf '# Tests\n\n- **TST-1** `review` — a rule.\n' > "$dir/standards/guidelines/tests.md"
  printf '# One\n\n| When | Read |\n|---|---|\n| Tests | `guidelines/one.md`, with `standards/guidelines/tests.md` |\n' > "$dir/stacks/stack-one/GUIDELINES.md"
  printf '# One\n\n- **ONE-1** `stack-check` — a rule.\n- **ONE-3** `review` — a rule; the numbers can have gaps.\n' > "$dir/stacks/stack-one/guidelines/one.md"
  printf '# Two\n\n| When | Read |\n|---|---|\n| Any task | `guidelines/two.md` |\n' > "$dir/stacks/stack-two/GUIDELINES.md"
  printf '# Two\n\n- **TWO-1** `review` — a rule.\n' > "$dir/stacks/stack-two/guidelines/two.md"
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
echo '* | stacks/stack-one/GUIDELINES.md | the routing table of the Stack' >> "$d/stacks/stack-one/gate-routes.txt"
expect "Stack row naming the GUIDELINES.md of its folder passes" pass "" "$d"

# The routing table of the common tree.
d="$(case_dir table-names-missing)"
printf '| Kafka | `guidelines/kafka.md` |\n' >> "$d/standards/GUIDELINES.md"
expect "GUIDELINES.md naming a missing file fails" fail "standards/GUIDELINES.md names guidelines/kafka.md, which does not exist" "$d"

d="$(case_dir orphan)"
printf '# Orphan\n' > "$d/standards/guidelines/orphan.md"
expect "guideline file that GUIDELINES.md never names fails" fail "standards/guidelines/orphan.md is not named in standards/GUIDELINES.md" "$d"

d="$(case_dir no-common-table)"
rm "$d/standards/GUIDELINES.md"
expect "missing common routing table fails" fail "standards/GUIDELINES.md not found" "$d"

# The routing table of each Stack. A path in it starts at the Stack folder.
d="$(case_dir stack-table-names-missing)"
printf '| Kafka | `guidelines/kafka.md` |\n' >> "$d/stacks/stack-one/GUIDELINES.md"
expect "Stack table naming a missing file of its folder fails" fail "stacks/stack-one/GUIDELINES.md names guidelines/kafka.md, which does not exist" "$d"

d="$(case_dir stack-table-names-common-only)"
printf '| Tests | `guidelines/tests.md` |\n' >> "$d/stacks/stack-two/GUIDELINES.md"
expect "Stack table naming a common file as its own fails" fail "stacks/stack-two/GUIDELINES.md names guidelines/tests.md, which does not exist" "$d"

d="$(case_dir stack-table-names-missing-common)"
printf '| Kafka | `guidelines/one.md`, with `standards/guidelines/kafka.md` |\n' >> "$d/stacks/stack-one/GUIDELINES.md"
expect "Stack table naming a missing file of the common tree fails" fail "stacks/stack-one/GUIDELINES.md names standards/guidelines/kafka.md, which does not exist" "$d"

d="$(case_dir stack-orphan)"
printf '# Extra\n' > "$d/stacks/stack-one/guidelines/extra.md"
expect "guideline file of a Stack that its table never names fails" fail "stacks/stack-one/guidelines/extra.md is not named in stacks/stack-one/GUIDELINES.md" "$d"

d="$(case_dir stack-no-table)"
rm "$d/stacks/stack-two/GUIDELINES.md"
expect "Stack with guidelines and no routing table fails" fail "stacks/stack-two/GUIDELINES.md not found: a Stack with guidelines has a routing table" "$d"

d="$(case_dir stack-no-guidelines)"
mkdir -p "$d/stacks/stack-three"
printf '# No route yet.\n' > "$d/stacks/stack-three/gate-routes.txt"
expect "Stack with no guidelines and no routing table passes" pass "" "$d"

# The rule IDs: each ID once in the whole tree.
d="$(case_dir id-twice-common)"
printf -- '- **CORE-1** `review` — the same ID again.\n' >> "$d/standards/guidelines/tests.md"
expect "rule ID twice in the common tree fails" fail "standards/guidelines/tests.md:4: the rule ID CORE-1 is also defined at standards/guidelines/core.md:3" "$d"

d="$(case_dir id-twice-one-file)"
printf -- '- **ONE-1** `review` — the same ID again.\n' >> "$d/stacks/stack-one/guidelines/one.md"
expect "rule ID twice in one file fails" fail "stacks/stack-one/guidelines/one.md:5: the rule ID ONE-1 is also defined at stacks/stack-one/guidelines/one.md:3" "$d"

d="$(case_dir id-twice-common-and-stack)"
printf -- '- **TST-1** `review` — a rule of the common tree, again in a Stack.\n' >> "$d/stacks/stack-two/guidelines/two.md"
expect "rule ID in the common tree and in a Stack fails" fail "stacks/stack-two/guidelines/two.md:4: the rule ID TST-1 is also defined at standards/guidelines/tests.md:3" "$d"

d="$(case_dir id-twice-two-stacks)"
printf -- '- **ONE-1** `stack-check` — a rule of stack-one, again in stack-two.\n' >> "$d/stacks/stack-two/guidelines/two.md"
expect "rule ID in two Stacks fails" fail "stacks/stack-two/guidelines/two.md:4: the rule ID ONE-1 is also defined at stacks/stack-one/guidelines/one.md:3" "$d"

# The check tags: commit-check or review in the common tree, stack-check or review in a Stack.
d="$(case_dir common-stack-tag)"
printf -- '- **CORE-3** `stack-check` — a rule.\n' >> "$d/standards/guidelines/core.md"
expect "rule of the common tree with the tag stack-check fails" fail "standards/guidelines/core.md:5: CORE-3 has the tag 'stack-check': a rule of the common tree has the tag commit-check or review" "$d"

d="$(case_dir stack-commit-tag)"
printf -- '- **ONE-4** `commit-check` — a rule.\n' >> "$d/stacks/stack-one/guidelines/one.md"
expect "rule of a Stack with the tag commit-check fails" fail "stacks/stack-one/guidelines/one.md:5: ONE-4 has the tag 'commit-check': a rule of a Stack has the tag stack-check or review" "$d"

d="$(case_dir stack-tool-tag)"
printf -- '- **ONE-4** `checkstyle` — a rule tagged with the name of a tool.\n' >> "$d/stacks/stack-one/guidelines/one.md"
expect "rule with a tag that names a tool fails" fail "stacks/stack-one/guidelines/one.md:5: ONE-4 has the tag 'checkstyle'" "$d"

d="$(case_dir no-tag)"
printf -- '- **CORE-3** — a rule with no tag.\n' >> "$d/standards/guidelines/core.md"
expect "rule with no check tag fails" fail "standards/guidelines/core.md:5: CORE-3 has no check tag" "$d"

expect "the real tree of this repository passes" pass "" "$(cd "$SCRIPT_DIR/.." && pwd)"

echo
echo "$((cases - failures))/$cases passed"
[ "$failures" -eq 0 ]
