#!/usr/bin/env bash
#
# start — the optional operation start of the Stack (../../CONTRACT.md, "start and stop"). The
# entry point kit/scripts/run-local.sh calls it in the source repository; no caller runs it
# directly.
#
#   start.sh [--env <file>] [--profile <name>]
#
#   --env <file>      The developer env file: KEY=VALUE lines that the service gets in its
#                     environment. Default: $MS_KIT_ENV_FILE, else ~/.ms-kit/local.env. With no
#                     --env, a missing default file is no error: the service starts without it.
#                     A missing --env file is a usage error.
#   --profile <name>  The Maven profile of the run, and the first Spring profile: the Spring
#                     profiles are <name>,local (only local for the default, local).
#
# The steps:
#   1. It reads the env file (lib/local-env.sh): line by line, never sourced. A line whose key is
#      not a valid identifier is skipped with a warning.
#   2. The port: SERVER_PORT of the env file, else of the environment (Spring maps it onto
#      server.port), else SERVICE_PORT of service.env. When a process holds the port, start
#      stops before the build: exit 3 (stack_port_check of the kit).
#   3. The JDK and the Maven of TOOLCHAIN (lib/toolchain.sh): a missing tool is exit 3.
#   4. It builds when the build output is not current (lib/build-stamp.sh), with the build
#      operation of this Stack: spring-boot:run of one module takes the jars of the sibling
#      modules from the local Maven repository.
#   5. It exports the env file, starts mvn spring-boot:run on CONTAINER_MODULE in the
#      background, and waits for the health probe with stack_start of the kit: status 200 on
#      HEALTH_PATH, or with no HEALTH_PATH any HTTP response on /. A failed start is found
#      before the time limit: the run ends, or its log shows the failure banner of Spring. With
#      spring-boot-devtools, Maven prints BUILD SUCCESS even when the Spring context fails, so
#      the log is read too. On a failure the last lines name the reason of Spring.
#
# Exit status: 0 the probe answered; 1 the build or the start failed, or the probe did not
# answer within the time limit (MS_KIT_START_TIMEOUT); 2 a wrong argument, a missing --env file,
# or a key of service.env that start needs has no value; 3 another process holds the port, or a
# tool is missing. The last line is the result line (lib/stack.sh of the kit).
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/local-env.sh
source "$MS_KIT_STACK_DIR/scripts/lib/local-env.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/build-stamp.sh
source "$MS_KIT_STACK_DIR/scripts/lib/build-stamp.sh"

# The lines of a Spring log that show a failed start.
readonly FAILURE_PATTERN='APPLICATION FAILED TO START|Error starting ApplicationContext|Application run failed'

local_env_args start "$@"
module="${MS_KIT_SVC_CONTAINER_MODULE:-}"
[ -n "$module" ] || stack_result start 2 "service.env has no value for CONTAINER_MODULE, the module that start runs"
[ -n "${MS_KIT_SVC_SERVICE_PORT:-}" ] || stack_result start 2 "service.env has no value for SERVICE_PORT"
[ -f pom.xml ] || stack_result start 3 "no pom.xml in $MS_KIT_REPO: the Stack builds a Maven reactor"

# 1. The env file; 2. the port, before the build.
local_env_read
local_env_port start
stack_port_check "$local_port" || stack_result start 3 "$stack_port_reason"

# 3. The toolchain.
use_jdk start
use_maven start

# 4. The build, when necessary.
if build_stamp_current; then
  echo "The build output is current: no build."
else
  echo "The build output is missing or stale: the build runs first."
  "$MS_KIT_STACK_DIR/scripts/build.sh"
  case $? in
    0) ;;
    1) stack_result start 1 "the build failed" ;;
    *) stack_result start 3 "the build could not run" ;;
  esac
fi

# 5. The start, and the wait for the probe.
spring_profiles="$local_profile,local"
[ "$local_profile" != local ] || spring_profiles=local
echo "mvn spring-boot:run -pl $module (Maven profile $local_profile, Spring profiles $spring_profiles)"
local_env_export
if stack_start "$local_port" "${MS_KIT_SVC_HEALTH_PATH:-}" "$FAILURE_PATTERN" \
  mvn -B --no-transfer-progress spring-boot:run -pl "$module" -P "$local_profile" \
  -Dspring-boot.run.profiles="$spring_profiles"; then
  stack_result start 0
fi

# Spring's FailureAnalyzer banner ("Description:") is the clearest reason, but Spring prints it
# only for an analysed failure: else the first root cause.
reason="$(awk '/^Description:/ { while ((getline line) > 0) if (line !~ /^[[:space:]]*$/) { print line; exit } }' "$stack_log" 2>/dev/null)"
[ -n "$reason" ] || reason="$(grep -m 1 '^Caused by:' "$stack_log" 2>/dev/null | cut -c 1-160)"
[ -z "$reason" ] || echo "reason: $reason"
stack_result start 1 "$stack_start_reason"
