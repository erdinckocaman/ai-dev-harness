#!/usr/bin/env bash
#
# set-version.sh — read, set or bump the version of a service.
#
# The neutral entry point of the operation version of the Stack contract (stacks/CONTRACT.md,
# "version"). It keeps the three forms, the strict MAJOR.MINOR.PATCH rule and the bump
# arithmetic. It reads STACK in the service.env of the project, and the version script of that
# Stack (lib/entry.sh) does the two acts that know the files of the service:
#   read            prints the current version;
#   set <version>   sets the version in each file that holds it, and checks its own edit.
# It names no build tool.
#
# Usage:
#   set-version.sh                 Print the current version and the usage.
#   set-version.sh <X.Y.Z>         Set the version to an exact value.
#   set-version.sh bump [patch|minor|major]
#                                  Increment a segment (default: patch).
#                                    1.2.5 -> bump        -> 1.2.6
#                                    1.2.5 -> bump minor  -> 1.3.0
#                                    1.2.5 -> bump major  -> 2.0.0
#
# The current version and the target must be strict MAJOR.MINOR.PATCH. The set form calls set
# also when the target is the current version: a file can drift from the others, and set
# corrects it. After set, a second read must give the target.
#
# The script edits files only. It does not run git, and does not commit, tag or build:
# committing the change is up to you. This script lives in the workspace, not in the code
# repo. Runs on bash 3.2.
#
# Exit status: 0 read, set, or nothing to change; 1 the set failed, or a second read does not
# give the target; 2 usage error (a target that is not strict MAJOR.MINOR.PATCH, an unknown bump
# segment); 3 could not run (the Stack cannot read the version, the current version is not
# strict MAJOR.MINOR.PATCH, a broken Stack). A status of the Stack script reaches the caller
# unchanged.

set -uo pipefail

# shellcheck source=lib/entry.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib/entry.sh"

readonly VERSION_RE='^[0-9]+\.[0-9]+\.[0-9]+$'

usage() {
  cat <<'EOF'
Usage:
  set-version.sh                 Print the current version and the usage.
  set-version.sh <X.Y.Z>         Set the version to an exact value.
  set-version.sh bump [patch|minor|major]
                                 Increment a segment (default: patch).
                                   1.2.5 -> bump        -> 1.2.6
                                   1.2.5 -> bump minor  -> 1.3.0
                                   1.2.5 -> bump major  -> 2.0.0

Options:
  --project <name>  The service project (a folder under projects/, with a service.env).
                    Default: the project the working directory is in.
  --repo <path>     The source repository. Without --repo: the path of HARNESS_SOURCE_REPO
                    when its value <project>:<path> names this project, else SOURCE_REPO of
                    the project's service.env.

Sets the version in each file of the service that holds it, with the version operation of
its Stack (STACK in service.env). A version is strict MAJOR.MINOR.PATCH. No git, no commit,
no tag, no build.

Exit: 0 done, 1 the set failed, 2 usage error, 3 could not run.
EOF
}

# could_not_run <reason> — prints the result line of could not run, and exits 3.
could_not_run() {
  echo "version: could not run: $1"
  exit 3
}

# version_read — runs the act read of the Stack. Sets read_version to its output. Stops with
# the status of the Stack when it is not 0, and with 3 when the output is not one line. The
# output goes through a temp file, not $(...): entry_exec sets entry_status, and a subshell
# would lose it.
version_read() {
  local file
  file="$(mktemp "${TMPDIR:-/tmp}/set-version.XXXXXX")" || could_not_run "cannot make a temp file"
  entry_args=(read)
  entry_exec version > "$file"
  read_version="$(cat "$file")"
  rm -f "$file"
  if [ "$entry_status" -ne 0 ]; then
    [ -z "$read_version" ] || printf '%s\n' "$read_version"
    exit "$entry_status"
  fi
  case "$read_version" in
    ''|*$'\n'*)
      could_not_run "the read of the Stack '$MS_KIT_STACK' gives no version line: '$read_version'"
      ;;
  esac
}

# --- The form ----------------------------------------------------------------------------------

entry_parse "$@"
form=(${entry_args[@]+"${entry_args[@]}"})
segment=""
target=""
if [ ${#form[@]} -gt 0 ]; then
  case "${form[0]}" in
    bump)
      [ ${#form[@]} -le 2 ] || service_env_fail "too many arguments for 'bump': ${form[*]}"
      segment="${form[1]:-patch}"
      case "$segment" in
        patch|minor|major) ;;
        *) service_env_fail "unknown bump segment '$segment' (expected: patch, minor, or major)" ;;
      esac
      ;;
    -*)
      service_env_fail "unknown option: ${form[0]}"
      ;;
    *)
      [ ${#form[@]} -eq 1 ] || service_env_fail "too many arguments; expected a single version: ${form[*]}"
      target="${form[0]}"
      [[ "$target" =~ $VERSION_RE ]] \
        || service_env_fail "invalid version '$target'; expected strict MAJOR.MINOR.PATCH (e.g. 1.3.0)"
      ;;
  esac
fi

# --- Read --------------------------------------------------------------------------------------

entry_prepare
version_read
current="$read_version"
[[ "$current" =~ $VERSION_RE ]] \
  || could_not_run "the current version '$current' is not strict MAJOR.MINOR.PATCH; refusing to guess"

if [ ${#form[@]} -eq 0 ]; then
  echo "current version: $current"
  echo
  usage
  exit 0
fi

# --- Set ---------------------------------------------------------------------------------------

if [ -n "$segment" ]; then
  IFS='.' read -r major minor patch <<< "$current"
  # 10# reads a segment with a leading zero as a decimal number, not an octal one.
  major=$((10#$major)) minor=$((10#$minor)) patch=$((10#$patch))
  case "$segment" in
    major) major=$((major + 1)); minor=0; patch=0 ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    patch) patch=$((patch + 1)) ;;
  esac
  target="$major.$minor.$patch"
fi

echo "repo: $MS_KIT_REPO"
echo "current version: $current"
echo "target version: $target"
entry_args=(set "$target")
entry_exec version
[ "$entry_status" -eq 0 ] || exit "$entry_status"

# The second read: the Stack must now give the target.
version_read
if [ "$read_version" != "$target" ]; then
  echo "version: failed: a second read gives '$read_version', not the target '$target'"
  exit 1
fi
exit 0
