#!/usr/bin/env bash
# standards-gate.sh -- the standards gate (AGENTS.md invariant 2, kit/WORKFLOW.md
# invariant 1, docs/adr/0003, docs/adr/0008).
#
# The gate blocks an edit to a file in a guarded path until the session has read
# every guideline file that the edited path routes to.
#
#   Guarded paths  SOURCE_REPO of every projects/*/service.env in this harness,
#                  read by the one service.env parser, kit/scripts/lib/service-env.sh
#                  (~/ is $HOME, a relative value is relative to its project
#                  folder, the last line wins). The harness root is found from
#                  the location of this script, never from the working directory.
#                  MS_KIT_PROJECTS_DIR and MS_KIT_STACKS_DIR are not read.
#                  Plus the path of the override of the source checkout,
#                  HARNESS_SOURCE_REPO=<project>:<path>, from the environment of
#                  the session, read by the one parse of the value in the same
#                  library: one more guarded path of the named project. The
#                  override adds and never replaces: each SOURCE_REPO stays
#                  guarded. An empty variable is no variable. A path of the
#                  override that is not a folder is guarded as written.
#                  Plus each linked git worktree of a guarded repository (a
#                  SOURCE_REPO or the path of the override), with the project of
#                  that repository. The gate asks git for the list at each edit
#                  (git worktree list), so a worktree that is added during the
#                  session is guarded at the next edit. git lists the main
#                  worktree and each linked worktree of the repository: when a
#                  guarded path is itself a linked worktree, the gate guards the
#                  main worktree and each other linked worktree too. A guarded
#                  path that is a folder below the top folder of a git work tree
#                  gives the same folder in each worktree of that repository:
#                  the gate never guards the rest of the enclosing repository.
#                  git is asked only when the path, or a folder above it, holds
#                  .git. A path that is not a git repository and is in none, a
#                  git that fails, and no git on PATH give no worktree: the gate
#                  still guards the path itself, as before, with no error
#                  message.
#                  guarded_paths holds the one list of the guarded paths.
#   Routes         The common routes, standards/gate-routes.txt, plus the routes
#                  of the Stack of each Service whose guarded path holds the
#                  edited path: stacks/<stack>/gate-routes.txt, where <stack> is
#                  STACK of the service.env of that Service, read by the same
#                  parser. The Service of the path of the override is the project
#                  that the override names. The Service of a linked worktree is
#                  the Service of its guarded repository. Two Services with one
#                  guarded path (also the path of the override and the SOURCE_REPO
#                  of another Service, or a worktree of the repositories of two
#                  Services): the routes of both Stacks apply. A route of another
#                  Stack never applies. All route files have one format (the header
#                  of standards/gate-routes.txt). Every matching row applies. This
#                  script holds no route list: a new route is a new row in a file.
#   Guidelines     A guideline is a file of the common tree (standards/GUIDELINES.md,
#                  standards/guidelines/*.md) or of a Stack folder
#                  (stacks/<stack>/GUIDELINES.md, stacks/<stack>/guidelines/*.md).
#                  A route names it by its path from the harness root.
#
# Wired as two hooks in .claude/settings.json:
#
#   pre   PreToolUse  (Write|Edit|MultiEdit|NotebookEdit). Exit 2 blocks the
#         edit and the message on stderr names each unread guideline with the
#         reason from its route row.
#   post  PostToolUse (Read|Bash|Grep|Glob). Records each guideline path that
#         the tool call names. Always exits 0.
#
# The read set is a file per session id under $TMPDIR, so a new session starts
# with no reads. There is no bypass: no warn-only mode, and no environment variable
# that removes a guard. HARNESS_SOURCE_REPO can only make the gate guard more: it
# adds one guarded path, and a value of the wrong form blocks each edit.
#
# What counts as a read: a path in the tool INPUT (the file a Read opened, the
# command a Bash call ran, the path a Grep searched) that resolves to a guideline
# of this harness: of its common tree or of one of its Stack folders. A relative
# path resolves against the cwd of the payload, or against the hook's own working
# directory when the payload has none. The tool RESPONSE is never searched: a
# routing table names guidelines, so its text must not unlock the files it routes to.
#
# Fail closed:
#   - HARNESS_SOURCE_REPO has the wrong form (no colon, an empty part, a project
#     that is not a folder name, or a path that is not absolute): each edit of the
#     session is blocked, also an edit outside each guarded path. The gate cannot
#     tell which path to guard. The message names the variable and the form
#     <project>:<path>.
#   - HARNESS_SOURCE_REPO names a project with no folder, or with no service.env,
#     in this harness: each edit in the path of the override, and in each linked
#     git worktree of it, is blocked, and the message names the project. An edit
#     outside them passes.
#   - The payload has no target path that the gate can read (it is not JSON, or
#     the field has an unknown name), but its raw text names a guarded path (a
#     SOURCE_REPO, the path of the override, or a linked git worktree of one of
#     them, in the form that git lists: its physical path): only the base set
#     ('*' rows) of the common routes and of the route file of the Stack of that
#     Service is required.
#   - The common route file is missing, cannot be read, or has a row that is not
#     three fields with a value in each: a guarded edit is blocked.
#   - A Service with no STACK value, with a STACK that names no Stack folder (a
#     Stack name is lowercase letters, digits and hyphens), or with a Stack whose
#     route file is missing, cannot be read or has such a row: each edit in its
#     guarded paths (its SOURCE_REPO, the path of the override when the override
#     names it, and each linked git worktree of them) is blocked, also when
#     another Service with the same path has a valid STACK. The message names the
#     project folder and the key. A missing value never means "no rules".
#   - The gate itself fails in pre mode: the edit is blocked.
#   - kit/scripts/lib/service-env.sh is missing or broken (also: it has no parse of
#     the override): the gate cannot read SOURCE_REPO. It blocks an edit whose
#     payload names /<folder>/, where <folder> is the last folder of any SOURCE_REPO
#     line as written, or of the value of HARNESS_SOURCE_REPO as written, and lets
#     every other edit pass, so an edit outside every repository still works. The
#     library holds the one parse of the override, so this mode finds no wrong form.
#     This mode asks git for no worktree.
#
# Known limits, by design:
#   - Bash is not intercepted. A `sed -i`, a `>` redirect or a heredoc into a
#     source repository passes. No path-certain rule can tell from a command
#     string whether it writes under a path (docs/adr/0003).
#   - A path that is only named counts as read: `grep x standards/GUIDELINES.md`
#     records GUIDELINES.md. A glob such as `cat standards/guidelines/*.md` is
#     expanded when the post hook runs, and records each guideline it matches.
#   - The gate fires only in agent sessions that load this harness's
#     .claude/settings.json. A session started inside a source repository is
#     guarded by the AGENTS.md invariant alone.
#   - A project is registered only under projects/ of this harness;
#     MS_KIT_PROJECTS_DIR is not read, so it cannot hide a repository.
#   - A harness root whose path holds whitespace is not supported.

