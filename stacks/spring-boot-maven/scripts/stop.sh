#!/usr/bin/env bash
#
# stop — the optional operation stop of the Stack (../../CONTRACT.md, "start and stop"). The
# entry point kit/scripts/run-local.sh --stop calls it in the source repository; no caller runs
# it directly.
#
#   stop.sh [--env <file>] [--profile <name>]
#
# It takes the arguments of start (lib/local-env.sh), so that the command of the start plus
# --stop stops the service. --profile has no effect, and a missing env file is no error. The port is the port that start recorded;
# when there is no record, it is the port of start: SERVER_PORT of the env file, else of the
# environment, else SERVICE_PORT of service.env.
#
# It stops the service that start started (stack_stop of the kit): the process group of
# mvn spring-boot:run, with the JVM that Maven forked. It never signals another process that
# holds the port.
#
# Exit status: 0 the port is free, also when the service did not run; 1 the service does not
# stop; 2 a wrong argument; 3 another process holds the port. The last line is the result line
# (lib/stack.sh of the kit). Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/local-env.sh
source "$MS_KIT_STACK_DIR/scripts/lib/local-env.sh"

local_env_args stop "$@"
local_env_read > /dev/null
local_env_port stop

stack_stop "$local_port"
status=$?
[ "$status" -ne 0 ] || stack_result stop 0
stack_result stop "$status" "$stack_stop_reason"
