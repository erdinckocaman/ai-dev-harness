#!/usr/bin/env bash
#
# build — the operation build of the Stack (../../CONTRACT.md, "build"). The entry point
# kit/scripts/build.sh calls it in the source repository; no other caller runs it directly.
#
# Steps:
#   1. Finds uv and the interpreter of TOOLCHAIN (lib/toolchain.sh): uv is the uv on PATH; the
#      interpreter is the one that uv finds for the pin, in its managed interpreters and on PATH.
#      No step downloads an interpreter.
#   2. Makes the environment of the Service, .venv/ at the root, from uv.lock:
#      uv sync --locked. uv installs the project in editable mode and the default dependency
#      groups. --locked never writes uv.lock: a uv.lock that does not match pyproject.toml is a
#      failure, and the environment stays as it was.
#   3. Makes the environment of the check tool of the Stack when it is not current
#      (lib/check-tool.sh).
#   4. Writes the record of the build output (lib/build-output.sh): test and check use it to
#      tell that the build output is missing or stale.
# It makes no distribution file (no wheel, no source archive).
#
# Exit status: 0 built; 1 the build failed (uv.lock does not match pyproject.toml, or a package
# does not install); 3 could not run (no pyproject.toml, no uv.lock, no uv or no interpreter
# that meets the pin). The last line is the result line (lib/stack.sh of the kit).
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/check-tool.sh
source "$MS_KIT_STACK_DIR/scripts/lib/check-tool.sh"
# shellcheck source=lib/build-output.sh
source "$MS_KIT_STACK_DIR/scripts/lib/build-output.sh"

[ $# -eq 0 ] || stack_result build 2 "build takes no argument: $*"
[ -f pyproject.toml ] \
  || stack_result build 3 "no pyproject.toml in $MS_KIT_REPO: the Stack builds one Python project"
[ -f uv.lock ] \
  || stack_result build 3 "no uv.lock in $MS_KIT_REPO: build makes the environment from the lock file only; run uv lock and commit uv.lock"

use_uv build
use_python build

echo "uv sync --locked (the environment .venv/ from uv.lock)"
"$uv" sync --locked --no-python-downloads --python "$python"
status=$?
[ "$status" -eq 0 ] \
  || stack_result build 1 "uv sync --locked exited $status: uv.lock does not match pyproject.toml, or a package did not install (see the lines of uv above)"

check_tool_build \
  || stack_result build 1 "the check tool did not install (see the lines of uv above)"
build_output_write \
  || stack_result build 3 "cannot write the record of the build output $MS_KIT_REPO/$build_output_record_file"
stack_result build 0
