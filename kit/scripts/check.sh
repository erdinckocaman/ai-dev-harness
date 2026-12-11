#!/usr/bin/env bash
#
# check.sh — check a service against the mechanical rules of the standards.
#
# The neutral entry point of the operation `check` of the Stack contract (stacks/CONTRACT.md,
# "check"). It runs two checks, in this order, and runs both also when the first one finds a
# violation or cannot run:
#   1. the commit check of the harness core: CORE-11 to CORE-13 on the commits
#      origin/<DEFAULT_BRANCH>..HEAD, and CORE-14 on the files that the branch changes (the
#      working tree included), with the values of standards/checks/commit-check.conf;
#   2. the check of the Stack of the service (STACK in service.env), through lib/entry.sh.
# Then it reports. Each finding is one line that starts with the rule ID of the guideline it
# breaks. The last line is the result line:
#   check: passed
#   check: failed: violations: <checks>[; could not run: <checks>]
#   check: could not run: <checks>
#
# check never builds. Run build.sh first: with no build output, or with stale build output, the
# Stack check could not run (exit 3), and its output names build.sh.
# The list of the changed files comes from the kit helper lib/changes.sh.
#
# This script lives in the workspace, not in the code repo. Runs on bash 3.2.
#
# Usage:
#   check.sh [--project <name>] [--repo <path>]
#
# Exit status: 0 no violation; 1 a violation in either check; 2 usage error; 3 no violation, and
# a check could not run (a missing tool, no build output or stale build output, no
# origin/<DEFAULT_BRANCH>, a broken Stack). A check that cannot run never counts as passed. A
# Stack check that exits 2 or a status outside the contract could not run.

set -uo pipefail
# Character ranges such as [a-z] in the patterns mean ASCII letters.
export LC_COLLATE=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/entry.sh
source "$SCRIPT_DIR/lib/entry.sh"
# shellcheck source=lib/changes.sh
source "$SCRIPT_DIR/lib/changes.sh"

HARNESS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
conf="$HARNESS_DIR/standards/checks/commit-check.conf"

usage() {
  cat <<'EOF'
Usage:
  check.sh [--project <name>] [--repo <path>]

  --project  The service project (a folder under projects/, with a service.env).
             Default: the project the working directory is in.
  --repo     The source repository. Without --repo: the path of HARNESS_SOURCE_REPO when its
             value <project>:<path> names this project, else SOURCE_REPO of the project's
             service.env.

Runs the commit check (CORE-11 to CORE-14, origin/<DEFAULT_BRANCH>..HEAD), then the check of the
service's Stack (STACK in service.env). Run build.sh first: check never builds. Each finding is
one line that starts with the rule ID.

Exit: 0 no violation, 1 a violation, 2 usage error, 3 a check could not run.
EOF
}

entry_parse "$@"
entry_no_args
entry_prepare DEFAULT_BRANCH

# --- Results -----------------------------------------------------------------

violated=""     # the checks that found a violation
not_run=""      # the checks that could not run

# section <title> — prints a section heading.
section() {
  echo
  echo "== $1 =="
}

# cannot_run <check> <reason> — records that a check could not run.
cannot_run() {
  echo "$1: could not run: $2"
  not_run="$not_run, $1"
}

# read_conf <file> <key> — prints the value of KEY in a KEY=value file; fails when absent.
read_conf() {
  local line
  line="$(grep -E "^$2=" "$1" | tail -n 1)" || return 1
  printf '%s\n' "${line#*=}"
}

# --- Commit check ------------------------------------------------------------

commit_count=0

# report <rule> <text> — prints one commit-check violation.
report() {
  echo "$1  $2"
  commit_count=$((commit_count + 1))
}

