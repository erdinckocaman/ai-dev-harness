# service-env.sh — sourced by every kit script: find the service project, load its service.env,
# and read the manifest of the Stack that the service names.
#
# A script calls `load_service_env "<--project value or empty>" KEY...` after it
# has parsed its arguments. The project is projects/<name>/ of the harness: the
# --project value, or else the project whose folder holds the working directory.
# MS_KIT_PROJECTS_DIR moves projects/, and MS_KIT_STACKS_DIR moves stacks/, for the
# tests (kit/scripts/test-check.sh, kit/scripts/test-dispatch.sh, the conformance test,
# and the test of new-project.sh) only; they are not user settings, and the standards
# gate does not read them. new-project.sh reads them through this file too.
# Each KEY that follows must have a value in service.env.
#
# The key set is closed. The common keys (STACK, SOURCE_REPO, DEFAULT_BRANCH) are read
# by the harness core. The other keys belong to the Stack of the service: the
# manifest of that Stack lists them in SERVICE_ENV_KEYS. STACK is mandatory, and its
# value is the name of a folder in stacks/ (stacks/CONTRACT.md).
#
# On return, project_name and project_dir are set; stack_name, stack_dir and the
# stack_ values of the manifest are set (see stack_manifest_load); and each
# service.env key is in a lowercase svc_ variable (see service_env_var). The
# lowercase names keep them apart from the uppercase keys that run-local.sh
# exports from a developer env file.
#
# service.env and the manifest are parsed, never sourced, and this file is their
# only parser: the kit scripts, new-project.sh and the standards gate all read
# service.env here.
#   - One KEY=value per line; blank lines and # comment lines are skipped.
#   - Spaces around the key and around the value are dropped; no quotes.
#   - A key may appear twice: the last line wins.
#   - A value `~` or one that starts with `~/` starts at $HOME.
#   - A relative SOURCE_REPO or FILE_HEADER is relative to the project folder
#     (the folder of service.env); a trailing / of these paths is dropped.
# load_service_env stops the script with exit 2 on a missing or unknown STACK, an
# unknown key, a key of another Stack, or a line that is not KEY=value. It stops
# with exit 3 when the manifest of the Stack is missing or broken, or states
# another contract version than MS_KIT_CONTRACT_VERSION. service_env_get reads one
# key and skips such lines.
#
# The override of the source checkout. The environment variable HARNESS_SOURCE_REPO
# names the source checkout of one project: its value is <project>:<path>. The first
# colon divides the value, so a path can hold a colon. An empty variable is the same as
# no variable. The value has the wrong form when it has no colon, an empty part, a
# project that is not a folder name (the rule of --project: project_name_valid), or a
# path that is not absolute. This file holds the one parse of the value: each script that
# reads the variable calls it, as the neutral entry points (lib/entry.sh) do. The
# standards gate loads this file too.
#   source_override_parse   reads HARNESS_SOURCE_REPO. It never prints, never stops
#                           the caller, and does not look at the file system. Returns:
#                             0  the form is right: source_override_project and
#                                source_override_path hold the two parts;
#                             1  no override: the variable is unset or empty;
#                             2  the form is wrong: source_override_reason holds one
#                                line that names the variable and the form
#                                <project>:<path>.
#                           source_override_project and source_override_path are
#                           empty after 1 and 2; source_override_reason is empty after
#                           0 and 1.
# load_service_env does not read the variable, so new-project.sh and run-suite.sh never
# use it.

# The version of the Stack contract that this harness core implements. The manifest
# of each Stack states the version that the Stack fulfils in CONTRACT_VERSION.
MS_KIT_CONTRACT_VERSION=1

MS_KIT_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
MS_KIT_PROJECTS_DIR="${MS_KIT_PROJECTS_DIR:-$MS_KIT_SCRIPTS_DIR/../../projects}"
if [ -d "$MS_KIT_PROJECTS_DIR" ]; then
  MS_KIT_PROJECTS_DIR="$(cd "$MS_KIT_PROJECTS_DIR" && pwd -P)"
fi
MS_KIT_STACKS_DIR="${MS_KIT_STACKS_DIR:-$MS_KIT_SCRIPTS_DIR/../../stacks}"
if [ -d "$MS_KIT_STACKS_DIR" ]; then
  MS_KIT_STACKS_DIR="$(cd "$MS_KIT_STACKS_DIR" && pwd -P)"
