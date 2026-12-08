#!/usr/bin/env bash
# Tests for the operations start and stop of this Stack at the neutral entry point
# kit/scripts/run-local.sh: exit status and output. They cover what the conformance test cannot
# know:
#
# - the health probe: status 200 on HEALTH_PATH; with no HEALTH_PATH, any HTTP response on /;
# - the two failure guards: the port check before the build (exit 3), and a failed start found
#   before the time limit (exit 1, with the reason of Spring);
# - stop stops only the service that start started, never another process that holds the port;
# - start builds only when the build output is not current;
# - the env file (--env): a missing file is a usage error, and its SERVER_PORT moves the port;
# - no mvn on PATH is could not run.
#
# Each case runs a copy of the sample repository (../sample/repo). The test never calls a script
# of the Stack folder directly. Its exit stops each service that still runs.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest, and the local ports 18080 and 18081. The first build can
# download the dependencies.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
run_local="$(cd "$stack_dir/../../kit/scripts" && pwd -P)/run-local.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
# stop_all — stops the service of each project of the test.
stop_all() {
  local project
  for project in sample other health-root health-missing; do
    "$run_local" --project "$project" --stop > /dev/null 2>&1
  done
}
trap 'stop_all; rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
unset MS_KIT_STACKS_DIR MS_KIT_ENV_FILE SERVER_PORT
mkdir -p "$MS_KIT_PROJECTS_DIR" "$tmp/temp"
# The Maven logs are under the temp folder: keep them in the test folder.
export TMPDIR="$tmp/temp"
# No developer env file of the caller reaches the sample.
export MS_KIT_ENV_FILE="$tmp/no-env-file"

# --- Fixture ----------------------------------------------------------------------------------

cp -R "$stack_dir/sample/repo" "$tmp/repo"
port="$(sed -n 's/^SERVICE_PORT=//p' "$stack_dir/sample/service.env")"

# project <name> [<service.env line>...] — a project of the copy of the sample, with the sample
# service.env and the lines given (a later line wins).
project() {
  local name="$1"
  shift
  mkdir -p "$MS_KIT_PROJECTS_DIR/$name"
  {
    grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
    printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$tmp/repo"
    [ $# -eq 0 ] || printf '%s\n' "$@"
  } > "$MS_KIT_PROJECTS_DIR/$name/service.env"
}
project sample
project other
project health-root "HEALTH_PATH="
project health-missing "HEALTH_PATH=/no-such-path"

# path_without <tool> <dir> — fills <dir> with a link to each command on PATH except <tool>, and
# prints a PATH of that one folder.
path_without() {
  local dir entry
  mkdir -p "$2"
  local IFS=:
  for dir in $PATH; do
    [ -d "$dir" ] || continue
    for entry in "$dir"/*; do
      [ -x "$entry" ] && [ ! -d "$entry" ] || continue
      [ -e "$2/${entry##*/}" ] || ln -s "$entry" "$2/${entry##*/}"
    done
  done
  rm -f "$2/$1"
  printf '%s\n' "$2"
}

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <args...> — runs run-local.sh; $out and $got.
run() {
  out="$("$run_local" "$@" 2>&1)"; got=$?
}

# expect <case> <exit> <text>... — the last run exited <exit> and its output holds each text.
expect() {
  local name="$1" want="$2" text ok=1
  shift 2
  [ "$got" -eq "$want" ] || ok=0
  for text in "$@"; do
    printf '%s\n' "$out" | grep -qF -- "$text" || ok=0
  done
  if [ "$ok" -eq 1 ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want exit %s with %s; got %s\n%s\n\n' "$name" "$want" "$*" "$got" "$out"
  fi
}

# expect_no <case> <text> — the output of the last run does not hold the text.
expect_no() {
  if printf '%s\n' "$out" | grep -qF -- "$2"; then
    fail=$((fail + 1))
    printf 'FAIL %s: the output holds "%s"\n%s\n\n' "$1" "$2" "$out"
  else
    pass=$((pass + 1))
  fi
}

# check <case> <command...> — the command succeeds.
check() {
  local name="$1"
  shift
  if "$@"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n%s\n\n' "$name" "$out"
  fi
}

# status_of <port> <path> — prints the status code of one HTTP GET; nothing when no process
# answers.
status_of() {
  local line
  line="$( (exec 3<>"/dev/tcp/127.0.0.1/$1" || exit 1
    printf 'GET %s HTTP/1.0\r\nHost: 127.0.0.1:%s\r\nConnection: close\r\n\r\n' "$2" "$1" >&3
    IFS= read -r -t 5 line <&3 && printf '%s' "$line") 2>/dev/null)"
  line="${line#* }"
  printf '%s\n' "${line%% *}"
}

# stop_service_on <port> — the cleanup of a service whose record the test removed: writes a
# record of the process group that holds the port, found with ps, and runs stop.
stop_service_on() {
  local pid group
  for pid in $(ps -A -o pid= -o command= | grep -F -- "$tmp/repo" | grep -v grep | awk '{ print $1 }'); do
    group="$(ps -o pgid= -p "$pid" | tr -d ' ')"
    [ -n "$group" ] && break
  done
  [ -n "$group" ] || return 0
  printf 'pid=%s\nport=%s\nstarted=\n' "$group" "$1" > "$MS_KIT_PROJECTS_DIR/sample/.run/service.state"
  "$run_local" --project sample --stop > /dev/null 2>&1
}

