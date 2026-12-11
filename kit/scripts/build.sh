#!/usr/bin/env bash
#
# build.sh — build a service: make all that check.sh, the tests and a local start need.
#
# The neutral entry point of the operation `build` of the Stack contract
# (stacks/CONTRACT.md). It reads STACK in the service.env of the project and runs the build
# script of that Stack (lib/entry.sh). It names no build tool.
#
# This script lives in the workspace, not in the code repo. Runs on bash 3.2.
#
# Usage:
#   build.sh [--project <name>] [--repo <path>]
#
# Exit status: 0 built; 1 the build failed; 2 usage error; 3 could not run (a missing tool, a
# broken Stack, another contract version). A status of the Stack script reaches the caller
# unchanged.

set -uo pipefail

# shellcheck source=lib/entry.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/entry.sh"

usage() {
  cat <<'EOF'
Usage:
  build.sh [--project <name>] [--repo <path>]

  --project  The service project (a folder under projects/, with a service.env).
             Default: the project the working directory is in.
  --repo     The source repository. Without --repo: the path of HARNESS_SOURCE_REPO when its
             value <project>:<path> names this project, else SOURCE_REPO of the project's
             service.env.

Builds the service with the build operation of its Stack (STACK in service.env).

Exit: 0 built, 1 the build failed, 2 usage error, 3 could not run.
EOF
}

entry_parse "$@"
entry_no_args
entry_run build