set -uo pipefail

MODE="${1:-}"
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HOOK_DIR/.." && pwd)"
ROOT_PHYSICAL="$(cd "$ROOT" && pwd -P)"
ROUTES="$ROOT/standards/gate-routes.txt"
PROJECTS="$ROOT/projects"
STACKS="$ROOT/stacks"
# The file name of the route file, in standards/ and in each Stack folder.
ROUTE_FILE=gate-routes.txt
READS_DIR="${TMPDIR:-/tmp}/ai-dev-harness-standards-gate"
TAB="$(printf '\t')"

SERVICE_ENV_LIB="$ROOT/kit/scripts/lib/service-env.sh"
service_env_lib=""
# The variables of the kit tests never move the folders that the gate reads.
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR
# shellcheck source=../kit/scripts/lib/service-env.sh
if [ -f "$SERVICE_ENV_LIB" ] && source "$SERVICE_ENV_LIB" > /dev/null 2>&1 \
  && declare -F service_env_get > /dev/null && declare -F stack_dir_of > /dev/null \
  && declare -F source_override_parse > /dev/null; then
  service_env_lib=1
  # The Stack folders of this harness, in the form that the messages print.
  MS_KIT_STACKS_DIR="$STACKS"
fi

PYTHON=/usr/bin/python3
[ -x "$PYTHON" ] || PYTHON="$(command -v python3 2>/dev/null || echo python3)"

