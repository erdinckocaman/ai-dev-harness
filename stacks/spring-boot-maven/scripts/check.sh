#!/usr/bin/env bash
#
# check — the operation check of the Stack (../../CONTRACT.md, "check"). The entry point
# kit/scripts/check.sh calls it in the source repository, after the commit check of the harness
# core; no caller runs it directly.
#
# It runs four checks from the harness, with no change to the pom.xml of the service, each one
# also when another one finds a violation or cannot run, then reports:
#   - Checkstyle with ../checks/checkstyle.xml, on src/main/java and src/test/java of each module;
#   - the ArchUnit rules of ../checks/tools/ with ../checks/architecture.properties, on the
#     compiled classes (target/classes) of each module;
#   - the migration check (DB-11, DB-12) with ../checks/migration.conf, on the files that the
#     branch changes since the default branch, the working tree included. The kit helpers
#     changes_files and changes_old_files list them: this script holds no git logic;
#   - the file header check, only when service.env sets FILE_HEADER.
# Each finding is one line that starts with the rule ID of the guideline it breaks. The file
# header check has no rule (a header text belongs to an organization): its lines start with
# HEADER. The last line
# is the result line (lib/stack.sh of the kit).
#
# check never builds. build makes what it reads: the compiled classes of the service and the
# check tools (lib/check-tools.sh). That is the precondition of check: when they are missing or
# stale, no check runs, and check exits 3 with a reason that names build.sh. The JDK of TOOLCHAIN (lib/toolchain.sh) runs
# Checkstyle and ArchUnit; build needs Maven for the check tools.
#
# Exit status: 0 no violation; 1 a violation; 2 an argument; 3 the precondition does not hold
# (no build output, stale build output), or no violation and a check could not run (no JDK). A
# check that cannot run never counts as passed.
# Runs on bash 3.2, with the BSD tools and the GNU tools.

set -uo pipefail
# Character ranges such as [a-z] in the patterns mean ASCII letters.
export LC_COLLATE=C

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"
# shellcheck source=lib/toolchain.sh
source "$MS_KIT_STACK_DIR/scripts/lib/toolchain.sh"
# shellcheck source=lib/check-tools.sh
source "$MS_KIT_STACK_DIR/scripts/lib/check-tools.sh"

[ $# -eq 0 ] || stack_result check 2 "check takes no argument: $*"

repo="$MS_KIT_REPO"
config_dir="$MS_KIT_STACK_DIR/checks"

# --- Results -----------------------------------------------------------------

violated=""     # the checks that found a violation
not_run=""      # the checks that could not run

# section <title> — prints a section heading.
section() {
  echo
  echo "== $1 =="
}

# finish <check> <violation count> — prints the result line of a check.
finish() {
  if [ "$2" -gt 0 ]; then
    echo "$1: $2 violation(s)"
    violated="$violated, $1"
  else
    echo "$1: passed"
  fi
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

# relative <path> — the path relative to the source repository.
relative() {
  if [ "$1" = "$repo" ]; then
    echo .
  else
    echo "${1#"$repo/"}"
  fi
}

# --- The precondition: the build output --------------------------------------

# The source folders: src/main/java and src/test/java of every module, build output pruned.
main_dirs=()
test_dirs=()
while IFS= read -r dir; do
  case "$dir" in
    */src/main/java) main_dirs+=("$dir") ;;
    */src/test/java) test_dirs+=("$dir") ;;
  esac
done < <(find "$repo" \( -name target -o -name node_modules -o -name '.*' ! -path "$repo" \) -prune \
  -o -type d \( -path '*/src/main/java' -o -path '*/src/test/java' \) -print | sort)

# stale_classes <module> — prints the main sources that have no class file newer than them.
stale_classes() {
  local module="$1" src cls
  while IFS= read -r src; do
    cls="$module/target/classes/${src#"$module/src/main/java/"}"
    cls="${cls%.java}.class"
    if [ ! -f "$cls" ] || [ "$src" -nt "$cls" ]; then
      relative "$src"
    fi
  done < <(find "$module/src/main/java" -name '*.java' ! -name package-info.java ! -name module-info.java)
}

