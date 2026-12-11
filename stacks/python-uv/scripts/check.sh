#!/usr/bin/env bash
#
# check — the operation check of the Stack (../../CONTRACT.md, "check"). The entry point
# kit/scripts/check.sh calls it in the source repository, after the commit check of the harness
# core; no other caller runs it directly.
#
# Steps:
#   1. The precondition (lib/build-output.sh, lib/check-tool.sh): the environment of the
#      Service exists and is current, and the environment of the check tool is current. Else no
#      check runs: exit 3, and the reason names build.sh. A changed pyproject.toml or uv.lock
#      makes the build output stale; a changed source file does not. check never builds.
#   2. Runs ruff on the sources of the Service (lib/check-ruff.py), with the values of the Stack
#      only (../checks/): the configuration ruff.toml, and exactly the codes of rule-ids.txt.
#      Each configuration of ruff in the repository, each ignore file of the repository
#      (.gitignore, .ignore, .git/info/exclude) and each suppression comment in a source file
#      have no effect. ruff writes no cache into the repository.
#   3. Prints each finding as one line: the rule ID of the guideline, two spaces, the place
#      (path:row:column), the reason with the code of ruff.
# No check of this Stack reads the changed files: check reads each source.
#
# Exit status: 0 no violation; 1 a violation; 2 an argument; 3 could not run (the precondition
# does not hold, ruff ended abnormally, the repository has no Python source, or ruff reported a
# code that rule-ids.txt does not map, for example a file that ruff cannot parse). The last line is the result line (lib/stack.sh of
# the kit). Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/build-output.sh
source "$MS_KIT_STACK_DIR/scripts/lib/build-output.sh"
# shellcheck source=lib/check-tool.sh
source "$MS_KIT_STACK_DIR/scripts/lib/check-tool.sh"

[ $# -eq 0 ] || stack_result check 2 "check takes no argument: $*"
build_output_require check
check_tool_current \
  || stack_result check 3 "the check tool is not built or not current ($check_tool_dir): run build.sh first"

config="$MS_KIT_STACK_DIR/checks/ruff.toml"
table="$MS_KIT_STACK_DIR/checks/rule-ids.txt"
echo "$("$check_tool" --version 2>/dev/null): $check_tool (values: checks/ruff.toml, checks/rule-ids.txt)"
"$check_tool_dir/bin/python" -I "$MS_KIT_STACK_DIR/scripts/lib/check-ruff.py" \
  "$check_tool" "$config" "$table"
case $? in
  0) stack_result check 0 ;;
  1) stack_result check 1 "violation(s) of the rules of the Stack" ;;
  *) stack_result check 3 "ruff did not check the sources (see the lines above)" ;;
esac
