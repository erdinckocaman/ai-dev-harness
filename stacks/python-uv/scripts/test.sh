#!/usr/bin/env bash
#
# test — the operation test of the Stack (../../CONTRACT.md, "test"). The entry point
# kit/scripts/test.sh calls it in the source repository; no caller runs it directly.
#
# Runs pytest in the environment of the Service, .venv/ at the root, that build made:
# .venv/bin/pytest, with the working folder at the root of the repository. test never builds and
# never changes the environment: it runs no uv sync and no uv run.
#
# Steps:
#   1. Finds uv and the interpreter of TOOLCHAIN (lib/toolchain.sh), so that a missing tool and a
#      tool that does not meet its pin stop test with exit 3.
#   2. Requires the build output (lib/build-output.sh): with no build output, or with stale build
#      output (pyproject.toml or uv.lock changed after the last build), test exits 3 and names
#      build.sh. A changed source file needs no new build: the project is installed in editable
#      mode.
#   3. Runs pytest with an XML report (JUnit) in a temp file. The configuration of pytest in the
#      repository (pytest.ini, [tool.pytest] of pyproject.toml, conftest.py) belongs to the
#      Service and stays in effect. PYTEST_ADDOPTS of the caller has no effect.
#   4. Reads the report with the interpreter of TOOLCHAIN: one line for each test module or class
#      (tests, failures, errors, skipped), and the failed tests. The kit helper stack_test_result
#      prints the total line.
#
# A selector is a pytest node ID: a path in the repository, relative to its root, with an optional
# test name after :: (tests/test_text.py, tests/test_text.py::test_slug,
# tests/test_text.py::TestSlug::test_empty, tests/test_text.py::test_split[a-b]). One selector for
# each argument. A selector is not empty, and does not start with - (an option) or @ (a file of
# pytest arguments, pytest 8.2 and later): so no option of the caller reaches pytest. "--" does
# not protect an argument: pytest reads an option also after it. With no selector, pytest runs the
# full suite that the configuration of the Service states.
#
# Exit status: 0 the tests passed; 1 a test failed or erred, a collection error (for example an
# import error in a test module), or zero tests ran (no test, a selector with no match or a path
# that does not exist, each test skipped); 2 a selector of the wrong form; 3 could not run (no
# pyproject.toml, no uv or no interpreter that meets the pin, no build output or stale build
# output, no pytest in the environment, an internal error of pytest, a usage error of pytest that
# no selector causes: a wrong option in the configuration of pytest, a plugin that cannot be
# found, a conftest.py that does not import).
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/build-output.sh
source "$MS_KIT_STACK_DIR/scripts/lib/build-output.sh"

for selector in "$@"; do
  case "$selector" in
    ''|-*|@*)
      stack_result test 2 "not a selector: '$selector'. The form: <path>[::<name>], a pytest node ID; one selector for each argument"
      ;;
  esac
done
[ -f pyproject.toml ] \
  || stack_result test 3 "no pyproject.toml in $MS_KIT_REPO: the Stack tests one Python project"

use_uv test
use_python test
build_output_require test

# No Python process of test writes bytecode: test leaves the environment and the repository as
# they were. -I ignores this variable: each python -I of this script also gets -B.
export PYTHONDONTWRITEBYTECODE=1
pytest=".venv/bin/pytest"
pytest_version="$(.venv/bin/python -I -B -c 'import pytest; print(pytest.__version__)' 2>/dev/null)"
[ -x "$pytest" ] && [ -n "$pytest_version" ] \
  || stack_result test 3 "no pytest in the environment of the Service: add pytest to a dependency group that uv installs by default (the group dev), then run uv lock and build.sh"
echo "pytest $pytest_version: $MS_KIT_REPO/$pytest"

# --- Run --------------------------------------------------------------------------------------

