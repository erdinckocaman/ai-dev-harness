#!/usr/bin/env bash
#
# version — the operation version of the Stack (../../CONTRACT.md, "version"). The entry point
# kit/scripts/set-version.sh calls it in the source repository; no caller runs it directly.
#
# A Maven reactor holds its version in each pom.xml: the root <version>, and the
# <parent><version> of each child module. A Helm chart holds it once more, as appVersion in
# Chart.yaml. The two acts:
#   read            prints the root version: the first <version> after the line of the root
#                   pom.xml that holds <artifactId>ROOT_ARTIFACT_ID</artifactId> (lib/pom.sh).
#                   The <version> of the Spring Boot parent is above that line.
#   set <version>   sets the version in each file that holds it: each <version> tag with the
#                   current version in each pom.xml, and appVersion in each Chart.yaml. It sets
#                   appVersion whatever it held before: a chart can drift from the poms, and set
#                   corrects it, also when the poms already hold the version. The version: of a
#                   chart is the chart revision, another number, and stays. Then the self-check:
#                   no pom.xml holds the old version, each appVersion is the version, and the
#                   root version is the version.
# The files are found with find, except below target/, so a new module needs no change here.
# set checks each Chart.yaml for appVersion before it edits a file.
#
# The strict version form belongs to the entry point. This script only refuses a version with a
# character other than a letter, a digit, '.', '+' and '-': sed could read it as a pattern.
#
# Exit status:
#   read  0 and one output line, the version; 2 a wrong argument or no ROOT_ARTIFACT_ID;
#         3 could not run: no pom.xml, or no <version> after the root <artifactId>.
#   set   0 set, or each file already holds the version; 1 a write or the self-check failed;
#         2 a wrong argument or no ROOT_ARTIFACT_ID; 3 could not run, as read, or a Chart.yaml
#         with no appVersion: then no file is changed.
# Edits files only: no git, no Maven. An edit writes the new text back into the same file, so
# the file keeps its mode. Runs on bash 3.2, with the BSD tools and the GNU tools (sed with no
# -i).

set -uo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/pom.sh
source "$MS_KIT_STACK_DIR/scripts/lib/pom.sh"

# The characters of a version that this script takes, listed: a range depends on the locale.
version_chars="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.+-"

# version_word <version> — true when the version is not empty and has only version_chars.
version_word() {
  case "$1" in
    ''|*[!"$version_chars"]*) return 1 ;;
  esac
  return 0
}

target=""
case "${1:-}" in
  read)
    [ $# -eq 1 ] || stack_result version 2 "read takes no argument: $*"
    ;;
  set)
    [ $# -eq 2 ] || stack_result version 2 "set takes one version: $*"
    target="$2"
    version_word "$target" || stack_result version 2 "not a version: '$target'"
    ;;
  *)
    stack_result version 2 "unknown act '${1:-}': the acts are read and set <version>"
    ;;
esac

[ -f pom.xml ] || stack_result version 3 "no pom.xml in $MS_KIT_REPO: the Stack versions a Maven reactor"
root_id="${MS_KIT_SVC_ROOT_ARTIFACT_ID:-}"
[ -n "$root_id" ] || stack_result version 2 \
  "ROOT_ARTIFACT_ID has no value in the service.env of $MS_KIT_PROJECT: the root version is the first <version> after it"

# root_version — prints the root version of the reactor (lib/pom.sh), or nothing.
root_version() {
  pom_root_version pom.xml "$root_id"
}

current="$(root_version)"
[ -n "$current" ] || stack_result version 3 \
  "could not determine current version from $MS_KIT_REPO/pom.xml: no <version> after <artifactId>$root_id</artifactId>"

if [ -z "$target" ]; then
  printf '%s\n' "$current"
  exit 0
fi

# --- set ---------------------------------------------------------------------------------------

version_word "$current" || stack_result version 3 "the current version '$current' has a character that set cannot take"

# The version in a pattern of sed: a dot is not a wildcard (BRE), nor a plus a repeat (ERE).
bre_current="$(printf '%s' "$current" | sed 's/\./\\./g')"
ere_target="$(printf '%s' "$target" | sed 's/[.+]/\\&/g')"
old_tag="<version>$current</version>"
new_tag="<version>$target</version>"
app_line="^[[:space:]]*appVersion:[[:space:]]*\"?$ere_target\"?[[:space:]]*\$"

poms=()
while IFS= read -r path; do
  poms+=("${path#./}")
done < <(find . -name pom.xml -not -path '*/target/*' | sort)
charts=()
while IFS= read -r path; do
  charts+=("${path#./}")
done < <(find . -name Chart.yaml -not -path '*/target/*' | sort)

for chart in ${charts[@]+"${charts[@]}"}; do
  grep -qE '^[[:space:]]*appVersion:' "$chart" \
    || stack_result version 3 "no appVersion field in $chart: no file is changed"
done

# The temp file of edit_file, made before the first edit: when it cannot be made, no file is
# changed.
edit_tmp="$(mktemp "${TMPDIR:-/tmp}/version.XXXXXX")" || stack_result version 3 "cannot make a temp file"
trap 'rm -f "$edit_tmp"' EXIT

# edit_file <file> <sed arguments...> — writes the output of sed back into the same file.
edit_file() {
  local file="$1"
  shift
  sed "$@" "$file" > "$edit_tmp" && cat "$edit_tmp" > "$file" \
    || stack_result version 1 "cannot write $file: the files before it hold the new version"
}

changed=()
if [ "$target" != "$current" ]; then
  for pom in "${poms[@]}"; do
    grep -qF "$old_tag" "$pom" || continue
    edit_file "$pom" "s|<version>$bre_current</version>|$new_tag|g"
    changed+=("$pom")
  done
fi
for chart in ${charts[@]+"${charts[@]}"}; do
  grep -qE "$app_line" "$chart" && continue
  edit_file "$chart" -E "s|^([[:space:]]*)appVersion:.*\$|\\1appVersion: \"$target\"|"
  changed+=("$chart")
done

if [ ${#changed[@]} -eq 0 ]; then
  echo "version already $target — no change"
  stack_result version 0
fi

# --- The self-check ----------------------------------------------------------------------------

stale=()
if [ "$target" != "$current" ]; then
  for pom in "${poms[@]}"; do
    grep -qF "$old_tag" "$pom" && stale+=("$pom")
  done
fi
[ ${#stale[@]} -eq 0 ] || stack_result version 1 "the old version '$current' is still in: ${stale[*]}"
for chart in ${charts[@]+"${charts[@]}"}; do
  grep -qE "$app_line" "$chart" || stack_result version 1 "appVersion in $chart is not '$target' after the edit"
done
root_now="$(root_version)"
[ "$root_now" = "$target" ] || stack_result version 1 "the root pom.xml gives '$root_now' after the edit, not '$target'"

echo "updated ${#changed[@]} file(s):"
for path in "${changed[@]}"; do
  echo "  $path"
done
stack_result version 0
