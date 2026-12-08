# stack.sh — the helpers of the kit for the script of a Stack operation (stacks/CONTRACT.md).
#
# A Stack script sources it: source "$MS_KIT_LIB_DIR/stack.sh". The script then has:
#   stack_pin <tool>                prints the version that TOOLCHAIN of the manifest pins for
#                                   the tool (the entry <tool>:<version>); returns 1 when
#                                   TOOLCHAIN has no entry for the tool
#   stack_meets_pin <version> <pin> true when a tool version meets a pin: the version is the
#                                   pin, or it starts with the pin and a dot (the pin 21 is met
#                                   by 21 and 21.0.10, and not by 210 or 17.0.1)
#   stack_result <op> <status> [reason]
#                                   prints the result line of the operation and exits with the
#                                   status: 0 "<op>: passed"; 1 "<op>: failed[: <reason>]";
#                                   2 "<op>: usage error: <reason>"; 3 "<op>: could not run:
#                                   <reason>"
#   stack_test_result <tool status> <tests> <failures> <errors> <skipped>
#                                   prints the total line of the operation test and exits:
#                                   0 "test: passed: tests <n>, failures <n>, errors <n>,
#                                   skipped <n>" when the test tool exited 0, one test or more
#                                   ran (tests minus skipped), and no test failed or erred; else
#                                   1, the same line with "failed". Zero tests is a failure, also
#                                   when each test was skipped. <tests> counts each test that the
#                                   run found, the skipped ones too. A count that is not a number
#                                   is exit 3.
#
#   changes_base, changes_commits, changes_files <filter>, changes_old_files <filter>
#                                   what the branch changes since the default branch: the
#                                   helpers of lib/changes.sh, sourced here. A Stack check lists
#                                   the changed files with them and holds no git logic of its own.
#
#   stack_port_check, stack_start, stack_probe, stack_launch, stack_stop
#                                   the start and the stop of a Service, and the wait for its
#                                   health probe: the helpers of lib/service-run.sh, sourced here.
#
# The entry point gives TOOLCHAIN in MS_KIT_TOOLCHAIN. Runs on bash 3.2.

# shellcheck source=changes.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/changes.sh"
# shellcheck source=service-run.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/service-run.sh"

stack_pin() {
  local entry entries=()
  # read -a splits at spaces and never expands a glob.
  read -r -a entries <<< "${MS_KIT_TOOLCHAIN:-}"
  for entry in ${entries[@]+"${entries[@]}"}; do
    case "$entry" in
      "$1":*)
        printf '%s\n' "${entry#*:}"
        return 0
        ;;
    esac
  done
  return 1
}

stack_meets_pin() {
  case "$1" in
    "$2"|"$2".*) return 0 ;;
  esac
  return 1
}

stack_test_result() {
  local status="$1" tests="$2" failures="$3" errors="$4" skipped="$5" count result=passed
  for count in "$tests" "$failures" "$errors" "$skipped"; do
    case "$count" in
      ''|*[!0123456789]*)
        stack_result test 3 "the test totals are not numbers: tests '$tests', failures '$failures', errors '$errors', skipped '$skipped'"
        ;;
    esac
  done
  if [ "$((tests - skipped))" -le 0 ]; then
    echo "No test ran: zero tests is a failure (a selector with no match, each test skipped, or a run that stopped before the tests)."
    result=failed
  fi
  if [ "$status" != 0 ] || [ "$failures" -ne 0 ] || [ "$errors" -ne 0 ]; then
    result=failed
  fi
  echo "test: $result: tests $tests, failures $failures, errors $errors, skipped $skipped"
  [ "$result" = passed ] || exit 1
  exit 0
}

stack_result() {
  local op="$1" status="$2" reason="${3:-}"
  case "$status" in
    0) echo "$op: passed" ;;
    1) echo "$op: failed${reason:+: $reason}" ;;
    2) echo "$op: usage error: $reason" ;;
    *) echo "$op: could not run: $reason"; status=3 ;;
  esac
  exit "$status"
}
