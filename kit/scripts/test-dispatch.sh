#!/usr/bin/env bash
# Tests for the dispatch of the Stack contract at its outer seam: a neutral entry point
# (kit/scripts/build.sh, kit/scripts/test.sh) in, its exit status and output out.
#
# The test writes two stub Stacks, "stub" and "other", in a temp folder and moves the Stack
# folder there with MS_KIT_STACKS_DIR, as it moves the projects folder with MS_KIT_PROJECTS_DIR.
# The build script and the test script of the stub print what they receive and exit with
# STUB_EXIT. The test script gives STUB_TOTALS to the kit helper stack_test_result when it is set.
# The test needs no JDK, and it names no real Stack.
#
# Usage: bash kit/scripts/test-dispatch.sh
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
build="$here/build.sh"
test_sh="$here/test.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
export MS_KIT_STACKS_DIR="$tmp/stacks"
mkdir -p "$MS_KIT_PROJECTS_DIR" "$MS_KIT_STACKS_DIR" "$tmp/repo" "$tmp/other-repo"
unset STUB_EXIT STUB_TOTALS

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

# --- STACK ------------------------------------------------------------------------------------

project no-stack "SOURCE_REPO=$tmp/repo"
run --project no-stack
expect "a missing STACK is exit 2" 2 "STACK" "other, stub"
expect_no "a missing STACK never reaches a Stack" "stub build:"

project unknown-stack "STACK=nope" "SOURCE_REPO=$tmp/repo"
run --project unknown-stack
expect "a STACK with no Stack folder is exit 2" 2 "STACK" "nope" "other, stub"
expect_no "a file in the Stack folder is not listed as a Stack" "CONTRACT.md"

project bad-stack "STACK=../stacks/stub" "SOURCE_REPO=$tmp/repo"
run --project bad-stack
expect "a STACK that is not a folder name is exit 2" 2 "STACK" "other, stub"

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
