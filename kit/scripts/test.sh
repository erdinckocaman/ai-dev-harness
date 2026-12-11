#!/usr/bin/env bash
#
# test.sh — run the full test suite of a service, or the selected tests.
#
# The neutral entry point of the operation `test` of the Stack contract (stacks/CONTRACT.md).
# It reads STACK in the service.env of the project and runs the test script of that Stack
# (lib/entry.sh) with the selectors. The form of a selector belongs to the Stack. It names no
# build tool.
#
# The output ends with the total line, in one fixed form for each Stack:
#   test: <passed|failed>: tests <n>, failures <n>, errors <n>, skipped <n>
#
# This script lives in the workspace, not in the code repo. Runs on bash 3.2.
#
# Usage:
#   test.sh [--project <name>] [--repo <path>] [--] [<selector>...]
#
# Exit status: 0 the tests passed (one test or more ran); 1 a test failed, the run failed, or
# zero tests ran; 2 usage error; 3 could not run (a missing tool, a tool that does not meet its
# pin, a broken Stack, another contract version). A status of the Stack script reaches the
# caller unchanged.

set -uo pipefail

# shellcheck source=lib/entry.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/entry.sh"

usage() {
  cat <<'EOF'
Usage:
  test.sh [--project <name>] [--repo <path>] [--] [<selector>...]

  <selector> Selects tests; the form belongs to the Stack of the service
             (stacks/<stack>/, "test" in stacks/CONTRACT.md). With no selector, the full
             test suite runs. Put a selector that starts with - after --.
  --project  The service project (a folder under projects/, with a service.env).
             Default: the project the working directory is in.
  --repo     The source repository. Without --repo: the path of HARNESS_SOURCE_REPO when its
             value <project>:<path> names this project, else SOURCE_REPO of the project's
             service.env.

Runs the tests with the test operation of the service's Stack (STACK in service.env). The
output ends with the total line:
  test: <passed|failed>: tests <n>, failures <n>, errors <n>, skipped <n>

Exit: 0 passed, 1 a test failed or zero tests ran, 2 usage error, 3 could not run.
EOF
}

entry_parse "$@"
entry_run test
