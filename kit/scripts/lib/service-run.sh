# service-run.sh — the helpers of the kit for the optional operations start and stop of a Stack
# (stacks/CONTRACT.md, "start and stop"). lib/stack.sh sources it. One helper makes the wait, so
# each Stack with start has the same meaning of "started": the health probe answers.
#
#   stack_port_check <port>     returns 0 when no process accepts a connection on the local port
#                               (127.0.0.1 or ::1).
#                               Else it returns 1, with the reason in stack_port_reason: the
#                               Service that start launched for this project still runs, or
#                               another process holds the port.
#   stack_start <port> <probe path> <failure pattern> <command...>
#                               starts the command in the background (stack_launch), then repeats
#                               the probe (stack_probe) once a second, for at most
#                               MS_KIT_START_TIMEOUT seconds (default 120). When the probe
#                               answers, it prints the lines "probe: <url> <200|any>" and
#                               "log: <file>", and returns 0. It returns 1, with the reason in
#                               stack_start_reason, when the Service stops before it answers, when
#                               a line of the log matches the failure pattern (an extended regular
#                               expression; empty for none), or when the time limit ends. On a
#                               failure, and on an interrupt, it stops the Service (stack_stop) and
#                               prints the path of the log file.
#   stack_probe <port> [<path>] one HTTP GET on 127.0.0.1:<port>. With a path: returns 0 when the
#                               status is 200. With no path: returns 0 for any HTTP response on /.
#   stack_launch <port> <command...>
#                               starts the command in the background, in a process group of its
#                               own, with no input, and with its output in the log file of the
#                               Service. Records the process group for stop and returns at once.
#                               Sets stack_launch_pid (the ID of the leader, which is the ID of its
#                               process group) and stack_log. Returns 1
#                               when the run folder cannot be made.
#   stack_stop <port>           stops the Service that stack_launch started for this project: each
#                               process of its process group (the build tool and the program that
#                               it forked), SIGTERM first, SIGKILL after 20 seconds. Then it checks
#                               the port that the Service had, else <port>. Returns 0 when the
#                               port is free, also when the Service did not run; 1 when the
#                               Service does not stop; 3 when another process holds the port. It
#                               never signals a process that stack_launch did not start. The
#                               reason is in stack_stop_reason.
#
# The run folder of a project, .run/ in the project folder (git ignores it), holds the state of
# its started Service and its log file. It depends on no setting of the shell, so a stop from
# another shell finds the Service. The state is the process group, the start time of its leader
# and the port. A process group whose leader has another start time is not the Service: its ID
# was reused. A port is held when a process accepts a connection on 127.0.0.1 or on ::1.
#
# Uses bash (/dev/tcp, set -m, kill) and ps, cut, sed, grep. Needs the context of the entry
# point (MS_KIT_PROJECT_DIR). Runs on bash 3.2, with the BSD tools and the GNU tools.

stack_run_dir="" stack_log="" stack_launch_pid="" stack_running_pid=""
stack_port_reason="" stack_start_reason="" stack_stop_reason="" stack__start_port=""

# stack__run_folder — sets stack_run_dir and stack_log for the project, and makes the folder.
stack__run_folder() {
  stack_run_dir="$MS_KIT_PROJECT_DIR/.run"
  stack_log="$stack_run_dir/service.log"
  mkdir -p "$stack_run_dir" 2>/dev/null
}

# stack__state <key> — prints the value of the key in the state file; nothing when absent.
stack__state() {
  [ -f "$stack_run_dir/service.state" ] || return 0
  sed -n "s/^$1=//p" "$stack_run_dir/service.state" | head -n 1
}

# stack__start_time <pid> — prints the start time of the process; nothing when it does not run.
stack__start_time() {
  ps -o lstart= -p "$1" 2>/dev/null
}

# stack__running — true when the Service that stack_launch recorded still runs: its process
# group lives, and its leader is gone or has the recorded start time. Sets stack_running_pid.
# Removes a state file whose Service does not run.
stack__running() {
  local pid recorded now
  stack_running_pid=""
  stack__run_folder || return 1
  pid="$(stack__state pid)"
  [ -n "$pid" ] || return 1
  if kill -0 -- "-$pid" 2>/dev/null; then
    recorded="$(stack__state started)"
    now="$(stack__start_time "$pid")"
    if [ -z "$now" ] || [ -z "$recorded" ] || [ "$now" = "$recorded" ]; then
      stack_running_pid="$pid"
      return 0
    fi
  fi
  rm -f "$stack_run_dir/service.state"
  return 1
}

# stack__port_open <port> — true when a process accepts a connection on the local port, on the
# IPv4 or the IPv6 loopback address.
stack__port_open() {
  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null || (exec 3<>"/dev/tcp/::1/$1") 2>/dev/null
}