# check_message <sha> — CORE-11 to CORE-13 on one commit message.
check_message() {
  local sha="$1" short msg header subject n=0 line parents
  short="$(git -C "$MS_KIT_REPO" rev-parse --short "$sha")"
  msg="$(git -C "$MS_KIT_REPO" log -1 --format=%B "$sha")"
  header="$(printf '%s\n' "$msg" | head -n 1)"
  parents="$(git -C "$MS_KIT_REPO" rev-list --parents -n 1 "$sha" | wc -w)"
  if [ "$parents" -gt 2 ] || [[ $header == 'Revert "'* ]] || [[ $header =~ $fixup ]]; then
    return
  fi
  if [[ $header =~ $header_pattern ]]; then
    subject="${header#*: }"
    [[ $subject == [[:lower:]]* ]] || report CORE-12 "$short \"$header\": the subject does not start with a lowercase letter"
    [[ $subject != *. ]] || report CORE-12 "$short \"$header\": the subject ends with a period"
  else
    report CORE-11 "$short \"$header\": not <type>(<scope>): <subject>, type one of $types"
  fi
  [ "${#header}" -le "$header_max" ] \
    || report CORE-12 "$short \"$header\": the header has ${#header} characters (max $header_max)"
  while IFS= read -r line; do
    n=$((n + 1))
    if [ "$n" -eq 2 ] && [ -n "$line" ]; then
      report CORE-13 "$short: line 2 of the message is not blank"
    elif [ "$n" -gt 2 ] && [ "${#line}" -gt "$body_max" ] && [[ $line != *://* ]]; then
      report CORE-13 "$short: body line $n has ${#line} characters (max $body_max)"
    fi
  done < <(printf '%s\n' "$msg")
}

# check_conflict_markers <changed files> — CORE-14 on each file that the branch changes. A
# "=======" line counts only inside an open "<<<<<<< " block: alone, it is a Markdown heading
# underline.
check_conflict_markers() {
  local path hit
  while IFS= read -r path; do
    [ -n "$path" ] && [ -f "$MS_KIT_REPO/$path" ] || continue
    while IFS= read -r hit; do
      report CORE-14 "$path:$hit: conflict marker"
    done < <(grep -n -I -E '^(<<<<<<< |>>>>>>> |=======$)' "$MS_KIT_REPO/$path" | awk -F: '
      { text = substr($0, length($1) + 2) }
      text ~ /^<<<<<<< / { open = 1; print $1; next }
      text ~ /^>>>>>>> / { open = 0; print $1; next }
      open { print $1 }')
  done <<< "$1"
}

run_commit_check() {
  local ref="origin/$MS_KIT_SVC_DEFAULT_BRANCH" commits changed sha count=0
  section "Commit check ($ref..HEAD, standards/checks/commit-check.conf)"
  types="$(read_conf "$conf" COMMIT_TYPES)" \
    && scope="$(read_conf "$conf" COMMIT_SCOPE)" \
    && header_max="$(read_conf "$conf" HEADER_MAX)" \
    && body_max="$(read_conf "$conf" BODY_MAX)" \
    && fixup="$(read_conf "$conf" FIXUP_HEADER)" \
    || { cannot_run "Commit check" "a key is missing in $conf"; return; }
  header_pattern="^($types)(\\($scope\\))?!?: .+$"
  commits="$(changes_commits)" || { cannot_run "Commit check" "$commits"; return; }
  changed="$(changes_files ACMR)" || { cannot_run "Commit check" "$changed"; return; }
  while IFS= read -r sha; do
    [ -n "$sha" ] || continue
    count=$((count + 1))
    check_message "$sha"
  done <<< "$commits"
  echo "($count commit(s) since $ref)"
  check_conflict_markers "$changed"
  if [ "$commit_count" -gt 0 ]; then
    echo "Commit check: $commit_count violation(s)"
    violated="$violated, Commit check"
  else
    echo "Commit check: passed"
  fi
}

# --- Stack check -------------------------------------------------------------

run_stack_check() {
  local name="Stack check ($MS_KIT_STACK)"
  section "$name"
  entry_exec check
  case "$entry_status" in
    0) echo "Stack check: passed" ;;
    1)
      echo "Stack check: violation(s)"
      violated="$violated, $name"
      ;;
    2) cannot_run "$name" "the check of the Stack exited 2 (usage error)" ;;
    *) cannot_run "$name" "the check of the Stack exited $entry_status" ;;
  esac
}

# --- Run ---------------------------------------------------------------------

echo "Checking $MS_KIT_REPO (project $MS_KIT_PROJECT, Stack $MS_KIT_STACK)"
run_commit_check
run_stack_check 2>&1

echo
if [ -n "$violated" ]; then
  echo "check: failed: violations: ${violated#, }${not_run:+; could not run: ${not_run#, }}"
  exit 1
fi
if [ -n "$not_run" ]; then
  echo "check: could not run: ${not_run#, }"
  exit 3
fi
echo "check: passed"
exit 0
