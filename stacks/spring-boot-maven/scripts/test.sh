#!/usr/bin/env bash
#
# test — the operation test of the Stack (../../CONTRACT.md, "test"). The entry point
# kit/scripts/test.sh calls it in the source repository; no caller runs it directly.
#
# Runs Maven in the whole reactor with the JDK and the Maven of TOOLCHAIN (lib/toolchain.sh).
# The reactor build compiles each module, so a test never runs against a stale jar of a sibling
# module.
#   - No selector: `mvn verify`, the full suite. The tests of the Maven Surefire plugin, and the
#     tests of the Maven Failsafe plugin (*IT) when the service uses it. A plugin that the build
#     of the service binds before verify (an enforcer, a coverage check) can fail the run, also
#     when each test passed: the output names the Maven error, and the totals show the tests.
#   - Selectors: `mvn test -Dtest=<filter>`. Surefire runs each selected class, also an *IT class
#     of Failsafe: -Dtest overrides the includes of Surefire. The phases after test (package,
#     pre-integration-test) do not run. A module with no selected test passes.
# A selector is <Class>[#<method>]: the simple name of a test class, or a pattern of Surefire
# (OrderTest, Order*Test, 'OrderTest#cancel*'). A selector has no comma and no space, and does
# not start with -.
#
# Then it reads the XML reports that this run wrote (target/surefire-reports and
# target/failsafe-reports of each module), prints one line for each top-level class (tests,
# failures, errors, skipped) and the failed tests, and ends with the total line of the kit
# helper stack_test_result. It does not trust the console output of the plugins:
#   - Surefire prints "Tests run: 0" for the outer class of @Nested classes, and labels the real
#     counts with the @DisplayName of the nested classes. The <testsuite> totals of the XML
#     report are correct.
#   - A bare -Dtest=Foo runs the @Nested classes of Foo, but only while no filter entry names a
#     method (Foo#m). Each entry is therefore paired with Foo$* (Foo$*#m). A prefix pattern
#     (Foo*) is not used, because it also matches other classes, such as FooBarTest. Verified on
#     Surefire 3.5.
#   - With -Dsurefire.failIfNoSpecifiedTests=false, an unknown class passes with no test. Zero
#     tests is a failure (stack_test_result).
# Skipped tests are in the total line: a Testcontainers test skips without Docker.
#
# Exit status: 0 the tests passed; 1 a test failed, the build failed, or zero tests ran; 2 a
# selector of the wrong form; 3 could not run (no pom.xml, no JDK or no Maven that meets the
# pin). The full Maven log goes to a temp file; the output names it.
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/maven-log.sh
source "$MS_KIT_STACK_DIR/scripts/lib/maven-log.sh"

for selector in "$@"; do
  case "$selector" in
    ''|-*|*,*|*[[:space:]]*)
      stack_result test 2 "not a selector: '$selector'. The form: <Class>[#<method>], one selector for each argument"
      ;;
  esac
done
[ -f pom.xml ] || stack_result test 3 "no pom.xml in $MS_KIT_REPO: the Stack tests a Maven reactor"

use_jdk test
use_maven test

# --- The filter -------------------------------------------------------------------------------

if [ $# -eq 0 ]; then
  mvn_args=(-B --no-transfer-progress verify)
else
  mvn_args=(-B --no-transfer-progress test)
  patterns=()
  for entry in "$@"; do
    case "$entry" in
      *\$*) patterns+=("$entry") ;;
      *#*)  patterns+=("$entry" "${entry%%#*}\$*#${entry#*#}") ;;
      *)    patterns+=("$entry" "$entry\$*") ;;
    esac
  done
  filter="$(IFS=,; printf '%s' "${patterns[*]}")"
  mvn_args+=("-Dtest=$filter" -Dsurefire.failIfNoSpecifiedTests=false)
fi

# --- Run --------------------------------------------------------------------------------------

log="$(maven_log_file test)"
# The reports of this run are the reports newer than the marker.
tmp_dir="${TMPDIR:-/tmp}"
marker="$(mktemp "${tmp_dir%/}/test-start.XXXXXX")"
# The reports are matched by their time against the marker; avoid a tie in the same second.
sleep 1

echo "mvn ${mvn_args[*]} (full log: $log)"
mvn "${mvn_args[@]}" > "$log" 2>&1
mvn_status=$?

# --- The reports of this run ------------------------------------------------------------------

# suite_attr <report> <attribute> — one attribute of the <testsuite> element of an XML report.
suite_attr() {
  sed -n '/<testsuite[[:space:]]/{
s/.*<testsuite[^>]*[[:space:]]'"$2"'="\([^"]*\)".*/\1/p
q
}' "$1"
}

# read_counts <report> — sets class_tests, class_failures, class_errors and class_skipped from
# the <testsuite> element; could not run (exit 3) when a count is not a number.
read_counts() {
  local attribute value
  for attribute in tests failures errors skipped; do
    value="$(suite_attr "$1" "$attribute")"
    case "$value" in
      ''|*[!0123456789]*) stack_result test 3 "cannot read the count '$attribute' of the report $1" ;;
    esac
    printf -v "class_$attribute" '%s' "$value"
  done
}

tests=0 failures=0 errors=0 skipped=0
echo
printf '%-7s %-6s %-6s %-7s %s\n' TESTS FAIL ERROR SKIPPED CLASS
while IFS= read -r report; do
  [ -n "$report" ] || continue
  read_counts "$report"
  class="$(suite_attr "$report" name)"
  printf '%-7s %-6s %-6s %-7s %s\n' "$class_tests" "$class_failures" "$class_errors" \
    "$class_skipped" "${class##*.}"
  tests=$((tests + class_tests)); failures=$((failures + class_failures))
  errors=$((errors + class_errors)); skipped=$((skipped + class_skipped))

  # For a nested test, classname holds the @DisplayName of the @Nested class.
  awk '
    /<testcase / {
      name = $0; sub(/.*<testcase[^>]*[ \t]name="/, "", name); sub(/".*/, "", name)
      cls = $0;  sub(/.*[ \t]classname="/, "", cls);           sub(/".*/, "", cls)
    }
    /<(failure|error)[ >]/ { kind = ($0 ~ /<failure/) ? "FAILED " : "ERROR  "; print "  " kind cls " > " name }
  ' "$report"
done <<EOF
$(find . \( -path '*/target/surefire-reports/TEST-*.xml' -o -path '*/target/failsafe-reports/TEST-*.xml' \) \
  -newer "$marker" | sort)
EOF
rm -f "$marker"
echo

if [ "$skipped" -gt 0 ]; then
  echo "note: skipped is not a pass. A Testcontainers test skips without Docker."
fi
if [ "$mvn_status" -ne 0 ]; then
  echo "mvn exited $mvn_status. The error lines of the Maven log:"
  maven_log_errors "$log"
fi
stack_test_result "$mvn_status" "$tests" "$failures" "$errors" "$skipped"