unset PYTEST_ADDOPTS
tmp_dir="${TMPDIR:-/tmp}"
report="$(mktemp "${tmp_dir%/}/test-report.XXXXXX")" \
  || stack_result test 3 "cannot make a temp file for the XML report"
trap 'rm -f "$report"' EXIT
# An empty file is no report: pytest writes it again.
rm -f "$report"

echo "pytest $* (the XML report: $report)"
"$pytest" --junitxml="$report" "$@"
pytest_status=$?

case "$pytest_status" in
  0|1|2|4|5|6) ;;
  3) stack_result test 3 "pytest exited 3: an internal error of pytest (see the INTERNALERROR lines above)" ;;
  *) stack_result test 3 "pytest exited $pytest_status: it did not end normally" ;;
esac

# pytest exits 4, a usage error, for a selector with no match (also a path that does not exist),
# and for a usage error that no selector causes: a wrong option or value in the configuration of
# pytest, a plugin that cannot be found, a conftest.py that does not import. A selector with no
# match needs a selector, and pytest finds it after the start of the run, so the XML report
# exists. Each other exit 4 is could not run. With a selector and a report, test cannot tell the
# two apart: it reads a selector with no match, a failure with zero tests (never a pass).
if [ "$pytest_status" -eq 4 ] && { [ $# -eq 0 ] || [ ! -s "$report" ]; }; then
  stack_result test 3 "pytest exited 4: a usage error that no selector causes (a wrong option or value in the configuration of pytest of the Service, a plugin that cannot be found, or a conftest.py that does not import; see the lines above)"
fi

# --- The report -------------------------------------------------------------------------------

if [ ! -s "$report" ]; then
  [ "$pytest_status" -ne 0 ] \
    || stack_result test 3 "pytest wrote no XML report: does the configuration of the Service turn off the plugin junitxml?"
  echo "pytest exited $pytest_status before the tests, with no report (see the lines above)."
  stack_test_result "$pytest_status" 0 0 0 0
fi

# The interpreter of TOOLCHAIN reads the report, with -I: no file of the repository is imported.
# It prints one line for each test module or class, a line for each failed test, and last the
# totals: "totals <tests> <failures> <errors> <skipped>".
summary="$("$python" -I -B - "$report" <<'PY'
import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
suites = [root] if root.tag == "testsuite" else root.findall("testsuite")
totals = [0, 0, 0, 0]
rows = {}
failed = []
for suite in suites:
    for i, key in enumerate(("tests", "failures", "errors", "skipped")):
        totals[i] += int(suite.get(key, "0"))
    for case in suite.iter("testcase"):
        group = case.get("classname") or case.get("name", "")
        row = rows.setdefault(group, [0, 0, 0, 0])
        row[0] += 1
        name = case.get("name", "")
        place = group + "::" + name if case.get("classname") else group
        if case.find("failure") is not None:
            row[1] += 1
            failed.append("  FAILED " + place)
        if case.find("error") is not None:
            row[2] += 1
            failed.append("  ERROR  " + place)
        if case.find("skipped") is not None:
            row[3] += 1
print("%-7s %-6s %-6s %-7s %s" % ("TESTS", "FAIL", "ERROR", "SKIPPED", "MODULE"))
for group, row in rows.items():
    print("%-7d %-6d %-6d %-7d %s" % (row[0], row[1], row[2], row[3], group))
for line in failed:
    print(line)
print("totals %d %d %d %d" % tuple(totals))
PY
)" || stack_result test 3 "cannot read the XML report of pytest: $report"

echo
printf '%s\n' "$summary" | sed '$d'
echo
read -r _ tests failures errors skipped <<EOF
$(printf '%s\n' "$summary" | tail -n 1)
EOF
if [ "${skipped:-0}" != 0 ]; then
  echo "note: skipped is not a pass."
fi
[ "$pytest_status" -eq 0 ] || echo "pytest exited $pytest_status."
stack_test_result "$pytest_status" "${tests:-}" "${failures:-}" "${errors:-}" "${skipped:-}"
