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
#
# The entry point gives TOOLCHAIN in MS_KIT_TOOLCHAIN. Runs on bash 3.2.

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
