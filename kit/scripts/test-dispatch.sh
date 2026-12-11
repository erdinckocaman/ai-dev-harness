#!/usr/bin/env bash
# Tests for the dispatch of the Stack contract at its outer seam: a neutral entry point
# (kit/scripts/build.sh, kit/scripts/test.sh, kit/scripts/check.sh, kit/scripts/set-version.sh,
# kit/scripts/run-local.sh) in, its exit status and output out.
#
# The test writes two stub Stacks, "stub" and "other", in a temp folder and moves the Stack
# folder there with MS_KIT_STACKS_DIR, as it moves the projects folder with MS_KIT_PROJECTS_DIR.
# The build script and the test script of the stub print what they receive and exit with
# STUB_EXIT. The test script gives STUB_TOTALS to the kit helper stack_test_result when it is set.
# The check script of the stub exits with STUB_EXIT, with one finding when it is 1. check.sh
# also runs the commit check of the harness core, on small git repositories. The cases of the
# commit check itself are in kit/scripts/test-check.sh. The version script of the stub keeps the
# version in the file VERSION of the source repository, and logs each call in version-calls.
# A third stub Stack, "pair", has the optional pair start and stop. Its scripts use the kit
# helpers of lib/service-run.sh on a local port where no process listens, so each start of it
# fails or does not wait. The conformance test covers a start that the probe answers.
# The cases of the override of the source checkout set HARNESS_SOURCE_REPO for one call each; the
# test unsets the variable at its start. The hurl runner of these cases is a stub on PATH.
# The test needs no JDK, and it names no real Stack.
#
# Usage: bash kit/scripts/test-dispatch.sh
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
build="$here/build.sh"
test_sh="$here/test.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
# stop_stubs — stops a Service of the stub Stack "pair" that a failed case left behind.
stop_stubs() {
  local name
  for name in pair pair-two; do
    STUB_START=wait "$here/run-local.sh" --project "$name" --stop > /dev/null 2>&1
  done
}
trap 'stop_stubs; rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
export MS_KIT_STACKS_DIR="$tmp/stacks"
mkdir -p "$MS_KIT_PROJECTS_DIR" "$MS_KIT_STACKS_DIR" "$tmp/repo" "$tmp/other-repo"
# The override of the source checkout of the caller's environment never reaches a case.
unset STUB_EXIT STUB_TOTALS STUB_START STUB_COMMAND STUB_PATH MS_KIT_START_TIMEOUT HARNESS_SOURCE_REPO

# --- Fixture ----------------------------------------------------------------------------------

# put <file> — writes stdin to <file>, creating its folder.
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

# stack <name> <SERVICE_ENV_KEYS> — writes a stub Stack with a valid manifest.
stack() {
  put "$MS_KIT_STACKS_DIR/$1/manifest.env" <<EOF
# The manifest of a stub Stack of the dispatch test.
CONTRACT_VERSION=1
OPTIONAL_OPERATIONS=
SERVICE_ENV_KEYS=$2
TOOLCHAIN=stubtool:1
EOF
}

stack stub "STUB_KEY STUB_PATH"
put "$MS_KIT_STACKS_DIR/stub/scripts/build.sh" <<'EOF'
#!/usr/bin/env bash
echo "stub build: args=$*"
echo "stub build: cwd=$(pwd -P)"
echo "stub build: repo=$MS_KIT_REPO"
echo "stub build: project=$MS_KIT_PROJECT"
echo "stub build: project dir=$MS_KIT_PROJECT_DIR"
echo "stub build: stack=$MS_KIT_STACK"
echo "stub build: stack dir=$MS_KIT_STACK_DIR"
echo "stub build: lib=$MS_KIT_LIB_DIR"
echo "stub build: STUB_KEY=$MS_KIT_SVC_STUB_KEY"
echo "stub build: DEFAULT_BRANCH=$MS_KIT_SVC_DEFAULT_BRANCH"
echo "stub build: SOURCE_REPO=$MS_KIT_SVC_SOURCE_REPO"
echo "stub build: leftover=${MS_KIT_SVC_LEFTOVER-unset}"
echo "stub build: toolchain=$MS_KIT_TOOLCHAIN"
source "$MS_KIT_LIB_DIR/stack.sh"
echo "stub build: pin=$(stack_pin stubtool)"
stack_meets_pin "1.4.2" "$(stack_pin stubtool)" && echo "stub build: 1.4.2 meets the pin"
stack_meets_pin "14" "$(stack_pin stubtool)" || echo "stub build: 14 misses the pin"
stack_pin nothing || echo "stub build: no pin for nothing"
exit "${STUB_EXIT:-0}"
EOF
chmod +x "$MS_KIT_STACKS_DIR/stub/scripts/build.sh"
put "$MS_KIT_STACKS_DIR/stub/scripts/test.sh" <<'EOF'
#!/usr/bin/env bash
source "$MS_KIT_LIB_DIR/stack.sh"
for arg in "$@"; do echo "stub test: arg=$arg"; done
echo "stub test: project=$MS_KIT_PROJECT"
echo "stub test: repo=$MS_KIT_REPO"
# shellcheck disable=SC2086
[ -z "${STUB_TOTALS:-}" ] || stack_test_result $STUB_TOTALS
exit "${STUB_EXIT:-0}"
EOF
chmod +x "$MS_KIT_STACKS_DIR/stub/scripts/test.sh"
put "$MS_KIT_STACKS_DIR/stub/scripts/check.sh" <<'EOF'
#!/usr/bin/env bash
source "$MS_KIT_LIB_DIR/stack.sh"
echo "stub check: args=$*"
echo "stub check: cwd=$(pwd -P)"
case "${STUB_EXIT:-0}" in
  0) stack_result check 0 ;;
  1) echo "STUB-1  file.txt: a finding of the stub"; stack_result check 1 "1 violation" ;;
  3) stack_result check 3 "a tool of the stub is missing" ;;
  *) exit "$STUB_EXIT" ;;