fi
# The characters of names, listed: a range such as a-z depends on the locale.
MS_KIT_LOWER=abcdefghijklmnopqrstuvwxyz
MS_KIT_UPPER=ABCDEFGHIJKLMNOPQRSTUVWXYZ
MS_KIT_DIGITS=0123456789
# The keys that the harness core reads, for a service of any Stack.
SERVICE_ENV_COMMON_KEYS="STACK SOURCE_REPO DEFAULT_BRANCH"
# The file name of the manifest in a Stack folder.
STACK_MANIFEST=manifest.env
# The keys of a manifest, each one mandatory.
STACK_MANIFEST_KEYS="CONTRACT_VERSION OPTIONAL_OPERATIONS SERVICE_ENV_KEYS TOOLCHAIN"
# The Stack keys of the loaded service: SERVICE_ENV_KEYS of its manifest.
stack_keys=""

# The svc_ variable that holds a service.env key: svc_ and the key in lowercase
# (STACK -> svc_stack, SERVICE_PORT -> svc_service_port), except SOURCE_REPO -> svc_repo.
service_env_var() {
  case "$1" in
    SOURCE_REPO) echo svc_repo ;;
    *) printf 'svc_%s\n' "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" ;;
  esac
}

# in_list <word> <space-separated list>: true when the list holds the word.
in_list() {
  case " $2 " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

# Sets the svc_ variable of each common key and each loaded Stack key to the empty string.
service_env_clear() {
  local key
  for key in $SERVICE_ENV_COMMON_KEYS $stack_keys; do
    printf -v "$(service_env_var "$key")" '%s' ""
  done
}

# Stops with exit 2, after the calling script's own usage when it has one.
service_env_fail() {
  echo "error: $*" >&2
  if declare -F usage >/dev/null; then
    echo >&2
    usage >&2
  fi
  exit 2
}

# service_env_split <line>: sets service_env_key and service_env_value, both
# trimmed, for a KEY=value line. Returns 1 for a blank or comment line, 2 for a
# line that is not KEY=value.
service_env_split() {
  local line="${1%$'\r'}"
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  case "$line" in
    ''|'#'*) return 1 ;;
    *=*) ;;
    *) return 2 ;;
  esac
  service_env_key="${line%%=*}"
  service_env_key="${service_env_key%"${service_env_key##*[![:space:]]}"}"
  service_env_value="${line#*=}"
  service_env_value="${service_env_value#"${service_env_value%%[![:space:]]*}"}"
  [ -n "$service_env_key" ] || return 2
}

# service_env_resolve <project dir> <key> <value>: prints the value as the
# scripts use it (~ for $HOME; a relative path key against the project folder).
service_env_resolve() {
  local dir="$1" key="$2" value="$3"
  case "$value" in
    "~") value="$HOME" ;;
    "~/"*) value="$HOME/${value#"~/"}" ;;
  esac
  case "$key" in
    SOURCE_REPO|FILE_HEADER)
      case "$value" in
        ''|/*) ;;
        *) value="$dir/$value" ;;
      esac
      while [ "${value%/}" != "$value" ] && [ "$value" != "/" ]; do value="${value%/}"; done
      ;;
  esac
  printf '%s\n' "$value"
}

# service_env_get <service.env> <KEY>: prints the resolved value of KEY, the
# last line wins; nothing when the key is absent. Other lines are not checked.
service_env_get() {
  local file="$1" want="$2" line value="" found=""
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    service_env_split "$line" || continue
    if [ "$service_env_key" = "$want" ]; then
      value="$service_env_value"
      found=1
    fi
  done < "$file"
  [ -n "$found" ] || return 0
  service_env_resolve "$(dirname "$file")" "$want" "$value"
}

# stack_folders: the Stack folders that exist, as "a, b", or "none".
stack_folders() {
  local dir list=""
  for dir in "$MS_KIT_STACKS_DIR"/*/; do
    [ -d "$dir" ] || continue
    dir="${dir%/}"
    list="$list, ${dir##*/}"
  done
  list="${list#, }"
  printf '%s\n' "${list:-none}"
}