# The compiled classes of each module, and the check tools: build makes them, check never does.
class_dirs=()
stale=""
for dir in ${main_dirs[@]+"${main_dirs[@]}"}; do
  module="${dir%/src/main/java}"
  if [ ! -d "$module/target/classes" ]; then
    stack_result check 3 "no compiled classes in $(relative "$module/target/classes"): run build.sh first"
  fi
  found="$(stale_classes "$module")"
  [ -z "$found" ] || stale="$stale$found"$'\n'
  class_dirs+=("$module/target/classes")
done
if [ -n "$stale" ]; then
  printf '%s' "$stale" | head -n 5 | sed 's/^/  newer than its class: /'
  stack_result check 3 "the compiled classes are stale: run build.sh first"
fi
check_tools_current \
  || stack_result check 3 "the check tools of the Stack are not built, or are stale: run build.sh first"

# --- The JDK ------------------------------------------------------------------

# The JDK of TOOLCHAIN. A missing JDK stops only the checks that run on it.
tools_problem=""
jdk_out="$(use_jdk check)"
jdk_status=$?
if [ "$jdk_status" -eq 0 ]; then
  printf '%s\n' "$jdk_out"
  use_jdk check > /dev/null
else
  printf '%s\n' "$jdk_out" | sed '$d'
  tools_problem="$(printf '%s\n' "$jdk_out" | tail -n 1 | sed 's/^check: could not run: //')"
fi
tool_classpath=""
[ -n "$tools_problem" ] || tool_classpath="$(check_tools_classpath)"

# --- Checkstyle --------------------------------------------------------------

run_checkstyle() {
  local out status count
  section "Checkstyle (checks/checkstyle.xml)"
  [ -z "$tools_problem" ] || { cannot_run Checkstyle "$tools_problem"; return; }
  [ ${#main_dirs[@]} -gt 0 ] || { cannot_run Checkstyle "no src/main/java folder in $repo"; return; }
  out="$(java -cp "$tool_classpath" com.puppycrawl.tools.checkstyle.Main \
    -c "$config_dir/checkstyle.xml" "${main_dirs[@]}" ${test_dirs[@]+"${test_dirs[@]}"} 2>&1)"
  status=$?
  count="$(printf '%s\n' "$out" | grep -c '^\[ERROR\] ')"
  if [ "$status" -ne 0 ] && [ "$count" -eq 0 ]; then
    printf '%s\n' "$out" | tail -n 20
    cannot_run Checkstyle "Checkstyle stopped with exit $status"
    return
  fi
  # "[ERROR] <path>:<line>:<col>: <message> [<RULE-ID>]" -> "<RULE-ID>  <path>:<line>:<col>: <message>"
  printf '%s\n' "$out" | grep '^\[ERROR\] ' \
    | sed -E 's/^\[ERROR\] (.*) \[([A-Z]+-[0-9]+)\]$/\2  \1/' \
    | while IFS= read -r line; do
        case "$line" in
          *"  $repo/"*) printf '%s  %s\n' "${line%%  *}" "${line#*  "$repo"/}" ;;
          *) printf '%s\n' "$line" ;;
        esac
      done
  finish Checkstyle "$count"
}

# --- ArchUnit ----------------------------------------------------------------

run_archunit() {
  local out status
  section "ArchUnit (checks/tools, checks/architecture.properties)"
  [ -z "$tools_problem" ] || { cannot_run ArchUnit "$tools_problem"; return; }
  [ ${#main_dirs[@]} -gt 0 ] || { cannot_run ArchUnit "no src/main/java folder in $repo"; return; }
  # slf4j-simple comes with Checkstyle; warn level keeps ArchUnit's INFO lines out.
  out="$(java -Dorg.slf4j.simpleLogger.defaultLogLevel=warn -cp "$tool_classpath" \
    dev.aidevharness.checks.ArchitectureCheck \
    "$config_dir/architecture.properties" "${class_dirs[@]}" 2>&1)"
  status=$?
  out="$(printf '%s\n' "$out" | grep -v '^SLF4J')"
  case "$status" in
    0) finish ArchUnit 0 ;;
    1)
      printf '%s\n' "$out" | grep -v '^ArchUnit: '
      finish ArchUnit "$(printf '%s\n' "$out" | grep -c '^[A-Z][A-Z]*-[0-9]*  ')"
      ;;
    *)
      printf '%s\n' "$out" | tail -n 20
      cannot_run ArchUnit "the ArchUnit runner stopped with exit $status"
      ;;
  esac
}