# Reads the hook payload (JSON on stdin) without jq. Prints the session id, then:
#   pre   the target path of the edit (normalized), then its real path
#   post  the cwd, then every string in the payload except the tool response
# Exits non-zero when the payload is not a JSON object.
PARSER="$(cat <<'PY'
import json, os, sys

mode = sys.argv[1]
try:
    data = json.loads(sys.stdin.read())
except Exception:
    sys.exit(3)
if not isinstance(data, dict):
    sys.exit(3)

# Claude Code sends tool_input as an object; Copilot CLI sends toolArgs as a JSON string.
tool_input = data.get("tool_input")
if not isinstance(tool_input, dict):
    args = data.get("toolArgs")
    if isinstance(args, str):
        try:
            args = json.loads(args)
        except Exception:
            args = None
    tool_input = args if isinstance(args, dict) else {}

def field(name):
    for source in (data, tool_input):
        value = source.get(name)
        if isinstance(value, str) and value:
            return value.replace("\n", " ")
    return ""

out = [field("session_id")]
cwd = field("cwd")

if mode == "pre":
    target = field("file_path") or field("notebook_path") or field("path")
    if target.startswith("~/"):
        target = os.path.expanduser(target)
    if target and not os.path.isabs(target):
        target = os.path.join(cwd, target) if os.path.isabs(cwd) else ""
    if target:
        out += [os.path.normpath(target), os.path.realpath(target)]
else:
    out.append(cwd)
    skipped = {"tool_response", "toolResult", "tool_result", "tool_output"}

    def strings(value):
        if isinstance(value, str):
            yield value
        elif isinstance(value, dict):
            for key, item in value.items():
                if key not in skipped:
                    yield from strings(item)
        elif isinstance(value, list):
            for item in value:
                yield from strings(item)

    out += list(strings(data))

sys.stdout.write("\n".join(out) + "\n")
PY
)"

payload="$(cat)"

parse_payload() {
  printf '%s' "$payload" | "$PYTHON" -c "$PARSER" "$1" 2>/dev/null
}

# The read set of a session. The id is sanitized: it becomes a file name.
reads_file_for() {
  local id
  id="$(printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_')"
  [ -n "$id" ] || id="unknown"
  printf '%s/%s.reads' "$READS_DIR" "$id"
}

# The guarded paths, in one place. One line per form of each guarded path:
# <project><TAB><path><TAB><origin><TAB><worktree_of>. The guarded repositories are the
# SOURCE_REPO of each project (origin SOURCE_REPO) and the path of the override (origin
# HARNESS_SOURCE_REPO), with the project that it names; <worktree_of> is '-' for them. Each
# path in a git worktree gets the project and the origin of its guarded repository, and
# <worktree_of> is the path of the
# repository. The override only adds lines: it removes none. The function runs in a subshell:
# repo_forms changes the working directory.
guarded_paths() (
  local env dir name repo
  for env in "$PROJECTS"/*/service.env; do
    [ -f "$env" ] || continue
    dir="${env%/service.env}"
    name="${dir##*/}"
    repo="$(service_env_get "$env" SOURCE_REPO)"
    [ -n "$repo" ] || continue
    repo_forms "$name" "$repo" SOURCE_REPO
    repo_worktrees "$name" "$repo" SOURCE_REPO
  done
  if [ -n "$source_override_project" ]; then
    repo="$source_override_path"
    while [ "${repo%/}" != "$repo" ] && [ "$repo" != "/" ]; do repo="${repo%/}"; done
    repo_forms "$source_override_project" "$repo" HARNESS_SOURCE_REPO
    repo_worktrees "$source_override_project" "$repo" HARNESS_SOURCE_REPO
  fi
)

# repo_forms <project> <path> <origin> [<worktree_of>]: the lines of one guarded path. Both the path
# as written (normalized) and its physical form are listed, so an edit through a symlink and
# an edit to the real path both match. A path that is not a folder, or that cd cannot enter,
# is listed as written. <worktree_of> is '-' when it is not given. The forms come from cd and $PWD,
# with no subshell, so that a worktree adds no process. Each path is absolute. The caller
# runs in a subshell, so the change of the working directory stays there.
repo_forms() {
  local logical physical worktree_of="${4:--}"
  if [ -d "$2" ] && cd "$2" 2>/dev/null; then
    logical="$PWD"
    cd -P . 2>/dev/null && physical="$PWD" || physical="$logical"
    printf '%s\t%s\t%s\t%s\n%s\t%s\t%s\t%s\n' "$1" "$logical" "$3" "$worktree_of" "$1" "$physical" "$3" "$worktree_of"
  else
    printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$worktree_of"
  fi
}

