# local-env.sh — sourced by start and stop of this Stack: their arguments, the developer env
# file and the port. start and stop take the same arguments and find the same port.
#
#   local_env_args <op> <argument...>
#                     takes --env <file> and --profile <name> (also --env=<file>,
#                     --profile=<name>); another argument is exit 2. Sets local_env_file
#                     (default: $MS_KIT_ENV_FILE, else ~/.ms-kit/local.env) and local_profile
#                     (default: local). For start, a missing --env file is exit 2; with no
#                     --env, and for stop, a missing file is no error.
#   local_env_read <op>
#                     reads the env file into local_env_lines: one KEY=VALUE line for each line
#                     whose key is a valid identifier. Comment and blank lines are skipped; any
#                     other line is skipped with a warning. It prints the file, or says that
#                     there is none. It exports nothing.
#   local_env_port <op>
#                     sets local_port: SERVER_PORT of the env file (its last line wins), else
#                     SERVER_PORT of the environment, else SERVICE_PORT of service.env. Spring
#                     maps SERVER_PORT onto server.port. A port that is not a number is exit 2.
#   local_env_export  exports local_env_lines. start calls it just before the launch, so the
#                     build never runs with the variables of the developer.
#
# The env file is exported line by line, never sourced. A KEY=VALUE file is not a shell script:
# zsh stops at a key that is not a valid identifier, and bash cuts a value at an unquoted ;.
# Needs lib/stack.sh of the kit. Runs on bash 3.2, with the BSD tools and the GNU tools.

local_env_file="" local_env_given="" local_profile=local local_port=""
local_env_lines=()

local_env_args() {
  local op="$1"
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --env)
        [ $# -ge 2 ] || stack_result "$op" 2 "--env requires a file"
        local_env_file="$2" local_env_given=1
        shift 2
        ;;
      --env=*) local_env_file="${1#--env=}" local_env_given=1; shift ;;
      --profile)
        [ $# -ge 2 ] || stack_result "$op" 2 "--profile requires a name"
        local_profile="$2"
        shift 2
        ;;
      --profile=*) local_profile="${1#--profile=}"; shift ;;
      *) stack_result "$op" 2 "unknown argument: $1 ($op takes --env <file> and --profile <name>)" ;;
    esac
  done
  [ -n "$local_profile" ] || stack_result "$op" 2 "--profile requires a name"
  [ -n "$local_env_file" ] || local_env_file="${MS_KIT_ENV_FILE:-$HOME/.ms-kit/local.env}"
  # stop never fails on the env file: it needs the file only when start left no record.
  if [ "$op" = start ] && [ -n "$local_env_given" ] && [ ! -f "$local_env_file" ]; then
    stack_result "$op" 2 "env file not found: $local_env_file"
  fi
}

local_env_read() {
  local line key
  local_env_lines=()
  if [ ! -f "$local_env_file" ]; then
    echo "No env file at $local_env_file: the service gets the environment of the caller."
    return 0
  fi
  echo "Env file: $local_env_file"
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" =~ ^[[:space:]]*$ ]] && continue
    key="${line%%=*}"
    if [ "$key" = "$line" ] || [[ ! "$key" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
      echo "warning: skipping a line of the env file that is not KEY=VALUE with a valid key: $key"
      continue
    fi
    local_env_lines+=("$line")
  done < "$local_env_file"
}

local_env_port() {
  local line
  local_port="${SERVER_PORT:-${MS_KIT_SVC_SERVICE_PORT:-}}"
  for line in ${local_env_lines[@]+"${local_env_lines[@]}"}; do
    case "$line" in
      SERVER_PORT=*) local_port="${line#SERVER_PORT=}" ;;
    esac
  done
  case "$local_port" in
    ''|*[!0123456789]*)
      stack_result "$1" 2 "the port '$local_port' is not a number (SERVER_PORT of the env file or the environment, else SERVICE_PORT of service.env)"
      ;;
  esac
}

local_env_export() {
  local line
  for line in ${local_env_lines[@]+"${local_env_lines[@]}"}; do
    export "$line"
  done
}
