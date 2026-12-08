#!/usr/bin/env bash
# Tests the routes of this Stack (gate-routes.txt in this Stack folder) through the standards
# gate, hooks/standards-gate.sh: for each kind of path of a Service of this Stack, a cold edit
# is blocked and names exactly the guidelines that the common routes and the routes of this
# Stack require, and the edit is allowed once those guidelines are read.
#
# The test builds a throwaway harness: a copy of the gate, of the service.env library, of
# standards/, and of the route file and the guidelines of each Stack folder, with one project
# whose STACK names this Stack. The test also writes a stub Stack into the copy, with routes that
# match each path, and a project of its own. Thus the copy holds the guidelines of another Stack
# also when this Stack is the only Stack folder, and each case asserts that the gate does not
# demand them. The behavior of the gate itself (two Stacks, the fail-closed
# cases, what counts as a read) is tested in hooks/test-standards-gate.sh.
#
# Usage: bash <this file>
# Needs python3 (the gate) and the BSD or GNU tools; no JDK and no Maven.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
root="$(cd "$stack_dir/../.." && pwd -P)"

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
export TMPDIR="$SANDBOX/tmp"
export HOME="$SANDBOX/home"
mkdir -p "$TMPDIR" "$HOME"
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR

H="$SANDBOX/harness"
mkdir -p "$H/hooks" "$H/kit/scripts/lib" "$H/projects/svc"
cp "$root/hooks/standards-gate.sh" "$H/hooks/"
cp "$root/kit/scripts/lib/service-env.sh" "$H/kit/scripts/lib/"
cp -R "$root/standards" "$H/standards"
for each_dir in "$root"/stacks/*/; do
  each_dir="${each_dir%/}"
  [ -f "$each_dir/manifest.env" ] || continue
  each="$H/stacks/${each_dir##*/}"
  mkdir -p "$each"
  [ ! -f "$each_dir/gate-routes.txt" ] || cp "$each_dir/gate-routes.txt" "$each/"
  [ ! -f "$each_dir/GUIDELINES.md" ] || cp "$each_dir/GUIDELINES.md" "$each/"
  [ ! -d "$each_dir/guidelines" ] || cp -R "$each_dir/guidelines" "$each/guidelines"
done
REPO="$SANDBOX/src/orders-service"
mkdir -p "$REPO"
printf 'STACK=%s\nSOURCE_REPO=%s\n' "$stack" "$REPO" > "$H/projects/svc/service.env"
GATE="$H/hooks/standards-gate.sh"

# A stub Stack that the test writes into the copy, with a service of its own. Its routes match
# each path. The copy thus holds the guidelines of another Stack also when this Stack is the only
# Stack folder of the harness.
other="stub-other-stack"
while [ -e "$H/stacks/$other" ]; do other="$other-x"; done
mkdir -p "$H/stacks/$other/guidelines" "$H/projects/other-svc"
printf '# The routing table of the stub Stack\n' > "$H/stacks/$other/GUIDELINES.md"
printf '# A rule of the stub Stack\n' > "$H/stacks/$other/guidelines/stub-rule.md"
{
  printf '* | stacks/%s/GUIDELINES.md | the routing table of the stub Stack\n' "$other"
  printf '* | stacks/%s/guidelines/stub-rule.md | each file of a service of the stub Stack\n' "$other"
} > "$H/stacks/$other/gate-routes.txt"
OTHER_GUIDELINES="stacks/$other/GUIDELINES.md stacks/$other/guidelines/stub-rule.md"
OTHER_REPO="$SANDBOX/src/other-service"
mkdir -p "$OTHER_REPO"
printf 'STACK=%s\nSOURCE_REPO=%s\n' "$other" "$OTHER_REPO" > "$H/projects/other-svc/service.env"

# Each guideline of the copy, of the common tree and of each Stack, as its path from the
# harness root.
ALL_GUIDELINES="$(cd "$H" && find standards stacks -type f \( -path '*/guidelines/*.md' -o -name GUIDELINES.md \) | sort)"