# repo_worktrees <project> <path> <origin>: the lines of the guarded path in each git worktree
# of its repository, from git at each call. git lists the main worktree and each linked
# worktree of the repository, also the one that holds the path. A path that is the top folder
# of its worktree gives each worktree. A path in a folder below the top folder gives the same
# folder in each worktree, and never the rest of the enclosing repository. git is asked only
# when the path, or a folder above it, holds .git (a folder for a main worktree, a file for a
# linked worktree): the walk up starts no process. A git variable of the session (GIT_DIR and
# others) could name another repository, so the call drops them. A path that is in no git
# repository, a git that fails, and no git on PATH give no line and no message. The caller
# runs in a subshell, so the change of the working directory stays there.
repo_worktrees() {
  local physical dir list line worktrees="" top="" top_physical="" folder
  [ -d "$2" ] && cd "$2" 2>/dev/null && cd -P . 2>/dev/null || return 0
  physical="$PWD"
  dir="${physical%/}"
  until [ -e "$dir/.git" ]; do
    [ -n "$dir" ] || return 0
    dir="${dir%/*}"
  done
  list="$(unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
    git -C "$physical" worktree list --porcelain 2>/dev/null)" || return 0
  # The worktree that holds the path is the longest listed path above it, in its physical form.
  while IFS= read -r line; do
    case "$line" in
      "worktree /"*) ;;
      *) continue ;;
    esac
    line="${line#worktree }"
    worktrees="${worktrees}${line}"$'\n'
    cd "$line" 2>/dev/null && cd -P . 2>/dev/null || continue
    case "$physical/" in
      "${PWD%/}/"*) [ "${#PWD}" -le "${#top_physical}" ] || { top="$line"; top_physical="$PWD"; } ;;
    esac
  done <<EOF
$list
EOF
  [ -n "$top" ] || return 0
  folder="${physical#"${top_physical%/}"}"
  while IFS= read -r line; do
    [ -z "$line" ] || repo_forms "$1" "$line$folder" "$3" "$2"
  done <<EOF
$worktrees
EOF
}

# Route rows of one route file that apply: <guideline><TAB><reason>, in file
# order. `routes <file> <path>` gives the rows whose pattern matches the path;
# `routes <file> --base` gives the '*' rows only. The caller drops duplicates.
routes() {
  local file="$1" target="$2" pattern guideline reason
  awk -F'|' '
    /^[[:space:]]*(#|$)/ { next }
    NF < 3 { next }
    { for (i = 1; i <= 3; i++) gsub(/^[[:space:]]+|[[:space:]]+$/, "", $i); print $1 "\t" $2 "\t" $3 }
  ' "$file" | while IFS="$TAB" read -r pattern guideline reason; do
    [ -n "$guideline" ] || continue
    if [ "$target" = "--base" ]; then
      [ "$pattern" = "*" ] || continue
      printf '%s\t%s\n' "$guideline" "$reason"
    else
      # Unquoted on purpose: the pattern is a glob.
      case "$target" in
        $pattern) printf '%s\t%s\n' "$guideline" "$reason" ;;
      esac
    fi
  done
}

