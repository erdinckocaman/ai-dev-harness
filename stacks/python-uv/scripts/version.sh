#!/usr/bin/env bash
#
# version — the operation version of the Stack (../../CONTRACT.md, "version"). The entry point
# kit/scripts/set-version.sh calls it in the source repository; no other caller runs it directly.
#
# A Service of this Stack holds its version in two files: version in the table [project] of
# pyproject.toml, and the version of the entry of the project in uv.lock. The two acts:
#   read            prints the static version of pyproject.toml. A version in project.dynamic,
#                   or no version, is could not run.
#   set <version>   sets the version in pyproject.toml and in the entry of the project in
#                   uv.lock. The entry is the [[package]] with the name PACKAGE_NAME of
#                   service.env, normalized as uv.lock writes it. set also corrects a uv.lock that
#                   drifted from pyproject.toml. It changes no other line: no dependency version
#                   changes. Then the self-check: each file holds the version, and each other
#                   value of each file is as before.
# Both acts read the files with the interpreter of TOOLCHAIN (lib/version.py), not with a text
# tool. They do not run uv: uv version locks again, and with an empty cache of uv that needs the
# network. Thus set needs no network, and it never changes the environment of the Service. After a
# set, the build output is stale (lib/build-output.sh): pyproject.toml changed.
#
# Exit status:
#   read  0 and one output line, the version; 2 a wrong argument; 3 could not run: no
#         pyproject.toml, a version that is not static, no uv or no interpreter of the pin.
#   set   0 set, or each file already holds the version; 1 a write or the self-check failed;
#         2 a wrong argument, or no PACKAGE_NAME; 3 could not run, as read, or a file that
#         cannot take the version (no uv.lock, no entry of PACKAGE_NAME in it): then no file is
#         changed.
# An edit writes the new text back into the same file, so the file keeps its mode.
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"

case "${1:-}" in
  read)
    [ $# -eq 1 ] || stack_result version 2 "read takes no argument: $*"
    ;;
  set)
    [ $# -eq 2 ] || stack_result version 2 "set takes one version: $*"
    [ -n "${MS_KIT_SVC_PACKAGE_NAME:-}" ] || stack_result version 2 \
      "PACKAGE_NAME has no value in the service.env of $MS_KIT_PROJECT: set finds the entry of the project in uv.lock with it"
    ;;
  *)
    stack_result version 2 "unknown act '${1:-}': the acts are read and set <version>"
    ;;
esac

[ -f pyproject.toml ] \
  || stack_result version 3 "no pyproject.toml in $MS_KIT_REPO: the Stack versions one Python project"

# 1. The lookup of the tools. It prints a line for each tool. read prints only the version: it
#    runs the lookup in a subshell and holds its lines. The subshell prints the interpreter last.
#    When the lookup fails, read shows the held lines: the last one is the result line.
if [ "$1" = read ]; then
  lookup_lines="$( { use_uv version && use_python version && printf '%s\n' "$python"; } 2>&1 )"
  lookup_status=$?
  if [ "$lookup_status" -ne 0 ]; then
    printf '%s\n' "$lookup_lines"
    exit "$lookup_status"
  fi
  python="$(printf '%s\n' "$lookup_lines" | tail -n 1)"
else
  use_uv version
  use_python version
fi

# 2. The act, in lib/version.py. On exit 0 its lines are the result: the version (read), or the
#    changed files (set). On another exit, its last line is the reason of the result line, and the
#    lines before it are details.
act_lines="$("$python" -I -B "$MS_KIT_STACK_DIR/scripts/lib/version.py" "$@" "${MS_KIT_SVC_PACKAGE_NAME:-}")"
act_status=$?
if [ "$act_status" -eq 0 ]; then
  [ -z "$act_lines" ] || printf '%s\n' "$act_lines"
  # read prints the version as its one line, with no result line (../../CONTRACT.md).
  [ "$1" = read ] && exit 0
  stack_result version 0
fi
reason="$(printf '%s\n' "$act_lines" | tail -n 1)"
details="$(printf '%s\n' "$act_lines" | sed '$d')"
[ -z "$details" ] || printf '%s\n' "$details"
case "$act_status" in
  1|2|3) stack_result version "$act_status" "$reason" ;;
  *) stack_result version 3 "lib/version.py exited $act_status: ${reason:-no reason}" ;;
esac
