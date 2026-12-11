#!/usr/bin/env bash
#
# run-local.sh — start a service locally in the background, or stop it.
#
# The neutral entry point of the optional operations start and stop of the Stack contract
# (stacks/CONTRACT.md, "start and stop"). It reads STACK in the service.env of the project and
# runs the start script of that Stack, or with --stop its stop script (lib/entry.sh). It names
# no build tool.
#
# start builds when necessary, starts the service in the background, waits for its health
# probe, prints the path of the log file, and returns: it does not hold the terminal. The service
# runs until run-local.sh --stop. stop stops only the service that start started, and never
# another process that holds the port. A Stack supplies both operations or neither: for a Stack
# with neither, run-local.sh exits 2.
#
# This script lives in the workspace, not in the code repo. Runs on bash 3.2.
#
# Usage:
#   run-local.sh [--project <name>] [--repo <path>] [--timeout <seconds>] [--] [<argument>...]
#   run-local.sh [--project <name>] [--repo <path>] --stop [--] [<argument>...]
#
# Each other argument goes to the start or the stop script of the Stack; the header of that
# script states them.
#
# Exit status of start: 0 the probe answered; 1 the start failed, or the probe did not answer
# within the time limit; 2 usage error, or a Stack with no start; 3 another process holds the
# port, or a tool is missing. Exit status of stop: 0 the port is free; 1 the service does not
# stop; 2 usage error; 3 another process holds the port. A status of the Stack script reaches
# the caller unchanged.

set -uo pipefail

# shellcheck source=lib/entry.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/entry.sh"

# The time limit of the wait for the health probe, in seconds.
readonly DEFAULT_TIMEOUT=120

usage() {
  cat <<'EOF'
Usage:
  run-local.sh [--project <name>] [--repo <path>] [--timeout <seconds>] [--] [<argument>...]
  run-local.sh [--project <name>] [--repo <path>] --stop [--] [<argument>...]

  --project  The service project (a folder under projects/, with a service.env).
             Default: the project the working directory is in.
  --repo     The source repository. Without --repo: the path of HARNESS_SOURCE_REPO when its
             value <project>:<path> names this project, else SOURCE_REPO of the project's
             service.env.
  --timeout  The time limit of the wait for the health probe, in whole seconds. Default: 120.
  --stop     Stop the service that run-local.sh started, then exit.
  <argument> Goes to the start or the stop script of the service's Stack (STACK in
             service.env), for example --env <file> --profile <name>; the header of
             stacks/<stack>/scripts/start.sh states them.

Starts the service in the background with the start operation of its Stack, waits until its
health probe answers, prints the path of the log file, and returns. The service runs until
--stop. --stop stops only that service, never another process that holds the port.

Exit (start): 0 the probe answered, 1 the start failed or the probe did not answer in time,
2 usage error or a Stack with no start, 3 another process holds the port or a tool is missing.
Exit (stop): 0 the port is free, 1 the service does not stop, 2 usage error, 3 another process
holds the port.
EOF
}

# The flags of run-local.sh itself; entry_parse takes --project, --repo and --help.
action=start
timeout=""
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --stop)
      action=stop
      shift
      ;;
    --timeout)
      [ $# -ge 2 ] || service_env_fail "--timeout requires a number of seconds"
      timeout="$2"
      shift 2
      ;;
    --timeout=*)
      timeout="${1#--timeout=}"
      shift
      ;;
    --)
      args+=("$@")
      break
      ;;
    *)
      args+=("$1")
      shift
      ;;
  esac
done
if [ -n "$timeout" ]; then
  [ "$action" = start ] || service_env_fail "--timeout is the time limit of the start; --stop takes none"
  case "$timeout" in
    *[!0123456789]*|0*) service_env_fail "--timeout takes a whole number of seconds, 1 or more: '$timeout'" ;;
  esac
fi
export MS_KIT_START_TIMEOUT="${timeout:-$DEFAULT_TIMEOUT}"

entry_parse ${args[@]+"${args[@]}"}
entry_prepare
if ! in_list "$action" "$stack_optional_operations"; then
  echo "$action: usage error: the Stack '$MS_KIT_STACK' has no $action: OPTIONAL_OPERATIONS in its manifest does not list the pair start stop"
  exit 2
fi
entry_exec "$action"
exit "$entry_status"