esac
EOF
chmod +x "$MS_KIT_STACKS_DIR/stub/scripts/check.sh"
put "$MS_KIT_STACKS_DIR/stub/scripts/version.sh" <<'EOF'
#!/usr/bin/env bash
source "$MS_KIT_LIB_DIR/stack.sh"
echo "$*" >> version-calls
case "${1:-}" in
  read)
    [ -z "${STUB_READ_EXIT:-}" ] || { echo "the read of the stub failed"; exit "$STUB_READ_EXIT"; }
    [ -f VERSION ] || stack_result version 3 "no VERSION file"
    cat VERSION
    ;;
  set)
    [ $# -eq 2 ] || stack_result version 2 "set takes one version"
    [ -z "${STUB_SET_EXIT:-}" ] || stack_result version "$STUB_SET_EXIT" "the set of the stub failed"
    printf '%s\n' "${STUB_SET_WRONG:-$2}" > VERSION
    echo "stub version: set $2 in VERSION"
    stack_result version 0
    ;;
  *) stack_result version 2 "unknown act: ${1:-none}" ;;
esac
EOF
chmod +x "$MS_KIT_STACKS_DIR/stub/scripts/version.sh"
stack other "OTHER_KEY"
# A file in the Stack folder that is not a folder is not a Stack.
echo "# The contract." > "$MS_KIT_STACKS_DIR/CONTRACT.md"

# project <name> <service.env lines...> — writes projects/<name>/service.env.
project() {
  local name="$1"
  shift
  mkdir -p "$MS_KIT_PROJECTS_DIR/$name"
  printf '%s\n' "$@" > "$MS_KIT_PROJECTS_DIR/$name/service.env"
}