# port_free <port> — no process accepts a connection on the local port.
port_free() {
  ! (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null
}

# --- The probe, and the build when necessary --------------------------------------------------

run --project sample
expect "start builds when no build output exists" 0 "the build runs first" "build: passed" \
  "probe: http://127.0.0.1:$port/actuator/health 200" "start: passed"
check "the health path of the started sample gives 200" [ "$(status_of "$port" /actuator/health)" = 200 ]

# --- The port guard, and stop never stops another process --------------------------------------

run --project sample
expect "start of a service that runs is could not run" 3 "already runs" "--stop"
run --project other
expect "start when another process holds the port is could not run, before the build" 3 \
  "another process holds the port $port" "start: could not run"
expect_no "the port check comes before the build" "mvn -B clean install"
run --project other --stop
expect "stop of a service that does not run, while another process holds the port" 3 \
  "The Service does not run" "another process holds the port $port" "stop: could not run"
check "stop never stops another process that holds the port" [ "$(status_of "$port" /actuator/health)" = 200 ]

run --project sample --stop --env "$tmp/any.env" --profile dev
expect "stop takes the arguments of start, and stops the service" 0 "Stopped the Service." \
  "The port $port is free." "stop: passed"
check "the port is free after stop" port_free "$port"

run --project sample --stop
expect "stop of a service that does not run exits 0 when the port is free" 0 \
  "The Service does not run" "stop: passed"

run --project health-root
expect "start with the current build output does not build" 0 "The build output is current: no build."
expect "with no HEALTH_PATH, any HTTP response on / answers" 0 \
  "GET http://127.0.0.1:$port/ (any HTTP response" "probe: http://127.0.0.1:$port/ any" "start: passed"
run --project health-root --stop
expect "stop after a start with no HEALTH_PATH" 0 "stop: passed"

touch "$tmp/repo/items-container/src/main/java/com/example/items/ItemsApplication.java"
run --project health-missing --timeout 10
expect "a HEALTH_PATH that does not give 200 is no answer: exit 1 at the time limit" 1 \
  "the build runs first" "the probe did not answer within 10 s" "start: failed"
expect "a start that failed prints the path of the log file" 1 \
  "log: $MS_KIT_PROJECTS_DIR/health-missing/.run/service.log"
check "a start that did not answer in time stops the service" port_free "$port"

# --- The build stamp --------------------------------------------------------------------------

run --project health-root
expect "start with the current build output does not build, again" 0 "The build output is current: no build."
run --project health-root --stop
mkdir -p "$tmp/repo/items-container/src/main/java/com/example/items/extra"
printf 'package com.example.items.extra;\n\npublic final class Extra {\n  private Extra() {\n  }\n}\n' \
  > "$tmp/repo/items-container/src/main/java/com/example/items/extra/Extra.java"
run --project health-root
expect "an added source file makes the build run" 0 "the build runs first" "start: passed"
run --project health-root --stop
rm -r "$tmp/repo/items-container/src/main/java/com/example/items/extra"
run --project health-root
expect "a deleted source file makes the build run" 0 "the build runs first" "start: passed"
run --project health-root --stop

# --- A failed start before the time limit -----------------------------------------------------

printf 'SPRING_CONFIG_IMPORT=file:%s/no-such-config.yml\n' "$tmp" > "$tmp/broken.env"
SECONDS=0
run --project sample --env "$tmp/broken.env" --timeout 100
expect "a failed start of Spring is exit 1" 1 "start: failed" "reason: "
check "a failed start is found before the time limit" [ "$SECONDS" -lt 60 ]
check "a failed start leaves the port free" port_free "$port"

# --- The env file -----------------------------------------------------------------------------

run --project sample --env "$tmp/missing.env"
expect "a missing --env file is a usage error" 2 "$tmp/missing.env" "start: usage error"

other_port=$((port + 1))
printf '# a comment\nSERVER_PORT=%s\nnot-a-key=1\n' "$other_port" > "$tmp/port.env"
run --project sample --env "$tmp/port.env"
expect "SERVER_PORT of the env file moves the port" 0 \
  "probe: http://127.0.0.1:$other_port/actuator/health 200" "skipping" "start: passed"
run --project sample --stop
expect "stop finds the port that start used" 0 "(port $other_port)" "The port $other_port is free."
check "the moved port is free after stop" port_free "$other_port"

out="$(SERVER_PORT="$port" "$run_local" --project sample --env "$tmp/port.env" 2>&1)"; got=$?
expect "SERVER_PORT of the env file comes before SERVER_PORT of the environment" 0 \
  "probe: http://127.0.0.1:$other_port/actuator/health 200"
rm -f "$MS_KIT_PROJECTS_DIR/sample/.run/service.state"
out="$(SERVER_PORT="$port" "$run_local" --project sample --stop --env "$tmp/port.env" 2>&1)"; got=$?
expect "with no record, stop checks the port of start: the env file before the environment" 3 \
  "another process holds the port $other_port"
check "the service runs on after stop refused it" [ "$(status_of "$other_port" /actuator/health)" = 200 ]
stop_service_on "$other_port"
check "the moved port is free after the cleanup" port_free "$other_port"

# --- The toolchain ----------------------------------------------------------------------------

out="$(PATH="$(path_without mvn "$tmp/no-mvn")" "$run_local" --project sample 2>&1)"; got=$?
expect "no mvn on PATH is could not run" 3 "mvn" "start: could not run"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