# Prints the guideline that an absolute path names in this harness, as its path
# from the harness root, or nothing. A guideline is standards/GUIDELINES.md,
# standards/guidelines/<name>.md, stacks/<stack>/GUIDELINES.md or
# stacks/<stack>/guidelines/<name>.md.
guideline_of() {
  local path="$1" dir rel candidate stack
  dir="${path%/*}"
  candidate="$path"
  if [ -d "$dir" ]; then
    candidate="$(cd "$dir" && pwd -P)/${path##*/}"
  fi
  for candidate in "$candidate" "$path"; do
    rel=""
    case "$candidate" in
      "$ROOT_PHYSICAL/"*) rel="${candidate#"$ROOT_PHYSICAL/"}" ;;
      "$ROOT/"*) rel="${candidate#"$ROOT/"}" ;;
    esac
    case "$rel" in
      standards/GUIDELINES.md|standards/guidelines/*.md)
        printf '%s\n' "$rel"
        return
        ;;
      stacks/*/*)
        stack="${rel#stacks/}"
        stack="${stack%%/*}"
        case "${rel#stacks/"$stack"/}" in
          GUIDELINES.md|guidelines/*.md)
            printf '%s\n' "$rel"
            return
            ;;
        esac
        ;;
    esac
  done
}

# Prints the guideline of every file that a glob path matches; nothing for a
# glob that matches no guideline of this harness.
guidelines_of_glob() {
  local IFS=$'\n' match
  # Unquoted on purpose: the path is a glob.
  for match in $1; do
    [ -f "$match" ] && guideline_of "$match"
  done
  return 0
}

post_main() {
  local parsed session cwd text token path found=""
  parsed="$(parse_payload post)" || return 0
  session="$(printf '%s\n' "$parsed" | sed -n 1p)"
  cwd="$(printf '%s\n' "$parsed" | sed -n 2p)"
  case "$cwd" in
    /*) ;;
    *) cwd="$(pwd)" ;;
  esac
  text="$(printf '%s\n' "$parsed" | sed 1,2d)"

  while IFS= read -r token; do
    [ -n "$token" ] || continue
    case "$token" in
      "~/"*) path="$HOME/${token#"~/"}" ;;
      /*) path="$token" ;;
      *) path="$cwd/$token" ;;
    esac
    token="$(guideline_of "$path")"
    [ -n "$token" ] && found="${found}${token}"$'\n'
  done <<EOF
$(printf '%s\n' "$text" | grep -oE '[A-Za-z0-9._/~-]*(GUIDELINES\.md|guidelines/[A-Za-z0-9._/-]+\.md)' || true)
EOF

  # A glob (cat standards/guidelines/*.md, cat stacks/*/guidelines/*.md) counts as
  # a read of each guideline of this harness that it matches.
  while IFS= read -r token; do
    token="$(printf '%s' "$token" | tr -d "'\"")"
    case "$token" in
      *standards*|*stacks*|*guidelines*|*GUIDELINES*) ;;
      *) continue ;;
    esac
    case "$token" in
      "~/"*) path="$HOME/${token#"~/"}" ;;
      /*) path="$token" ;;
      *) path="$cwd/$token" ;;
    esac
    token="$(guidelines_of_glob "$path")"
    [ -n "$token" ] && found="${found}${token}"$'\n'
  done <<EOF
$(printf '%s\n' "$text" | grep -oE "[^[:space:];|&<>()\`]*[*?[][^[:space:];|&<>()\`]*" || true)
EOF

  [ -n "$found" ] || return 0
  mkdir -p "$READS_DIR"
  printf '%s' "$found" | sort -u >> "$(reads_file_for "$session")"
}

# Without the service.env library: block an edit whose payload names the last
# folder of any SOURCE_REPO line as written, or of the value of HARNESS_SOURCE_REPO
# as written. Deliberately cruder than the parser: it can only block more, never
# less, than the parser would.
pre_without_lib() {
  local env value
  for env in "$PROJECTS"/*/service.env; do
    [ -f "$env" ] || continue
    while IFS= read -r value; do
      crude_block "${value#*=}" "a SOURCE_REPO in" "$env" || return 2
    done <<EOF
$(grep 'SOURCE_REPO' "$env" | grep '=')
EOF
  done
  # The library holds the one parse of the override, so a wrong form is not found here.
  [ -z "${HARNESS_SOURCE_REPO:-}" ] \
    || crude_block "$HARNESS_SOURCE_REPO" "the value of" HARNESS_SOURCE_REPO || return 2
  return 0
}