project good "STACK=stub" "SOURCE_REPO=$tmp/repo" "DEFAULT_BRANCH=main" "STUB_KEY=a value"

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <args...> — runs build.sh; the output in $out, the exit status in $got.
run() {
  out="$("$build" "$@" 2>&1)"; got=$?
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

# --- Dispatch ---------------------------------------------------------------------------------

run --project good
expect "build.sh calls the build script of the Stack" 0 "stub build: args=" \
  "stub build: repo=$tmp/repo" "stub build: project=good" \
  "stub build: project dir=$MS_KIT_PROJECTS_DIR/good" "stub build: stack=stub" \
  "stub build: stack dir=$MS_KIT_STACKS_DIR/stub" "stub build: lib=$here/lib"
expect "the Stack script runs in the source repository" 0 "stub build: cwd=$tmp/repo"
expect "the parser accepts a common key and a key of the Stack" 0 \
  "stub build: STUB_KEY=a value" "stub build: DEFAULT_BRANCH=main"

expect "the Stack gets TOOLCHAIN of its manifest" 0 "stub build: toolchain=stubtool:1"
expect "stack_pin of the kit reads the pin of a tool" 0 "stub build: pin=1" \
  "stub build: no pin for nothing"
expect "stack_meets_pin matches the pin at a dot" 0 "stub build: 1.4.2 meets the pin" \
  "stub build: 14 misses the pin"

out="$(MS_KIT_SVC_LEFTOVER=stale "$build" --project good 2>&1)"; got=$?
expect "a MS_KIT_SVC_ variable of the caller never reaches the Stack" 0 "stub build: leftover=unset"

for status in 0 1 2 3; do
  out="$(STUB_EXIT=$status "$build" --project good 2>&1)"; got=$?
  expect "exit $status of the Stack script reaches the caller" "$status" "stub build:"
done

out="$(STUB_EXIT=7 "$build" --project good 2>&1)"; got=$?
expect "an exit status outside the contract is could not run" 3 "exited 7"

run --project=good --repo "$tmp/other-repo"
expect "--repo overrides SOURCE_REPO" 0 "stub build: repo=$tmp/other-repo"

out="$(cd "$MS_KIT_PROJECTS_DIR/good" && "$build" 2>&1)"; got=$?
expect "the project of the working directory is the default" 0 "stub build: project=good"

out="$(cd "$tmp" && "$build" 2>&1)"; got=$?
expect "no project outside the projects folder is a usage error" 2 "--project"

run --help
expect "--help prints the usage" 0 "Usage:"

run --project good --fast
expect "an unknown argument is a usage error" 2 "--fast"

run --project
expect "--project with no name is a usage error" 2 "--project"

run --project missing
expect "an unknown project is a usage error" 2 "missing"

project no-repo "STACK=stub"
run --project no-repo
expect "no SOURCE_REPO and no --repo is a usage error" 2 "SOURCE_REPO"

run --project good --repo "$tmp/nowhere"
expect "a source repository that does not exist is a usage error" 2 "$tmp/nowhere"

# --- test.sh ----------------------------------------------------------------------------------

# run_test <args...> — runs test.sh; the output in $out, the exit status in $got.
run_test() {
  out="$("$test_sh" "$@" 2>&1)"; got=$?
}

# expect_last <case> <line> — the last line of the output of the last run is <line>.
expect_last() {
  local last
  last="$(printf '%s\n' "$out" | tail -n 1)"
  if [ "$last" = "$2" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want the last line "%s"; got "%s"\n%s\n\n' "$1" "$2" "$last" "$out"
  fi
}

run_test --project good
expect "test.sh with no selector calls the test script of the Stack with no argument" 0 \
  "stub test: project=good" "stub test: repo=$tmp/repo"
expect_no "test.sh with no selector passes no argument" "stub test: arg="

run_test --project good 'OrderTest#cancel' 'a selector with spaces' -- --not-a-flag
got_args="$(printf '%s\n' "$out" | sed -n 's/^stub test: arg=//p' | tr '\n' '|')"
if [ "$got" -eq 0 ] && [ "$got_args" = "OrderTest#cancel|a selector with spaces|--not-a-flag|" ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  printf 'FAIL test.sh gives each selector to the Stack, in order: got exit %s, args %s\n%s\n\n' \
    "$got" "$got_args" "$out"
fi

for status in 0 1 2 3; do
  out="$(STUB_EXIT=$status "$test_sh" --project good 2>&1)"; got=$?
  expect "exit $status of the Stack test script reaches the caller of test.sh" "$status" "stub test:"
done

out="$(STUB_EXIT=7 "$test_sh" --project good 2>&1)"; got=$?
expect "an exit status of the test script outside the contract is could not run" 3 "exited 7"

run_test --project=good --repo "$tmp/other-repo"
expect "test.sh: --repo overrides SOURCE_REPO" 0 "stub test: repo=$tmp/other-repo"

out="$(cd "$MS_KIT_PROJECTS_DIR/good" && "$test_sh" 2>&1)"; got=$?
expect "test.sh: the project of the working directory is the default" 0 "stub test: project=good"

run_test --help
expect "test.sh --help prints the usage" 0 "Usage:" "selector"

# The total line: stack_test_result <tool status> <tests> <failures> <errors> <skipped>.
out="$(STUB_TOTALS="0 3 0 0 1" "$test_sh" --project good 2>&1)"; got=$?
expect "stack_test_result passes a run with tests and no failure" 0
expect_last "the total line holds the skipped tests" \
  "test: passed: tests 3, failures 0, errors 0, skipped 1"

out="$(STUB_TOTALS="0 0 0 0 0" "$test_sh" --project good 2>&1)"; got=$?
expect "zero tests is a failure" 1 "No test ran"
expect_last "the total line of zero tests" "test: failed: tests 0, failures 0, errors 0, skipped 0"

out="$(STUB_TOTALS="0 2 0 0 2" "$test_sh" --project good 2>&1)"; got=$?
expect "a run where each test was skipped is zero tests, a failure" 1 "No test ran"
expect_last "the total line of a run where each test was skipped" \
  "test: failed: tests 2, failures 0, errors 0, skipped 2"

out="$(STUB_TOTALS="0 3 1 0 0" "$test_sh" --project good 2>&1)"; got=$?
expect "a failed test is exit 1" 1
expect_last "the total line of a failed test" "test: failed: tests 3, failures 1, errors 0, skipped 0"

out="$(STUB_TOTALS="0 3 0 2 0" "$test_sh" --project good 2>&1)"; got=$?
expect "a test error is exit 1" 1
expect_last "the total line of a test error" "test: failed: tests 3, failures 0, errors 2, skipped 0"

out="$(STUB_TOTALS="1 3 0 0 0" "$test_sh" --project good 2>&1)"; got=$?
expect "a failed test tool is exit 1, also when each test passed" 1
expect_last "the total line of a failed tool" "test: failed: tests 3, failures 0, errors 0, skipped 0"

out="$(STUB_TOTALS="0 three 0 0 0" "$test_sh" --project good 2>&1)"; got=$?
expect "a total that is not a number is could not run" 3 "test: could not run"

# --- check.sh ---------------------------------------------------------------------------------

check_sh="$here/check.sh"

# git_as_test <args...> — git with a fixed author and no hook or signature of the caller.
git_as_test() {
  git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null "$@"
}

# branch_repo <dir> <message> — a git repository whose branch is one commit, with that message,
# after origin/main.
branch_repo() {
  git_as_test init -q -b main "$1"
  echo one > "$1/file.txt"
  git_as_test -C "$1" add -A
  git_as_test -C "$1" commit -q -m "chore: add a file"
  git_as_test -C "$1" update-ref refs/remotes/origin/main main
  echo two >> "$1/file.txt"
  git_as_test -C "$1" commit -q -am "$2"
}
branch_repo "$tmp/clean-repo" "feat: change the file"
branch_repo "$tmp/bad-repo" "Changed the file"
project check-clean "STACK=stub" "SOURCE_REPO=$tmp/clean-repo" "DEFAULT_BRANCH=main"
project check-bad "STACK=stub" "SOURCE_REPO=$tmp/bad-repo" "DEFAULT_BRANCH=main"
project check-no-origin "STACK=stub" "SOURCE_REPO=$tmp/clean-repo" "DEFAULT_BRANCH=nope"
project check-other "STACK=other" "SOURCE_REPO=$tmp/clean-repo" "DEFAULT_BRANCH=main"
project check-no-branch "STACK=stub" "SOURCE_REPO=$tmp/clean-repo"

# run_check <project> [STUB_EXIT] — runs check.sh; the output in $out, the exit status in $got.
run_check() {
  out="$(STUB_EXIT="${2:-0}" "$check_sh" --project "$1" 2>&1)"; got=$?
}

# expect_line <case> <regex> — a line of the output of the last run matches the regex.
expect_line() {
  if printf '%s\n' "$out" | grep -qE -- "$2"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: no line matches "%s"\n%s\n\n' "$1" "$2" "$out"
  fi
}

# expect_order <case> <first text> <second text> — the first text comes before the second.
expect_order() {
  local first second
  first="$(printf '%s\n' "$out" | grep -nF -- "$2" | head -n 1 | cut -d: -f1)"
  second="$(printf '%s\n' "$out" | grep -nF -- "$3" | head -n 1 | cut -d: -f1)"
  if [ -n "$first" ] && [ -n "$second" ] && [ "$first" -lt "$second" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want "%s" before "%s"\n%s\n\n' "$1" "$2" "$3" "$out"
  fi
}

run_check check-clean 0
expect "check.sh passes when the commit check and the Stack check pass" 0 \
  "Commit check: passed" "stub check: args=" "Stack check: passed"
expect "the check script of the Stack runs in the source repository" 0 \
  "stub check: cwd=$tmp/clean-repo"
expect_order "check.sh runs the commit check first, then the Stack check" \
  "Commit check: passed" "stub check: args="
expect_last "the last line of a pass is the result line" "check: passed"

run_check check-clean 1
expect "a violation of the Stack check is exit 1" 1 "Commit check: passed"
expect_line "a finding of the Stack check starts with its rule ID" '^STUB-1  file.txt'
expect_last "the result line names the Stack check" "check: failed: violations: Stack check (stub)"

run_check check-bad 0
expect "a violation of the commit check is exit 1" 1 "Stack check: passed"
expect_line "a finding of the commit check starts with its rule ID" '^CORE-11  [0-9a-f]+ "Changed the file"'
expect_last "the result line names the commit check" "check: failed: violations: Commit check"

run_check check-bad 1
expect "check.sh runs the Stack check also after a violation of the commit check" 1 \
  "stub check: args="
expect_line "both findings: the commit check" '^CORE-11  '
expect_line "both findings: the Stack check" '^STUB-1  '
expect_last "the result line names both checks" \
  "check: failed: violations: Commit check, Stack check (stub)"

run_check check-bad 3
expect "a violation and a Stack check that could not run is exit 1" 1 \
  "check: could not run: a tool of the stub is missing"
expect_last "the result line names the violation and the check that could not run" \
  "check: failed: violations: Commit check; could not run: Stack check (stub)"

run_check check-clean 3
expect "a Stack check that could not run is exit 3, never a pass" 3 "Commit check: passed"
expect_last "the result line of could not run" "check: could not run: Stack check (stub)"

run_check check-clean 2
expect "a usage error of the Stack check is could not run" 3 "exited 2"

run_check check-clean 7
expect "an exit status of the Stack check outside the contract is could not run" 3 "exited 7"

run_check check-no-origin 0
expect "a commit check that could not run is exit 3, and the Stack check still runs" 3 \
  "origin/nope" "stub check: args="
expect_last "the result line names the commit check" "check: could not run: Commit check"

run_check check-no-origin 1
expect "a Stack violation and a commit check that could not run is exit 1" 1 "origin/nope"
expect_last "the result line of a violation and a check that could not run" \
  "check: failed: violations: Stack check (stub); could not run: Commit check"

run_check check-other 0
expect "a Stack with no check script is could not run, after the commit check" 3 \
  "Commit check: passed" "no check operation"

run_check check-no-branch 0
expect "no DEFAULT_BRANCH is a usage error" 2 "DEFAULT_BRANCH"

out="$("$check_sh" --project check-clean --strict 2>&1)"; got=$?
expect "check.sh takes no argument" 2 "--strict"

out="$("$check_sh" --project check-clean --repo "$tmp/bad-repo" 2>&1)"; got=$?
expect "check.sh: --repo overrides SOURCE_REPO" 1 "stub check: cwd=$tmp/bad-repo" "CORE-11"

out="$("$check_sh" --help 2>&1)"; got=$?
expect "check.sh --help prints the usage" 0 "Usage:"

# --- set-version.sh ---------------------------------------------------------------------------

set_version_sh="$here/set-version.sh"
mkdir -p "$tmp/version-repo" "$tmp/version-other-repo"
project version "STACK=stub" "SOURCE_REPO=$tmp/version-repo"
project version-other "STACK=other" "SOURCE_REPO=$tmp/version-repo"

# run_version <current version> <args...> — writes the current version into the file VERSION of
# the stub, and runs set-version.sh for the project version; $out, $got, the version after the
# run in $now, and the calls of the version script of the Stack, joined with |, in $calls.
run_version() {
  printf '%s\n' "$1" > "$tmp/version-repo/VERSION"
  rm -f "$tmp/version-repo/version-calls"
  shift
  out="$("$set_version_sh" --project version "$@" 2>&1)"; got=$?
  now="$(cat "$tmp/version-repo/VERSION")"
  calls=""
  [ ! -f "$tmp/version-repo/version-calls" ] || calls="$(tr '\n' '|' < "$tmp/version-repo/version-calls")"
}

# expect_now <case> <version> — the version after the last run.
expect_now() {
  if [ "$now" = "$2" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want the version %s; got %s\n%s\n\n' "$1" "$2" "$now" "$out"
  fi
}

# expect_calls <case> <calls> — the acts of the version script of the last run, joined with |.
expect_calls() {
  if [ "$calls" = "$2" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want the calls "%s"; got "%s"\n%s\n\n' "$1" "$2" "$calls" "$out"
  fi
}

run_version 1.2.5
expect "set-version.sh with no argument prints the current version and the usage" 0 \
  "current version: 1.2.5" "Usage:"
expect_calls "set-version.sh with no argument only reads" "read|"
expect_now "set-version.sh with no argument changes nothing" 1.2.5

# The bump arithmetic.
for bump_case in "1.2.5|bump|1.2.6" "1.2.5|bump patch|1.2.6" "1.2.5|bump minor|1.3.0" \
  "1.2.5|bump major|2.0.0" "1.9.9|bump|1.9.10" "9.9.9|bump minor|9.10.0" "0.0.0|bump major|1.0.0" \
  "1.2.5|1.3.0|1.3.0" "1.2.5|10.20.30|10.20.30"; do
  IFS='|' read -r from args to <<< "$bump_case"
  # shellcheck disable=SC2086
  run_version "$from" $args
  expect "set-version.sh $args from $from exits 0" 0 "current version: $from" "target version: $to" \
    "stub version: set $to in VERSION"
  expect_now "set-version.sh $args from $from sets $to" "$to"
  expect_calls "set-version.sh $args reads, sets $to, and reads again" "read|set $to|read|"
  expect_last "set-version.sh $args ends with the result line of the Stack" "version: passed"
done

run_version 1.2.5 1.2.5
expect "an exact version that is the current version still calls set" 0 "stub version: set 1.2.5"
expect_calls "set-version.sh with the current version calls set: a file can drift" \
  "read|set 1.2.5|read|"

# The strict MAJOR.MINOR.PATCH form of the target.
for bad in 1.2 1.2.3.4 v1.2.3 1.2.3-SNAPSHOT 1..3 ' 1.2.3' '1.2.3 ' 1.2.x; do
  run_version 1.2.5 "$bad"
  expect "the version '$bad' is a usage error" 2 "MAJOR.MINOR.PATCH" "$bad"
  expect_calls "the version '$bad' never reaches the Stack" ""
  expect_now "the version '$bad' changes nothing" 1.2.5
done

run_version 1.2.5 bump huge
expect "an unknown bump segment is a usage error" 2 "huge" "patch, minor, or major"
expect_calls "an unknown bump segment never reaches the Stack" ""

run_version 1.2.5 bump minor major
expect "bump with two segments is a usage error" 2 "bump"
run_version 1.2.5 1.3.0 1.4.0
expect "two versions are a usage error" 2 "1.4.0"
expect_now "a usage error changes nothing" 1.2.5
run_version 1.2.5 --fast
expect "an unknown option is a usage error" 2 "--fast"

# The current version.
run_version 1.2.5-SNAPSHOT
expect "a current version that is not strict MAJOR.MINOR.PATCH is could not run" 3 \
  "1.2.5-SNAPSHOT" "MAJOR.MINOR.PATCH"
expect_last "the result line of a current version that is not strict" \
  "version: could not run: the current version '1.2.5-SNAPSHOT' is not strict MAJOR.MINOR.PATCH; refusing to guess"
run_version 1.2.5-SNAPSHOT bump
expect "bump of a current version that is not strict is could not run" 3 "1.2.5-SNAPSHOT"
expect_calls "bump of a current version that is not strict never sets" "read|"
expect_now "bump of a current version that is not strict changes nothing" 1.2.5-SNAPSHOT

run_version "$(printf '1.2.5\n1.2.6')" bump
expect "a read of more than one line is could not run" 3 "version: could not run"
expect_calls "a read of more than one line never sets" "read|"
run_version "" bump
expect "an empty read is could not run" 3 "version: could not run"

# The statuses of the Stack.
for status in 1 2 3; do
  out="$(STUB_READ_EXIT=$status "$set_version_sh" --project version bump 2>&1)"; got=$?
  expect "exit $status of the read of the Stack reaches the caller" "$status" \
    "the read of the stub failed"
done
for status in 1 2 3; do
  printf '1.2.5\n' > "$tmp/version-repo/VERSION"
  out="$(STUB_SET_EXIT=$status "$set_version_sh" --project version bump 2>&1)"; got=$?
  expect "exit $status of the set of the Stack reaches the caller" "$status" \
    "the set of the stub failed"
done
out="$(STUB_READ_EXIT=7 "$set_version_sh" --project version 2>&1)"; got=$?
expect "an exit status of the version script outside the contract is could not run" 3 "exited 7"

printf '1.2.5\n' > "$tmp/version-repo/VERSION"
out="$(STUB_SET_WRONG=9.9.9 "$set_version_sh" --project version bump 2>&1)"; got=$?
expect "a second read that does not give the target is a failure" 1 "9.9.9" "1.2.6"
expect_last "the result line of a second read that does not give the target" \
  "version: failed: a second read gives '9.9.9', not the target '1.2.6'"

out="$("$set_version_sh" --project version-other bump 2>&1)"; got=$?
expect "a Stack with no version script is could not run" 3 "no version operation"

printf '3.0.0\n' > "$tmp/version-other-repo/VERSION"
out="$("$set_version_sh" --project version --repo "$tmp/version-other-repo" bump 2>&1)"; got=$?
expect "set-version.sh: --repo overrides SOURCE_REPO" 0 "target version: 3.0.1"
if [ "$(cat "$tmp/version-other-repo/VERSION")" = 3.0.1 ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); echo "FAIL set-version.sh --repo sets the version in that repository"
fi

out="$("$set_version_sh" --help 2>&1)"; got=$?
expect "set-version.sh --help prints the usage" 0 "Usage:" "bump [patch|minor|major]"

# --- run-local.sh: start and stop --------------------------------------------------------------

run_local="$here/run-local.sh"
mkdir -p "$tmp/pair-repo"

# A stub Stack with the optional pair. Its start script runs in the mode STUB_START:
#   args    prints its arguments and MS_KIT_START_TIMEOUT, and exits with STUB_EXIT;
#   launch  starts "sleep 60" with stack_launch and returns at once;
#   wait    checks the port with stack_port_check, then starts STUB_COMMAND with stack_start on
#           STUB_PORT, with the failure pattern BOOM.
# Its stop script prints its arguments and exits with STUB_EXIT in the mode args; else it runs
# stack_stop on STUB_PORT.
put "$MS_KIT_STACKS_DIR/pair/manifest.env" <<'EOF'
CONTRACT_VERSION=1
OPTIONAL_OPERATIONS=start stop
SERVICE_ENV_KEYS=
TOOLCHAIN=
EOF
put "$MS_KIT_STACKS_DIR/pair/scripts/start.sh" <<'EOF'
#!/usr/bin/env bash
source "$MS_KIT_LIB_DIR/stack.sh"
case "${STUB_START:-args}" in
  args)
    echo "stub start: args=$*"
    echo "stub start: cwd=$(pwd -P)"
    echo "stub start: timeout=$MS_KIT_START_TIMEOUT"
    exit "${STUB_EXIT:-0}"
    ;;
  launch)
    stack_port_check "$STUB_PORT" || stack_result start 3 "$stack_port_reason"
    stack_launch "$STUB_PORT" sleep 60 || stack_result start 3 "no launch"
    stack_result start 0
    ;;
  wait)
    stack_port_check "$STUB_PORT" || stack_result start 3 "$stack_port_reason"
    # shellcheck disable=SC2086
    stack_start "$STUB_PORT" "${STUB_PATH:-}" BOOM $STUB_COMMAND && stack_result start 0
    stack_result start 1 "$stack_start_reason"
    ;;
esac
EOF
put "$MS_KIT_STACKS_DIR/pair/scripts/stop.sh" <<'EOF'
#!/usr/bin/env bash
source "$MS_KIT_LIB_DIR/stack.sh"
if [ "${STUB_START:-args}" = args ]; then
  echo "stub stop: args=$*"
  exit "${STUB_EXIT:-0}"
fi
stack_stop "$STUB_PORT"
status=$?
[ "$status" -eq 0 ] && stack_result stop 0
stack_result stop "$status" "$stack_stop_reason"
EOF
chmod +x "$MS_KIT_STACKS_DIR/pair/scripts/start.sh" "$MS_KIT_STACKS_DIR/pair/scripts/stop.sh"
project pair "STACK=pair" "SOURCE_REPO=$tmp/pair-repo"
project pair-two "STACK=pair" "SOURCE_REPO=$tmp/pair-repo"

# run_local <args...> — runs run-local.sh; the output in $out, the exit status in $got.
run_local() {
  out="$("$run_local" "$@" 2>&1)"; got=$?
}

# A local port where no process listens: the stub never answers on it.
STUB_PORT=47613
while (exec 3<>"/dev/tcp/127.0.0.1/$STUB_PORT") 2>/dev/null; do STUB_PORT=$((STUB_PORT + 1)); done
export STUB_PORT

# group_of <output> — the process group that the line of stack_launch names in the output.
group_of() {
  printf '%s\n' "$1" | sed -n 's/^Started the Service in the background: process group \([0-9]*\).*/\1/p' | head -n 1
}

# expect_gone <case> <process group> — no process of the group runs.
expect_gone() {
  if [ -n "$2" ] && ! kill -0 -- "-$2" 2>/dev/null; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: the process group "%s" still runs, or the output names none\n%s\n\n' "$1" "$2" "$out"
  fi
}

# expect_fast <case> — the last case took less than 30 seconds (SECONDS counts from its start).
expect_fast() {
  if [ "$SECONDS" -lt 30 ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); printf 'FAIL %s: it took %s s\n\n' "$1" "$SECONDS"
  fi
}

run_local --project good
expect "run-local.sh for a Stack with no start is a usage error" 2 \
  "start: usage error: the Stack 'stub' has no start"
expect_no "a Stack with no start never reaches a Stack script" "stub build:"
run_local --project good --stop
expect "run-local.sh --stop for a Stack with no stop is a usage error" 2 \
  "stop: usage error: the Stack 'stub' has no stop"

run_local --project pair --env some.env --profile dev
expect "run-local.sh calls the start script of the Stack with the other arguments" 0 \
  "stub start: args=--env some.env --profile dev"
expect "the time limit of start is 120 seconds by default" 0 "stub start: timeout=120"
run_local --project pair --timeout 7
expect "--timeout sets the time limit of start" 0 "stub start: timeout=7" "stub start: args="
run_local --project pair --timeout=9 -- --timeout 3
expect "--timeout=<n> sets the time limit; an argument after -- goes to the Stack" 0 \
  "stub start: timeout=9" "stub start: args=--timeout 3"
for bad in abc 0 -5 1.5 07; do
  run_local --project pair --timeout "$bad"
  expect "--timeout $bad is a usage error" 2 "--timeout"
done
run_local --project pair --timeout
expect "--timeout with no value is a usage error" 2 "--timeout"
run_local --project pair --stop --timeout 5
expect "--timeout with --stop is a usage error" 2 "--timeout"
run_local --project pair --stop
expect "run-local.sh --stop calls the stop script of the Stack" 0 "stub stop: args="
for status in 0 1 2 3; do
  out="$(STUB_EXIT=$status "$run_local" --project pair 2>&1)"; got=$?
  expect "exit $status of the start script reaches the caller" "$status" "stub start:"
  out="$(STUB_EXIT=$status "$run_local" --project pair --stop 2>&1)"; got=$?
  expect "exit $status of the stop script reaches the caller" "$status" "stub stop:"
done
out="$(STUB_EXIT=7 "$run_local" --project pair 2>&1)"; got=$?
expect "an exit status of the start script outside the contract is could not run" 3 "exited 7"
run_local --help
expect "run-local.sh --help prints the usage" 0 "Usage:" "--stop" "--timeout"
run_local --project pair-missing
expect "run-local.sh stops on an unknown project" 2 "pair-missing"

# The helpers of the kit: stack_start, stack_stop, stack_port_check. The stub never answers, so
# these cases cover each way that a start fails, and the stop.
export STUB_START=wait
out="$(STUB_COMMAND="sleep 60" "$run_local" --project pair --timeout 2 2>&1)"; got=$?
expect "a Service that does not answer within the time limit is exit 1" 1 \
  "the probe did not answer within 2 s" "start: failed"
expect "the wait names the probe: any HTTP response on / when the Service names no path" 1 \
  "GET http://127.0.0.1:$STUB_PORT/ (any HTTP response, at most 2 s)"
expect "a failed start prints the path of the log file" 1 "log: $MS_KIT_PROJECTS_DIR/pair/.run/service.log"
expect_gone "a Service that does not answer in time is stopped" "$(group_of "$out")"

out="$(STUB_COMMAND="sleep 60" STUB_PATH=health "$run_local" --project pair --timeout 1 2>&1)"; got=$?
expect "with a probe path, the wait wants status 200 on that path" 1 \
  "GET http://127.0.0.1:$STUB_PORT/health (status 200, at most 1 s)"

SECONDS=0
out="$(STUB_COMMAND="sh -c exit" "$run_local" --project pair --timeout 60 2>&1)"; got=$?
expect "a Service that stops before it answers is exit 1" 1 \
  "the Service stopped before it answered" "start: failed"
expect_fast "a Service that stops is a failure before the time limit"

SECONDS=0
out="$(STUB_COMMAND='sh -c echo${IFS}BOOM;sleep${IFS}60' "$run_local" --project pair --timeout 60 2>&1)"; got=$?
expect "a log line that matches the failure pattern is exit 1" 1 \
  "its log shows a failed start: BOOM" "start: failed"
expect_fast "a failure line in the log is a failure before the time limit"
expect_gone "a Service whose log shows a failed start is stopped" "$(group_of "$out")"

out="$(STUB_START=launch "$run_local" --project pair 2>&1)"; got=$?
expect "stack_launch starts the Service in the background and returns" 0 "start: passed"
launched="$(group_of "$out")"
if [ -n "$launched" ] && kill -0 -- "-$launched" 2>/dev/null; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); printf 'FAIL the launched Service runs after start returns\n%s\n\n' "$out"
fi

out="$(STUB_START=launch "$run_local" --project pair 2>&1)"; got=$?
expect "start when the Service already runs is could not run" 3 "already runs" \
  "process group $launched" "--stop"
out="$(STUB_START=launch "$run_local" --project pair-two 2>&1)"; got=$?
expect "the Service of one project is not the Service of another" 0 "start: passed"
launched_two="$(group_of "$out")"

run_local --project pair --stop
expect "stop stops the Service that start launched" 0 "process group $launched" \
  "The port $STUB_PORT is free." "stop: passed"
expect_gone "stop stops each process of the Service" "$launched"
if [ -n "$launched_two" ] && kill -0 -- "-$launched_two" 2>/dev/null; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); printf 'FAIL stop stops only the Service of its own project\n'
fi

run_local --project pair --stop
expect "stop when the Service does not run exits 0 when the port is free" 0 \
  "The Service does not run" "stop: passed"
run_local --project pair-two --stop
expect "stop of the second project" 0 "process group $launched_two" "stop: passed"
expect_gone "stop of the second project stops its Service" "$launched_two"
unset STUB_START

# --- STACK ------------------------------------------------------------------------------------

project no-stack "SOURCE_REPO=$tmp/repo"
run --project no-stack
expect "a missing STACK is exit 2" 2 "STACK" "other, pair, stub"
expect_no "a missing STACK never reaches a Stack" "stub build:"

project unknown-stack "STACK=nope" "SOURCE_REPO=$tmp/repo"
run --project unknown-stack
expect "a STACK with no Stack folder is exit 2" 2 "STACK" "nope" "other, pair, stub"
expect_no "a file in the Stack folder is not listed as a Stack" "CONTRACT.md"

project bad-stack "STACK=../stacks/stub" "SOURCE_REPO=$tmp/repo"
run --project bad-stack
expect "a STACK that is not a folder name is exit 2" 2 "STACK" "other, pair, stub"

project upper-stack "STACK=Stub" "SOURCE_REPO=$tmp/repo"
out="$(LC_ALL=en_US.UTF-8 LC_COLLATE=en_US.UTF-8 "$build" --project upper-stack 2>&1)"; got=$?
expect "a STACK with an uppercase letter is exit 2, in any locale" 2 "STACK=Stub"

project empty-stack "STACK=" "SOURCE_REPO=$tmp/repo"
run --project empty-stack
expect "an empty STACK is exit 2" 2 "STACK"

project unknown-key "STACK=stub" "SOURCE_REPO=$tmp/repo" "COLOR=blue"
run --project unknown-key
expect "an unknown key is exit 2" 2 "COLOR"

project foreign-key "STACK=stub" "SOURCE_REPO=$tmp/repo" "OTHER_KEY=x"
run --project foreign-key
expect "a key of another Stack is exit 2" 2 "OTHER_KEY" "other"

project bad-line "STACK=stub" "SOURCE_REPO=$tmp/repo" "not a key line"
run --project bad-line
expect "a line that is not KEY=value is exit 2" 2 "not a key line"

# --- The manifest -----------------------------------------------------------------------------

# manifest_case <name> <manifest lines...> — a Stack with that manifest and a project of it.
manifest_case() {
  local name="$1"
  shift
  mkdir -p "$MS_KIT_STACKS_DIR/$name/scripts"
  cp "$MS_KIT_STACKS_DIR/stub/scripts/build.sh" "$MS_KIT_STACKS_DIR/$name/scripts/"
  printf '%s\n' "$@" > "$MS_KIT_STACKS_DIR/$name/manifest.env"
  project "$name" "STACK=$name" "SOURCE_REPO=$tmp/repo"
  run --project "$name"
}

manifest_case version-two "CONTRACT_VERSION=2" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN="
expect "a manifest with another contract version is exit 3" 3 "CONTRACT_VERSION" "2" "1"
expect_no "another contract version never reaches the Stack" "stub build:"

manifest_case no-toolchain "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS="
expect "a manifest with a missing key is exit 3" 3 "TOOLCHAIN"

manifest_case extra-key "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN=" "COLOR=blue"
expect "a manifest with an unknown key is exit 3" 3 "COLOR"

manifest_case half-pair "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=start" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN="
expect "OPTIONAL_OPERATIONS is empty or the pair start and stop" 3 "OPTIONAL_OPERATIONS"

manifest_case common-key "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" \
  "SERVICE_ENV_KEYS=SOURCE_REPO" "TOOLCHAIN="
expect "a Stack key that is a common key is exit 3" 3 "SOURCE_REPO"

manifest_case bad-toolchain "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN=stubtool"
expect "a TOOLCHAIN entry is tool:version" 3 "TOOLCHAIN" "stubtool"

manifest_case sourced "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN=stubtool:1" "touch $tmp/sourced-marker"
if [ -e "$tmp/sourced-marker" ]; then
  fail=$((fail + 1)); echo "FAIL the manifest is parsed and never sourced: the marker exists"
else
  pass=$((pass + 1))
fi
expect "a manifest line that is not KEY=value is exit 3" 3 "touch"

mkdir -p "$MS_KIT_STACKS_DIR/no-manifest"
project no-manifest "STACK=no-manifest" "SOURCE_REPO=$tmp/repo"
run --project no-manifest
expect "a Stack folder with no manifest is exit 3" 3 "manifest.env"

manifest_case no-build "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" "TOOLCHAIN="
rm "$MS_KIT_STACKS_DIR/no-build/scripts/build.sh"
run --project no-build
expect "a Stack with no build script is exit 3" 3 "build"

manifest_case not-executable "CONTRACT_VERSION=1" "OPTIONAL_OPERATIONS=" "SERVICE_ENV_KEYS=" \
  "TOOLCHAIN="
chmod -x "$MS_KIT_STACKS_DIR/not-executable/scripts/build.sh"
run --project not-executable
expect "a build script that is not executable is exit 3" 3 "executable"

# --- The override of the source checkout -------------------------------------------------------

# HARNESS_SOURCE_REPO=<project>:<path> names the source checkout of one project. The source
# repository of a call: --repo, else the path of the override when its project is the project of
# the call, else SOURCE_REPO.
mkdir -p "$tmp/override-repo"
out="$(HARNESS_SOURCE_REPO="good:$tmp/override-repo" "$build" --project good 2>&1)"; got=$?
expect "build.sh with the override for the project runs the Stack in the path of the override" 0 \
  "stub build: cwd=$tmp/override-repo" "stub build: repo=$tmp/override-repo"
expect "the Stack script still gets the service.env value of SOURCE_REPO" 0 \
  "stub build: SOURCE_REPO=$tmp/repo"

out="$(HARNESS_SOURCE_REPO="good:$tmp/override-repo" "$test_sh" --project good 2>&1)"; got=$?
expect "test.sh with the override for the project runs the Stack in the path of the override" 0 \
  "stub test: repo=$tmp/override-repo"

out="$(HARNESS_SOURCE_REPO="check-clean:$tmp/bad-repo" "$check_sh" --project check-clean 2>&1)"; got=$?
expect "check.sh with the override for the project checks the path of the override" 1 \
  "Checking $tmp/bad-repo" "stub check: cwd=$tmp/bad-repo" "CORE-11"

printf '1.2.5\n' > "$tmp/version-repo/VERSION"
printf '4.0.0\n' > "$tmp/version-other-repo/VERSION"
out="$(HARNESS_SOURCE_REPO="version:$tmp/version-other-repo" "$set_version_sh" --project version bump 2>&1)"; got=$?
expect "set-version.sh with the override for the project runs the Stack in the path of the override" 0 \
  "repo: $tmp/version-other-repo" "target version: 4.0.1"
if [ "$(cat "$tmp/version-other-repo/VERSION")" = 4.0.1 ] && [ "$(cat "$tmp/version-repo/VERSION")" = 1.2.5 ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); echo "FAIL set-version.sh with the override sets the version in the path of the override only"
fi

out="$(HARNESS_SOURCE_REPO="pair:$tmp/override-repo" "$run_local" --project pair 2>&1)"; got=$?
expect "run-local.sh with the override for the project runs the Stack in the path of the override" 0 \
  "stub start: cwd=$tmp/override-repo"

out="$(HARNESS_SOURCE_REPO="good:$tmp/override-repo" "$build" --project good --repo "$tmp/other-repo" 2>&1)"; got=$?
expect "--repo wins over the override" 0 "stub build: cwd=$tmp/other-repo" "stub build: repo=$tmp/other-repo"

out="$(HARNESS_SOURCE_REPO="check-clean:$tmp/override-repo" "$build" --project good 2>&1)"; got=$?
expect "an override for another project has no effect on the call" 0 \
  "stub build: cwd=$tmp/repo" "stub build: repo=$tmp/repo"

out="$(HARNESS_SOURCE_REPO="nothing-here:/no/such/folder" "$build" --project good 2>&1)"; got=$?
expect "an override for a project with no folder has no effect on the call" 0 "stub build: repo=$tmp/repo"

out="$(HARNESS_SOURCE_REPO="" "$build" --project good 2>&1)"; got=$?
expect "an empty variable is no variable" 0 "stub build: repo=$tmp/repo"
expect_no "an empty variable names no override" "HARNESS_SOURCE_REPO"

out="$(cd "$MS_KIT_PROJECTS_DIR/good" && HARNESS_SOURCE_REPO="good:$tmp/override-repo" "$build" 2>&1)"; got=$?
expect "the override applies to the project of the working directory" 0 \
  "stub build: project=good" "stub build: repo=$tmp/override-repo"

out="$(HARNESS_SOURCE_REPO="no-repo:$tmp/override-repo" "$build" --project no-repo 2>&1)"; got=$?
expect "a project with no SOURCE_REPO works with the override" 0 "stub build: repo=$tmp/override-repo"
run --project no-repo
expect "no SOURCE_REPO, no --repo and no override: the message names the variable" 2 \
  "SOURCE_REPO" "--repo" "HARNESS_SOURCE_REPO=no-repo:<path>"

out="$(HARNESS_SOURCE_REPO="good:$tmp/nowhere" "$build" --project good 2>&1)"; got=$?
expect "a path of the override that is not a folder is exit 2" 2 "$tmp/nowhere" "HARNESS_SOURCE_REPO"
expect_no "a path of the override that is not a folder never reaches the Stack" "stub build:"

# Each wrong form stops each entry point with exit 2, and the message names the variable and the
# form. Two dots, a slash and a leading dot are not a folder name, as for --project.
for bad in "good" "$tmp/override-repo" ":$tmp/override-repo" "good:" ":" \
  "../good:$tmp/override-repo" ".good:$tmp/override-repo" "a/b:$tmp/override-repo" \
  "$tmp/override-repo:good" "good:override-repo" "good:~/override-repo" "good:./override-repo"; do
  for script in build.sh test.sh check.sh set-version.sh run-local.sh; do
    project=good
    [ "$script" != run-local.sh ] || project=pair
    out="$(HARNESS_SOURCE_REPO="$bad" "$here/$script" --project "$project" 2>&1)"; got=$?
    expect "$script: the wrong form '$bad' is exit 2" 2 "HARNESS_SOURCE_REPO" "<project>:<path>"
    expect_no "$script: the wrong form '$bad' never reaches the Stack" "stub "
  done
done

out="$(HARNESS_SOURCE_REPO="good" "$build" --project good --repo "$tmp/other-repo" 2>&1)"; got=$?
expect "a wrong form stops the entry point also with --repo" 2 "HARNESS_SOURCE_REPO" "<project>:<path>"
out="$(HARNESS_SOURCE_REPO="good" "$build" --help 2>&1)"; got=$?
expect "--help prints the usage also with a wrong form" 0 "Usage:"

for script in build.sh test.sh check.sh set-version.sh run-local.sh; do
  out="$("$here/$script" --help 2>&1)"; got=$?
  expect "$script: the usage states the order of the source repository" 0 \
    "--repo" "HARNESS_SOURCE_REPO" "<project>:<path>" "else SOURCE_REPO"
done

# The hurl runner does not read the override: a wrong form does not stop it.
project suite "STACK=stub" "SOURCE_REPO=$tmp/repo"
mkdir -p "$tmp/bin" "$MS_KIT_PROJECTS_DIR/suite/acceptance-tests/suites" \
  "$MS_KIT_PROJECTS_DIR/suite/acceptance-tests/environments"
: > "$MS_KIT_PROJECTS_DIR/suite/acceptance-tests/suites/smoke.hurl"
: > "$MS_KIT_PROJECTS_DIR/suite/acceptance-tests/environments/common.env"
: > "$MS_KIT_PROJECTS_DIR/suite/acceptance-tests/environments/local.env"
printf '#!/bin/sh\necho "stub hurl: $*"\n' > "$tmp/bin/hurl"
chmod +x "$tmp/bin/hurl"
out="$(PATH="$tmp/bin:$PATH" HARNESS_SOURCE_REPO="no-colon" "$here/run-suite.sh" --project suite 2>&1)"; got=$?
expect "the hurl runner does not read the override" 0 "stub hurl: --test" "suites/smoke.hurl"

mkdir -p "$tmp/a:colon-repo"
out="$(HARNESS_SOURCE_REPO="good:$tmp/a:colon-repo" "$build" --project good 2>&1)"; got=$?
expect "only the first colon divides the value: a path can hold a colon" 0 \
  "stub build: repo=$tmp/a:colon-repo"

# --- The kit scripts of today use the same parser ---------------------------------------------

for script in test.sh check.sh set-version.sh; do
  out="$("$here/$script" --project no-stack 2>&1)"; got=$?
  expect "$script stops on a missing STACK" 2 "STACK"
  out="$("$here/$script" --project foreign-key 2>&1)"; got=$?
  expect "$script stops on a key of another Stack" 2 "OTHER_KEY"
  out="$("$here/$script" --project version-two 2>&1)"; got=$?
  expect "$script stops on another contract version" 3 "CONTRACT_VERSION"
done

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