# stack_manifest_load <stack dir>: parses the manifest of the Stack; never sources it.
# Sets stack_contract_version, stack_optional_operations, stack_keys and
# stack_toolchain. Each list is one space-separated line. Returns 1, with the reason
# on stderr, when the manifest is missing, has a line that is not KEY=value, an
# unknown key or a missing key, or a value of the wrong form. It does not compare the
# contract version: see stack_contract_check.
stack_manifest_load() {
  local dir="$1" file="$1/$STACK_MANIFEST" line rc key seen="" word
  # The characters are listed: a range such as A-Z depends on the locale.
  local key_re="^[$MS_KIT_UPPER][$MS_KIT_UPPER${MS_KIT_DIGITS}_]*\$"
  local tool_re="^[$MS_KIT_LOWER$MS_KIT_UPPER$MS_KIT_DIGITS._-]+:[$MS_KIT_LOWER$MS_KIT_UPPER$MS_KIT_DIGITS._+-]+\$"
  stack_contract_version="" stack_optional_operations="" stack_keys="" stack_toolchain=""
  [ -f "$file" ] || { echo "error: the Stack folder $dir has no manifest ($STACK_MANIFEST)" >&2; return 1; }
  while IFS= read -r line || [ -n "$line" ]; do
    rc=0
    service_env_split "$line" || rc=$?
    case "$rc" in
      1) continue ;;
      2) echo "error: not a KEY=value line in $file: ${line%$'\r'}" >&2; return 1 ;;
    esac
    # A list is kept with single spaces. The words are not expanded: no glob, no command.
    # shellcheck disable=SC2086
    set -f; set -- $service_env_value; set +f
    case "$service_env_key" in
      CONTRACT_VERSION) stack_contract_version="$*" ;;
      OPTIONAL_OPERATIONS) stack_optional_operations="$*" ;;
      SERVICE_ENV_KEYS) stack_keys="$*" ;;
      TOOLCHAIN) stack_toolchain="$*" ;;
      *) echo "error: unknown key '$service_env_key' in $file (the keys: $STACK_MANIFEST_KEYS)" >&2; return 1 ;;
    esac
    in_list "$service_env_key" "$seen" || seen="$seen $service_env_key"
  done < "$file"
  for key in $STACK_MANIFEST_KEYS; do
    in_list "$key" "$seen" || { echo "error: $file has no $key line" >&2; return 1; }
  done
  [ -n "$stack_contract_version" ] || { echo "error: $file has no value for CONTRACT_VERSION" >&2; return 1; }
  case " $stack_optional_operations " in
    "  "|" start stop "|" stop start ") ;;
    *) echo "error: OPTIONAL_OPERATIONS in $file is '$stack_optional_operations': it is empty, or the pair 'start stop'" >&2; return 1 ;;
  esac
  for word in $stack_keys; do
    [[ $word =~ $key_re ]] \
      || { echo "error: '$word' in SERVICE_ENV_KEYS of $file is not a key (A-Z, 0-9 and _)" >&2; return 1; }
    ! in_list "$word" "$SERVICE_ENV_COMMON_KEYS" \
      || { echo "error: SERVICE_ENV_KEYS of $file lists $word, a common key" >&2; return 1; }
  done
  for word in $stack_toolchain; do
    [[ $word =~ $tool_re ]] \
      || { echo "error: '$word' in TOOLCHAIN of $file is not a tool:version entry" >&2; return 1; }
  done
}

# stack_contract_check <stack name>: returns 1, with the reason on stderr, when the loaded
# manifest states another contract version than the harness core.
stack_contract_check() {
  [ "$stack_contract_version" = "$MS_KIT_CONTRACT_VERSION" ] && return 0
  echo "error: the Stack '$1' states CONTRACT_VERSION=$stack_contract_version in its manifest;" \
    "this harness core implements contract version $MS_KIT_CONTRACT_VERSION" >&2
  return 1
}

# stack_of_key <key>: the Stack folders, other than the loaded one, whose manifest lists the key.
stack_of_key() {
  local dir list=""
  for dir in "$MS_KIT_STACKS_DIR"/*/; do
    dir="${dir%/}"
    [ "$dir" != "$stack_dir" ] && [ -f "$dir/$STACK_MANIFEST" ] || continue
    in_list "$1" "$(service_env_get "$dir/$STACK_MANIFEST" SERVICE_ENV_KEYS)" \
      && list="$list, ${dir##*/}"
  done
  printf '%s\n' "${list#, }"
}

# stack_dir_of <stack name>: prints the Stack folder that the name names. Returns 1 when the
# name is not a Stack name, or names no folder. A Stack name is lowercase letters, digits and
# hyphens: no path, and no other case of a folder name on a file system that ignores case.
stack_dir_of() {
  case "$1" in
    ''|*[!"$MS_KIT_LOWER$MS_KIT_DIGITS"-]*) return 1 ;;
  esac
  [ -d "$MS_KIT_STACKS_DIR/$1" ] || return 1
  printf '%s\n' "$MS_KIT_STACKS_DIR/$1"
}

