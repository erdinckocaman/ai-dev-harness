# entry.sh — sourced by each neutral entry point of the Stack contract (stacks/CONTRACT.md):
# the shared handling of the arguments, and the call of the operation of the Stack.
#
# An entry point defines usage(), then calls:
#   entry_parse "$@"     takes --project, --repo and -h/--help; the other arguments stay in
#                        entry_args, in order (all that follows "--" too);
#   entry_run <op>       loads the service.env of the project and the manifest of its Stack
#                        (lib/service-env.sh), finds the source repository, and runs
#                        stacks/<stack>/scripts/<op>.sh with entry_args. It exits with the
#                        exit status of that script.
#
# entry_run gives the Stack script its context in the environment, and runs it in the source
# repository:
#   MS_KIT_REPO          the source repository: --repo, else SOURCE_REPO (absolute)
#   MS_KIT_PROJECT       the project name; MS_KIT_PROJECT_DIR its folder
#   MS_KIT_STACK         the Stack name; MS_KIT_STACK_DIR its folder
#   MS_KIT_LIB_DIR       kit/scripts/lib, the helpers of the kit (lib/stack.sh for a Stack)
#   MS_KIT_TOOLCHAIN     TOOLCHAIN of the manifest of the Stack
#   MS_KIT_SVC_<KEY>     the value of each common key and each Stack key of service.env
#
# Exit status: the status of the Stack script when it is 0, 1, 2 or 3. Any other status of
# the script is 3 (could not run). The entry point itself exits 2 on a usage error and on a
# service.env error, and 3 when the manifest is broken, states another contract version, or
# the Stack has no executable script for the operation.

# shellcheck source=service-env.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/service-env.sh"

entry_project=""
entry_repo=""
entry_args=()

# entry_parse <arguments...>: sets entry_project, entry_repo and entry_args.
entry_parse() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --project)
        [ $# -ge 2 ] || service_env_fail "--project requires a name argument"
        entry_project="$2"
        shift 2
        ;;
      --project=*)
        entry_project="${1#--project=}"
        shift
        ;;
      --repo)
        [ $# -ge 2 ] || service_env_fail "--repo requires a path argument"
        entry_repo="$2"
        shift 2
        ;;
      --repo=*)
        entry_repo="${1#--repo=}"
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      --)
        shift
        entry_args+=("$@")
        break
        ;;
      *)
        entry_args+=("$1")
        shift
        ;;
    esac
  done
}

# entry_no_args: stops with a usage error when entry_parse left an argument.
entry_no_args() {
  [ ${#entry_args[@]} -eq 0 ] || service_env_fail "unknown argument: ${entry_args[0]}"
}

# entry_run <operation>: runs the operation of the Stack of the project; never returns.
entry_run() {
  local op="$1" repo script key var status
  load_service_env "$entry_project"
  repo="${entry_repo:-$svc_repo}"
  [ -n "$repo" ] \
    || service_env_fail "no source repository: set SOURCE_REPO in $project_dir/service.env or pass --repo"
  [ -d "$repo" ] || service_env_fail "source repository not found: $repo"
  repo="$(cd "$repo" && pwd -P)"

  script="$stack_dir/scripts/$op.sh"
  if [ ! -f "$script" ]; then
    echo "error: the Stack '$stack_name' has no $op operation: $script does not exist" >&2
    exit 3
  fi
  if [ ! -x "$script" ]; then
    echo "error: the $op script of the Stack '$stack_name' is not executable: $script" >&2
    exit 3
  fi

  # A MS_KIT_SVC_ variable of the caller's environment never reaches the Stack.
  for var in $(compgen -e | grep '^MS_KIT_SVC_'); do
    unset "$var"
  done
  export MS_KIT_REPO="$repo" MS_KIT_PROJECT="$project_name" MS_KIT_PROJECT_DIR="$project_dir" \
    MS_KIT_STACK="$stack_name" MS_KIT_STACK_DIR="$stack_dir" MS_KIT_LIB_DIR="$MS_KIT_SCRIPTS_DIR/lib" \
    MS_KIT_TOOLCHAIN="$stack_toolchain"
  for key in $SERVICE_ENV_COMMON_KEYS $stack_keys; do
    var="$(service_env_var "$key")"
    export "MS_KIT_SVC_$key=${!var}"
  done

  (cd "$repo" || exit 3; "$script" ${entry_args[@]+"${entry_args[@]}"})
  status=$?
  case "$status" in
    0|1|2|3) exit "$status" ;;
  esac
  echo "error: the $op script of the Stack '$stack_name' exited $status, a status that the contract does not define: could not run" >&2
  exit 3
}