# --- Migration check ---------------------------------------------------------

# in_migration_dir <path> <migration folder> — true when the path is in the migration folder of
# any module.
in_migration_dir() {
  case "/$1" in
    */"$2"/*) return 0 ;;
  esac
  return 1
}

run_migration_check() {
  local conf="$config_dir/migration.conf" migration_dir migration_name added old path status
  local count=0 name_pattern
  section "Migration check (origin/$MS_KIT_SVC_DEFAULT_BRANCH..HEAD, checks/migration.conf)"
  migration_dir="$(read_conf "$conf" MIGRATION_DIR)" \
    && migration_name="$(read_conf "$conf" MIGRATION_NAME)" \
    || { cannot_run "Migration check" "a key is missing in $conf"; return; }
  name_pattern="^($migration_name)$"
  added="$(changes_files A)" || { cannot_run "Migration check" "$added"; return; }
  old="$(changes_old_files MDR)" || { cannot_run "Migration check" "$old"; return; }
  # DB-11: the name of every added migration.
  while IFS= read -r path; do
    [ -n "$path" ] && in_migration_dir "$path" "$migration_dir" || continue
    if [[ ! ${path##*/} =~ $name_pattern ]]; then
      echo "DB-11  $path: a migration is named V<yyyyMMddHHmm>__<snake_case>.sql"
      count=$((count + 1))
    fi
  done <<< "$added"
  # DB-12: no change, rename or delete of a versioned migration that the default branch has.
  while IFS="$(printf '\t')" read -r status path; do
    [ -n "$path" ] && in_migration_dir "$path" "$migration_dir" || continue
    case "${path##*/}" in
      V*)
        echo "DB-12  $path: a migration of the default branch is changed ($status); add a new one"
        count=$((count + 1))
        ;;
    esac
  done <<< "$old"
  finish "Migration check" "$count"
}

# --- File header (opt-in) ----------------------------------------------------

run_header_check() {
  local file="${MS_KIT_SVC_FILE_HEADER:-}" header lines dir src count=0
  section "File header (FILE_HEADER in service.env)"
  if [ -z "$file" ]; then
    echo "File header: off (service.env sets no FILE_HEADER)"
    return
  fi
  [ -f "$file" ] || { cannot_run "File header" "FILE_HEADER file not found: $file"; return; }
  header="$(cat "$file")"
  [ -n "$header" ] || { cannot_run "File header" "FILE_HEADER file is empty: $file"; return; }
  lines="$(printf '%s\n' "$header" | wc -l | tr -d ' ')"
  echo "(every Java source starts with the $lines line(s) of $file)"
  for dir in ${main_dirs[@]+"${main_dirs[@]}"} ${test_dirs[@]+"${test_dirs[@]}"}; do
    while IFS= read -r src; do
      if [ "$(head -n "$lines" "$src")" != "$header" ]; then
        echo "HEADER  $(relative "$src"): does not start with the file header"
        count=$((count + 1))
      fi
    done < <(find "$dir" -name '*.java' | sort)
  done
  finish "File header" "$count"
}

# --- Run ---------------------------------------------------------------------

run_checkstyle
run_archunit
run_migration_check
run_header_check

echo
if [ -n "$violated" ]; then
  stack_result check 1 "violations: ${violated#, }${not_run:+; could not run: ${not_run#, }}"
fi
[ -z "$not_run" ] || stack_result check 3 "${not_run#, }"
stack_result check 0