# crude_block <value> <what> <where>: returns 2, with the block message, when the payload
# names /<folder>/, where <folder> is the last folder of the value as written.
crude_block() {
  local value folder
  value="$(printf '%s' "$1" | tr -d '[:space:]')"
  while [ "${value%/}" != "$value" ]; do value="${value%/}"; done
  folder="${value##*/}"
  case "$folder" in ''|'~'|.|..) return 0 ;; esac
  printf '%s' "$payload" | grep -qF -- "/$folder/" || return 0
  {
    echo "BLOCKED by the standards gate: it cannot read service.env, because"
    echo "  $SERVICE_ENV_LIB"
    echo "is missing or broken. This edit names the folder '$folder' of $2"
    echo "  $3"
    echo "Restore kit/scripts/lib/service-env.sh."
  } >&2
  return 2
}

# Appends a word to a newline-separated list once: add_once <list> <word>.
add_once() {
  case $'\n'"$1"$'\n' in
    *$'\n'"$2"$'\n'*) printf '%s\n' "$1" ;;
    $'\n\n') printf '%s\n' "$2" ;;
    *) printf '%s\n%s\n' "$1" "$2" ;;
  esac
}

# route_file_problem <file>: prints why the gate cannot use a route file that exists:
# it cannot be read, or a row is not three fields with a value in each. Prints nothing
# when the file is usable. A row that the gate skipped would remove a rule, so the
# gate blocks instead.
route_file_problem() {
  if [ ! -r "$1" ]; then
    echo "the route file cannot be read: $1"
    return
  fi
  awk -F'|' '
    /^[[:space:]]*(#|$)/ { next }
    {
      ok = (NF == 3)
      for (i = 1; ok && i <= 3; i++) { f = $i; gsub(/^[[:space:]]+|[[:space:]]+$/, "", f); if (f == "") ok = 0 }
      if (!ok) { printf "a row is not <pattern> | <guideline> | <reason>: %s:%d\n", FILENAME, NR; exit }
    }
  ' "$1" 2>/dev/null || echo "the route file cannot be read: $1"
}

# stack_routes_of <project>: prints the route file of the Stack of the project.
# Returns 1, and prints the reason on stdout, when the project has no folder or no
# service.env, has no valid STACK, or its Stack has no route file that the gate can use.
# Only the override can name a project with no folder or no service.env: each SOURCE_REPO
# comes from a service.env.
stack_routes_of() {
  local env="$PROJECTS/$1/service.env" stack dir problem
  if [ ! -d "$PROJECTS/$1" ]; then
    echo "this project folder does not exist. HARNESS_SOURCE_REPO names the project '$1'."
    return 1
  fi
  if [ ! -f "$env" ]; then
    echo "this project folder has no service.env. HARNESS_SOURCE_REPO names the project '$1'."
    echo "      $env"
    return 1
  fi
  stack="$(service_env_get "$env" STACK)"
  if [ -z "$stack" ]; then
    echo "service.env has no value for STACK. Add the line STACK=<stack>."
    echo "      The Stack folders in $STACKS: $(stack_folders)"
    return 1
  fi
  if ! dir="$(stack_dir_of "$stack")"; then
    echo "STACK=$stack names no Stack folder."
    echo "      The Stack folders in $STACKS: $(stack_folders)"
    return 1
  fi
  if [ ! -f "$dir/$ROUTE_FILE" ]; then
    echo "the Stack '$stack' of STACK has no route file:"
    echo "      $dir/$ROUTE_FILE"
    return 1
  fi
  problem="$(route_file_problem "$dir/$ROUTE_FILE")"
  if [ -n "$problem" ]; then
    echo "the route file of the Stack '$stack' of STACK is broken:"
    echo "      $problem"
    return 1
  fi
  printf '%s\n' "$dir/$ROUTE_FILE"
}

# override_line [worktree]: the line of a block message for an edit in the path of the
# override, or in a git worktree of it.
override_line() {
  if [ "${1:-}" = worktree ]; then
    echo "The path is in a git worktree of the source checkout that HARNESS_SOURCE_REPO names"
    echo "for the project '$source_override_project': $source_override_path"
  else
    echo "The path is in the source checkout that HARNESS_SOURCE_REPO names for the project"
    echo "'$source_override_project': $source_override_path"
  fi
}

# hit_lines <hits>: prints the lines of a block message that say how the gate guards the edited
# path. <hits> holds one line <origin><TAB><worktree_of> for each guarded path that holds the
# edited path: the last two fields of its line of guarded_paths. An edit in a guarded repository
# itself names the override only when it is in the path of the override. An edit only in a git
# worktree of a guarded repository says so, and names the override when it is a worktree of the
# path of the override.
hit_lines() {
  local origin worktree_of direct="" override="" worktree=""
  while IFS="$TAB" read -r origin worktree_of; do
    [ -n "$origin" ] || continue
    if [ "$worktree_of" = - ]; then
      direct=1
      [ "$origin" != HARNESS_SOURCE_REPO ] || override=direct
    elif [ "$origin" = HARNESS_SOURCE_REPO ]; then
      [ "$override" = direct ] || override=worktree
    else
      [ -n "$worktree" ] || worktree="$worktree_of"
    fi
  done <<EOF
$1
EOF
  if [ -n "$direct" ]; then
    [ "$override" != direct ] || override_line
  elif [ -n "$override" ]; then
    override_line worktree
  else
    echo "The path is in a git worktree of the source repository: $worktree"
  fi
}

# override_hit <hits>: true when a hit (see hit_lines) is the path of the override, or a git
# worktree of it.
override_hit() {
  case $'\n'"$1" in
    *$'\n'"HARNESS_SOURCE_REPO$TAB"*) return 0 ;;
  esac
  return 1
}

