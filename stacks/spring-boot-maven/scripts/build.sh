#!/usr/bin/env bash
#
# build — the operation build of the Stack (../../CONTRACT.md, "build"). The entry point
# kit/scripts/build.sh calls it in the source repository; no caller runs it directly.
#
# Runs `mvn clean install -DskipTests` with the JDK and the Maven of TOOLCHAIN
# (lib/toolchain.sh). That compiles the main and the test sources of each module, and installs
# each module in the local Maven repository: check needs the compiled classes, test the
# compiled tests, and start the jars of the sibling modules. The full Maven log goes to a temp
# file; the output names it, and on a failure it shows the error lines.
#
# Exit status: 0 built; 1 the build failed; 3 could not run (no pom.xml, no JDK or no Maven
# that meets the pin). The last line is the result line (lib/stack.sh of the kit).
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"

[ $# -eq 0 ] || stack_result build 2 "build takes no argument: $*"
[ -f pom.xml ] || stack_result build 3 "no pom.xml in $MS_KIT_REPO: the Stack builds a Maven reactor"

use_jdk build
use_maven build

tmp_dir="${TMPDIR:-/tmp}"
log="$(mktemp "${tmp_dir%/}/build.XXXXXX")"
echo "mvn -B clean install -DskipTests (full log: $log)"
mvn -B --no-transfer-progress clean install -DskipTests > "$log" 2>&1
status=$?
[ "$status" -ne 0 ] || stack_result build 0

echo
echo "The error lines of the Maven log:"
errors="$(grep -E '^\[ERROR\]' "$log" \
  | grep -vE '^\[ERROR\] *$|Re-run Maven|full stack trace|Help 1|For more information|^\[ERROR\] -> ')"
if [ -n "$errors" ]; then
  printf '%s\n' "$errors" | head -n 30
else
  tail -n 30 "$log"
fi
stack_result build 1 "mvn exited $status (full log: $log)"