# load_stack <service.env>: reads STACK and loads the manifest of that Stack. Stops with
# exit 2 on a missing or unknown STACK, and with exit 3 on a broken manifest or another
# contract version. Sets stack_name and stack_dir.
load_stack() {
  local file="$1"
  stack_name="$(service_env_get "$file" STACK)"
  if [ -z "$stack_name" ]; then
    echo "error: $file has no value for STACK. Add the line STACK=<stack>; the Stack folders in $MS_KIT_STACKS_DIR: $(stack_folders)" >&2
    exit 2
  fi
  if ! stack_dir="$(stack_dir_of "$stack_name")"; then
    echo "error: STACK=$stack_name in $file names no Stack folder. The Stack folders in $MS_KIT_STACKS_DIR: $(stack_folders)" >&2
    exit 2
  fi
  stack_manifest_load "$stack_dir" || exit 3
  stack_contract_check "$stack_name" || exit 3
}

# project_name_valid <name>: true when the name can be the name of a project folder: not empty,
# no /, and no leading dot. The rule of --project and of the project of HARNESS_SOURCE_REPO.
project_name_valid() {
  case "$1" in
    */*|.*|'') return 1 ;;
  esac
  return 0
}

# source_override_parse: the one parse of HARNESS_SOURCE_REPO. See the header.
source_override_parse() {
  local value="${HARNESS_SOURCE_REPO:-}" project path problem=""
  local form="the form is <project>:<path>: the name of a project folder, a colon, and an absolute path"
  source_override_project="" source_override_path="" source_override_reason=""
  [ -n "$value" ] || return 1
  case "$value" in
    *:*) ;;
    *)
      source_override_reason="HARNESS_SOURCE_REPO='$value' has no colon: $form"
      return 2
      ;;
  esac
  project="${value%%:*}"
  path="${value#*:}"
  if [ -z "$project" ]; then
    problem="has no project before the first colon"
  elif [ -z "$path" ]; then
    problem="has no path after the first colon"
  elif ! project_name_valid "$project"; then
    problem="names the project '$project', which is not a folder name (no /, no leading dot)"
  else
    case "$path" in
      /*) ;;
      *) problem="names the path '$path', which is not absolute" ;;
    esac
  fi
  if [ -n "$problem" ]; then
    source_override_reason="HARNESS_SOURCE_REPO='$value' $problem: $form"
    return 2
  fi
  source_override_project="$project"
  source_override_path="$path"
  return 0
}

load_service_env() {
  local name="$1" projects_dir="$MS_KIT_PROJECTS_DIR" cwd rel file line key value var rc others
  shift

  if [ -z "$name" ]; then
    cwd="$(pwd -P)"
    case "$cwd/" in
      "$projects_dir"/*/*)
        rel="${cwd#"$projects_dir"/}"
        name="${rel%%/*}"
        ;;
      *)
        service_env_fail "no project: pass --project <name>, or run from inside $projects_dir/<name>/"
        ;;
    esac
  fi

  project_name_valid "$name" \
    || service_env_fail "invalid project name: '$name' (expected a folder name under $projects_dir)"
  project_name="$name"
  project_dir="$projects_dir/$name"
  [ -d "$project_dir" ] || service_env_fail "no such project: $project_dir"
  file="$project_dir/service.env"
  [ -f "$file" ] || service_env_fail "project '$name' has no service.env ($file)"

  load_stack "$file"
  service_env_clear

  while IFS= read -r line || [ -n "$line" ]; do
    rc=0
    service_env_split "$line" || rc=$?
    case "$rc" in
      1) continue ;;
      2) echo "error: not a KEY=value line in $file: ${line%$'\r'}" >&2; exit 2 ;;
    esac
    key="$service_env_key"
    if ! in_list "$key" "$SERVICE_ENV_COMMON_KEYS $stack_keys"; then
      others="$(stack_of_key "$key")"
      if [ -n "$others" ]; then
        echo "error: key '$key' in $file belongs to the Stack $others, not to the Stack '$stack_name' of this service" >&2
      else
        echo "error: unknown key '$key' in $file (the keys of the Stack '$stack_name': $SERVICE_ENV_COMMON_KEYS $stack_keys)" >&2
      fi
      exit 2
    fi
    var="$(service_env_var "$key")"
    value="$(service_env_resolve "$project_dir" "$key" "$service_env_value")"
    printf -v "$var" '%s' "$value"
  done < "$file"

  for key in "$@"; do
    var="$(service_env_var "$key")"
    [ -n "${!var:-}" ] || {
      echo "error: $file has no value for $key" >&2
      exit 2
    }
  done
}