pre_main() {
  local parsed session target="" candidate projects="" project name path required \
    missing="" reads_file guideline reason unparsed="" route_files file answer problems="" who \
    problem origin worktree_of paths hits=""
  if [ -z "$service_env_lib" ]; then
    pre_without_lib
    return
  fi

  # The override of the source checkout, read by the one parse of the value. A value of the
  # wrong form blocks each edit of the session: the gate cannot tell which path to guard.
  source_override_parse
  if [ "$?" = 2 ]; then
    {
      echo "BLOCKED by the standards gate: the value of HARNESS_SOURCE_REPO has the wrong form."
      echo "  $source_override_reason"
      echo "The gate cannot tell which path the value asks it to guard, so it blocks each edit"
      echo "of this session. Correct the value, or unset the variable, then retry the edit."
    } >&2
    return 2
  fi

  parsed="$(parse_payload pre)" || parsed=""
  session="$(printf '%s\n' "$parsed" | sed -n 1p)"
  # The list of the guarded paths, once per edit: it asks git for the worktrees.
  paths="$(guarded_paths)"

  # Find each guarded path (guarded_paths) that holds the target: two Services can have
  # one guarded path, also through the override or a git worktree. The target is the first
  # path form that a guarded path holds.
  while IFS= read -r candidate; do
    [ -n "$candidate" ] || continue
    while IFS="$TAB" read -r name path origin worktree_of; do
      [ -n "$path" ] || continue
      case "$candidate" in
        "$path"/*)
          projects="$(add_once "$projects" "$name")"
          [ -n "$target" ] || target="$candidate"
          hits="${hits}${origin}${TAB}${worktree_of}"$'\n'
          ;;
      esac
    done <<EOF
$paths
EOF
  done <<EOF
$(printf '%s\n' "$parsed" | sed 1d)
EOF

  if [ -z "$projects" ]; then
    # A target path that lies outside every repository is not the gate's business.
    [ -z "$(printf '%s\n' "$parsed" | sed -n 2p)" ] || return 0
    # No target path could be read: fail closed if the raw payload names a guarded path.
    while IFS="$TAB" read -r name path origin worktree_of; do
      [ -n "$path" ] || continue
      if printf '%s' "$payload" | grep -qF -- "$path/"; then
        projects="$(add_once "$projects" "$name")"
        [ -n "$target" ] || target="(unparsed hook payload that names $path/)"
        unparsed=1
        hits="${hits}${origin}${TAB}${worktree_of}"$'\n'
      fi
    done <<EOF
$paths
EOF
    [ -n "$projects" ] || return 0
  fi

  who=""
  while IFS= read -r project; do
    [ -n "$project" ] || continue
    who="${who:+$who, }'$project'"
  done <<EOF
$projects
EOF
  case "$who" in
    *,*) who="the projects $who" ;;
    *) who="project $who" ;;
  esac

  if [ ! -f "$ROUTES" ]; then
    {
      echo "BLOCKED by the standards gate: the route file is missing."
      echo "  $ROUTES"
      echo "The gate cannot tell which guidelines this edit needs, so it blocks"
      echo "every edit in a guarded path. Restore standards/$ROUTE_FILE."
    } >&2
    return 2
  fi
  problem="$(route_file_problem "$ROUTES")"
  if [ -n "$problem" ]; then
    {
      echo "BLOCKED by the standards gate: $problem"
      echo "The gate cannot tell which guidelines this edit needs, so it blocks"
      echo "every edit in a guarded path. Fix standards/$ROUTE_FILE (bash standards/check-routes.sh)."
    } >&2
    return 2
  fi

  # The routes of the edit: the common routes, plus the routes of the Stack of each
  # Service that holds the path. A Service with no valid STACK blocks the edit.
  route_files="$ROUTES"
  while IFS= read -r project; do
    [ -n "$project" ] || continue
    if answer="$(stack_routes_of "$project")"; then
      route_files="$(add_once "$route_files" "$answer")"
    else
      problems="${problems}  $PROJECTS/$project: $answer"$'\n'
    fi
  done <<EOF
$projects
EOF

  if [ -n "$problems" ]; then
    {
      echo "BLOCKED by the standards gate."
      echo
      echo "You are about to edit a file in the source repository of $who:"
      echo "  $target"
      hit_lines "$hits"
      echo
      echo "The routes of an edit come from the Stack that STACK names in the service.env of"
      echo "the project folder. With no project folder, no service.env, no valid STACK, or no"
      echo "usable route file of the Stack, the gate cannot tell which guidelines this edit"
      echo "needs, so it blocks each edit in this source repository:"
      echo
      printf '%s' "$problems"
      echo
      echo "Fix STACK in the service.env of the project folder, or the route file of the"
      echo "Stack (bash standards/check-routes.sh), then retry the edit."
      if override_hit "$hits"; then
        echo "For the path of HARNESS_SOURCE_REPO, the project before the first colon must be"
        echo "a folder in $PROJECTS with a service.env."
      fi
    } >&2
    return 2
  fi

  required="$(
    while IFS= read -r file; do
      if [ -n "$unparsed" ]; then routes "$file" --base; else routes "$file" "$target"; fi
    done <<EOF
$route_files
EOF
  )"
  # Once per guideline, in file order: the reason of the first row.
  required="$(printf '%s\n' "$required" | awk -F'\t' 'NF && !seen[$1]++')"

  reads_file="$(reads_file_for "$session")"
  while IFS="$TAB" read -r guideline reason; do
    [ -n "$guideline" ] || continue
    if [ -f "$reads_file" ] && grep -qxF -- "$guideline" "$reads_file"; then
      continue
    fi
    missing="${missing}${guideline}${TAB}${reason}"$'\n'
  done <<EOF
$required
EOF

  [ -n "$missing" ] || return 0

  {
    echo "BLOCKED by the standards gate."
    echo
    echo "You are about to edit a file in the source repository of $who:"
    echo "  $target"
    hit_lines "$hits"
    if [ -n "$unparsed" ]; then
      echo "The gate could not read the target path from the hook payload, so only the base"
      echo "set applies."
    fi
    echo
    echo "AGENTS.md invariant 2: read the guideline files that this edit routes to first."
    echo "Still unread in this session:"
    echo
    while IFS="$TAB" read -r guideline reason; do
      [ -n "$guideline" ] || continue
      echo "  $ROOT/$guideline"
      echo "      why: $reason"
    done <<EOF
$missing
EOF
    echo
    echo "Read them, then retry the edit. Reading a routing table (GUIDELINES.md) alone is"
    echo "not enough: the gate requires the files it routes this path to."
  } >&2
  return 2
}

case "$MODE" in
  post)
    ( post_main ) || true
    exit 0
    ;;
  pre)
    ( pre_main )
    rc=$?
    case "$rc" in
      0|2) exit "$rc" ;;
    esac
    echo "BLOCKED: the standards gate failed (exit $rc), so it blocks the edit." >&2
    exit 2
    ;;
  *)
    echo "usage: standards-gate.sh {pre|post}" >&2
    exit 1
    ;;
esac