# stack__path <path> — prints the probe path with a leading /, or nothing for no path.
stack__path() {
  case "$1" in
    '') ;;
    /*) printf '%s\n' "$1" ;;
    *) printf '/%s\n' "$1" ;;
  esac
}

stack_port_check() {
  stack_port_reason=""
  if stack__running; then
    stack_port_reason="the Service already runs (process group $stack_running_pid, started by run-local.sh): stop it with run-local.sh --stop"
    return 1
  fi
  if stack__port_open "$1"; then
    stack_port_reason="another process holds the port $1: stop it, or start the Service on another port"
    return 1
  fi
  return 0
}

stack_probe() {
  local port="$1" path line code
  path="$(stack__path "${2:-}")"
  line="$( (exec 3<>"/dev/tcp/127.0.0.1/$port" || exit 1
    printf 'GET %s HTTP/1.0\r\nHost: 127.0.0.1:%s\r\nConnection: close\r\n\r\n' "${path:-/}" "$port" >&3
    IFS= read -r -t 3 line <&3 && printf '%s' "$line") 2>/dev/null)"
  line="${line%$'\r'}"
  case "$line" in
    HTTP/*) ;;
    *) return 1 ;;
  esac
  [ -n "$path" ] || return 0
  code="${line#* }"
  code="${code%% *}"
  [ "$code" = 200 ]
}

stack_launch() {
  local port="$1"
  shift
  stack_launch_pid=""
  stack__run_folder || return 1
  # set -m gives the background job a process group of its own: stop signals the whole group,
  # and an interrupt of the caller's terminal does not reach it.
  set -m
  "$@" < /dev/null > "$stack_log" 2>&1 &
  stack_launch_pid=$!
  set +m
  printf 'pid=%s\nport=%s\nstarted=%s\n' "$stack_launch_pid" "$port" \
    "$(stack__start_time "$stack_launch_pid")" > "$stack_run_dir/service.state"
  echo "Started the Service in the background: process group $stack_launch_pid"
}

# stack__interrupted — the trap of stack_start: stops the Service, and ends start with exit 1.
stack__interrupted() {
  trap - INT TERM
  echo
  echo "Interrupted: the Service stops."
  stack_stop "$stack__start_port"
  echo "log: $stack_log"
  echo "start: failed: interrupted"
  exit 1
}

stack_start() {
  local port="$1" path want url limit="${MS_KIT_START_TIMEOUT:-120}" begin reason=""
  path="$(stack__path "$2")"
  local pattern="$3"
  shift 3
  stack_start_reason=""
  case "$limit" in
    ''|*[!0123456789]*|0) limit=120 ;;
  esac
  url="http://127.0.0.1:$port${path:-/}"
  if [ -n "$path" ]; then want=200; else want=any; fi
  if ! stack_launch "$port" "$@"; then
    stack_start_reason="cannot make the run folder $stack_run_dir"
    return 1
  fi
  stack__start_port="$port"
  trap stack__interrupted INT TERM
  if [ -n "$path" ]; then
    echo "Waiting for the probe: GET $url (status 200, at most $limit s)"
  else
    echo "Waiting for the probe: GET $url (any HTTP response, at most $limit s)"
  fi
  begin=$SECONDS
  while :; do
    if stack_probe "$port" "$path"; then
      trap - INT TERM
      echo "The Service answered after $((SECONDS - begin)) s."
      echo "probe: $url $want"
      echo "log: $stack_log"
      return 0
    fi
    if ! kill -0 -- "-$stack_launch_pid" 2>/dev/null; then
      reason="the Service stopped before it answered"
    elif [ -n "$pattern" ] && grep -qE -- "$pattern" "$stack_log"; then
      reason="its log shows a failed start: $(grep -m 1 -E -- "$pattern" "$stack_log" | cut -c 1-160)"
    elif [ $((SECONDS - begin)) -ge "$limit" ]; then
      reason="the probe did not answer within $limit s"
    fi
    [ -z "$reason" ] || break
    sleep 1
  done
  trap - INT TERM
  stack_start_reason="$reason"
  echo "The start failed: $reason. The Service stops."
  stack_stop "$port"
  echo "log: $stack_log"
  return 1
}

# stack__wait_gone <pid> <seconds> — true when no process of the group runs, within the time.
stack__wait_gone() {
  local waited=0
  while kill -0 -- "-$1" 2>/dev/null; do
    [ "$waited" -lt "$2" ] || return 1
    sleep 1
    waited=$((waited + 1))
  done
  return 0
}

# stack__wait_port_free <port> <seconds> — true when the port is free, within the time.
stack__wait_port_free() {
  local waited=0
  while stack__port_open "$1"; do
    [ "$waited" -lt "$2" ] || return 1
    sleep 1
    waited=$((waited + 1))
  done
  return 0
}

stack_stop() {
  local port="$1" pid grace=0
  stack_stop_reason=""
  if stack__running; then
    pid="$stack_running_pid"
    port="$(stack__state port)"
    port="${port:-$1}"
    echo "Stopping the Service: process group $pid (port $port), SIGTERM"
    kill -TERM -- "-$pid" 2>/dev/null
    if ! stack__wait_gone "$pid" 20; then
      echo "The Service still runs after 20 s: SIGKILL"
      kill -KILL -- "-$pid" 2>/dev/null
      if ! stack__wait_gone "$pid" 5; then
        stack_stop_reason="the process group $pid still runs after SIGKILL"
        return 1
      fi
    fi
    rm -f "$stack_run_dir/service.state"
    echo "Stopped the Service."
    grace=5
  else
    echo "The Service does not run: run-local.sh started no Service of this project that still runs."
  fi
  if stack__wait_port_free "$port" "$grace"; then
    echo "The port $port is free."
    return 0
  fi
  stack_stop_reason="another process holds the port $port: stop never signals a process that start did not launch"
  return 3
}
