#!/usr/bin/env bash
#
# build — the operation build of the Stack (../../CONTRACT.md, "build"). The entry point
# kit/scripts/build.sh calls it in the source repository, and so does the start of this Stack
# when the build output is not current; no other caller runs it directly.
#
# Runs `mvn clean install -DskipTests` with the JDK and the Maven of TOOLCHAIN
# (lib/toolchain.sh). That compiles the main and the test sources of each module, and installs
# each module in the local Maven repository: check needs the compiled classes, test the
# compiled tests, and start the jars of the sibling modules. Then it builds the check tools of
# the Stack when they are not current (lib/check-tools.sh): check needs them, and check never
# builds. The full Maven log goes to a temp file; the output names it, and on a failure it shows
# the error lines. After a build that passed, it writes the build stamp (lib/build-stamp.sh):
# start builds only when no stamp is current.
#
# Exit status: 0 built; 1 the build failed; 3 could not run (no pom.xml, no JDK or no Maven
# that meets the pin). The last line is the result line (lib/stack.sh of the kit).
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/maven-log.sh
source "$MS_KIT_STACK_DIR/scripts/lib/maven-log.sh"
# shellcheck source=lib/check-tools.sh
source "$MS_KIT_STACK_DIR/scripts/lib/check-tools.sh"
# shellcheck source=lib/build-stamp.sh
source "$MS_KIT_STACK_DIR/scripts/lib/build-stamp.sh"

[ $# -eq 0 ] || stack_result build 2 "build takes no argument: $*"
[ -f pom.xml ] || stack_result build 3 "no pom.xml in $MS_KIT_REPO: the Stack builds a Maven reactor"

use_jdk build
use_maven build

log="$(maven_log_file build)"
echo "mvn -B clean install -DskipTests (full log: $log)"
mvn -B --no-transfer-progress clean install -DskipTests > "$log" 2>&1
status=$?
if [ "$status" -ne 0 ]; then
  echo
  echo "The error lines of the Maven log:"
  maven_log_errors "$log"
  stack_result build 1 "mvn exited $status (full log: $log)"
fi

check_tools_build || stack_result build 1 "the check tools of the Stack did not build (see the Maven log above)"
build_stamp_write || stack_result build 3 "cannot write the build stamp $MS_KIT_REPO/$build_stamp_file"
stack_result build 0