pass=0
fail=0
report() {
  if [ "$1" = ok ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

last_code=0
last_stderr=""
run_gate() {
  local mode="$1" payload="$2" err="$SANDBOX/stderr.out"
  last_code=0
  (cd "$SANDBOX" && printf '%s' "$payload" | bash "$GATE" "$mode" 2>"$err" >/dev/null) || last_code=$?
  last_stderr="$(cat "$err")"
}
edit_file() {
  run_gate pre "$(printf '{"session_id":"%s","tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$1" "$2")"
}
record_read() {
  run_gate post "$(printf '{"session_id":"%s","cwd":"%s","tool_name":"Read","tool_input":{"file_path":"%s/%s"}}' "$1" "$H" "$H" "$2")"
}

# check_kind <label> <session> <path> <required guidelines, space separated>
check_kind() {
  local label="$1" session="$2" path="$3" required="$4" g last=""
  edit_file "$session" "$path"
  if [ "$last_code" = 2 ]; then report ok "$label: cold edit is blocked"; else report fail "$label: cold edit is blocked" "exit $last_code"; fi
  for g in $ALL_GUIDELINES; do
    case " $required " in
      *" $g "*)
        if printf '%s' "$last_stderr" | grep -qF -- "$H/$g"; then report ok "$label: names $g"
        else report fail "$label: names $g" "$last_stderr"; fi
        ;;
      *)
        if printf '%s' "$last_stderr" | grep -qF -- "$H/$g"; then report fail "$label: does not demand $g" "$last_stderr"
        else report ok "$label: does not demand $g"; fi
        ;;
    esac
  done
  for g in $required; do record_read "$session" "$g"; done
  edit_file "$session" "$path"
  if [ "$last_code" = 0 ]; then report ok "$label: allowed once the routed set is read"; else report fail "$label: allowed once the routed set is read" "exit $last_code: $last_stderr"; fi
}

# The guard: the stub Stack is live. An edit of a service of the stub Stack is blocked and
# names the guidelines of the stub, so that "does not demand" is a real check of the rule "the
# gate applies only the routes of the Stack of the service".
edit_file s0 "$OTHER_REPO/any/file.txt"
for g in $OTHER_GUIDELINES; do
  if [ "$last_code" = 2 ] && printf '%s' "$last_stderr" | grep -qF -- "$H/$g"; then
    report ok "the stub Stack is live: an edit of its service names $g"
  else
    report fail "the stub Stack is live: an edit of its service names $g" "exit $last_code: $last_stderr"
  fi
done

# The base set: the common base rows and the routing table of this Stack.
BASE="standards/GUIDELINES.md standards/guidelines/core-principles.md stacks/$stack/GUIDELINES.md"
OWN="stacks/$stack/guidelines"
JAVA="$OWN/java-coding-conventions.md"
STRUCTURE="$OWN/project-structure.md"
# A kind of change with a guideline in both layers routes to both.
TESTING="standards/guidelines/testing-strategy.md $OWN/testing-strategy.md standards/guidelines/unit-testing.md $OWN/unit-testing.md $OWN/integration-testing.md"
DB="standards/guidelines/database-and-migrations.md $OWN/database-and-flyway.md"

check_kind "main java" k1 "$REPO/orders-core/src/main/java/com/example/orders/web/OrderController.java" "$BASE $JAVA $STRUCTURE"
check_kind "test java" k2 "$REPO/src/test/java/com/example/orders/service/OrderServiceTest.java" "$BASE $JAVA $TESTING"
check_kind "test-named class under main" k3 "$REPO/src/main/java/com/example/FakeClockIT.java" "$BASE $JAVA $STRUCTURE"
check_kind "plain sql" k4 "$REPO/src/test/resources/seed-data.sql" "$BASE $DB"
check_kind "migration" k5 "$REPO/src/main/resources/db/migration/V202610081200__create_orders.sql" "$BASE $DB"
check_kind "pom" k6 "$REPO/orders-core/pom.xml" "$BASE $STRUCTURE"
check_kind "application config" k7 "$REPO/src/main/resources/application-dev.yml" "$BASE $STRUCTURE"
check_kind "other file" k8 "$REPO/README.md" "$BASE"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
