#!/usr/bin/env bash
# Tests for the operation test of this Stack at the neutral entry point kit/scripts/test.sh: exit
# status and output. They cover what the conformance test cannot know:
#
# - test never builds: with no build output, or with stale build output, it exits 3 and names
#   build.sh; it never changes the environment of the Service;
# - the selector form of this Stack, a pytest node ID (<path>[::<name>]); a selector that starts
#   with - or @ is a usage error (exit 2), so that no option of the caller reaches pytest;
# - the totals come from the XML report: a failed test, a skipped test, a collection error, and
#   zero tests (a selector with no match, each test skipped);
# - an internal error of pytest, a usage error of pytest that no selector causes (a wrong option
#   in its configuration, a plugin that cannot be found, a conftest.py that does not import), a
#   missing tool and a tool that does not meet its pin are "could not run" (exit 3);
# - the configuration of pytest in the repository stays in effect; the pytest options in the
#   environment of the caller have no effect.
#
# Each case runs on one copy of the sample repository (../sample/repo). Some cases add files to
# the copy and remove them after the case. The test never calls a script of the Stack folder
# directly.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest. The build can download the packages of the sample and the
# check tool; it never downloads an interpreter.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
kit="$(cd "$stack_dir/../../kit/scripts" && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
unset MS_KIT_STACKS_DIR
mkdir -p "$MS_KIT_PROJECTS_DIR/sample"

# --- Fixture ----------------------------------------------------------------------------------

repo="$tmp/repo"
cp -R "$stack_dir/sample/repo" "$repo"
{
  grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
  printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$repo"
} > "$MS_KIT_PROJECTS_DIR/sample/service.env"

# The sample has three tests in one file: two of slugify and one of word_count.
sample_file="tests/test_text_tools.py"
sample_test="$sample_file::test_word_count_counts_the_words"

# put <file> — writes stdin to <file> in the copy, creating its folder.
put() { mkdir -p "$(dirname "$repo/$1")"; cat > "$repo/$1"; }

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run [VAR=value...] [--] [<selector>...] — runs test.sh for the sample with those variables and
# selectors; $out and $got.
run() {
  local vars=()
  while [ $# -gt 0 ]; do
    case "$1" in
      *=*) vars+=("$1"); shift ;;
      *) break ;;
    esac
  done
  out="$(env ${vars[@]+"${vars[@]}"} "$kit/test.sh" --project sample "$@" 2>&1)"; got=$?
}

# build — runs build.sh for the sample; stops the test when the build fails.
build() {
  local log
  log="$("$kit/build.sh" --project sample 2>&1)" \
    || { printf 'FAIL the fixture: build.sh failed\n%s\n' "$log"; exit 1; }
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
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want exit %s with %s; got %s\n%s\n\n' "$name" "$want" "$*" "$got" "$out"
  fi
}

# expect_last <case> <exit> <line> — the last run exited <exit>, and <line> is its last line.
expect_last() {
  local name="$1" want="$2" line="$3" last
  last="$(printf '%s\n' "$out" | tail -n 1)"
  if [ "$got" -eq "$want" ] && [ "$last" = "$line" ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want exit %s and the last line %s; got %s\n%s\n\n' "$name" "$want" "$line" "$got" "$out"
  fi
}

# check <case> <command...> — the command succeeds.
check() {
  local name="$1"
  shift
  if "$@"; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n' "$name"
  fi
}

# --- No build output --------------------------------------------------------------------------

run
expect "with no build output, test exits 3 and names build.sh" 3 \
  "test: could not run:" "build.sh"
check "test does not build" [ ! -e "$repo/.venv" ]

# --- The full suite ---------------------------------------------------------------------------

build
venv_state() { (cd "$repo/.venv" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done); }
venv_before="$(venv_state)"
run
check "test does not change the environment of the Service" [ "$(venv_state)" = "$venv_before" ]
expect "the full suite names pytest" 0 "pytest "
expect_last "the full suite passes with the total line" 0 \
  "test: passed: tests 3, failures 0, errors 0, skipped 0"

# --- Selectors --------------------------------------------------------------------------------

run "$sample_test"
expect_last "a node ID selects one test" 0 "test: passed: tests 1, failures 0, errors 0, skipped 0"
run "$sample_file"
expect_last "a path selects the tests of the file" 0 \
  "test: passed: tests 3, failures 0, errors 0, skipped 0"
run "$sample_test" "$sample_file::test_slugify_drops_the_punctuation"
expect_last "two node IDs select two tests" 0 \
  "test: passed: tests 2, failures 0, errors 0, skipped 0"

run "$sample_file::test_no_such_test"
expect_last "a test name with no match is a failure with zero tests" 1 \
  "test: failed: tests 0, failures 0, errors 0, skipped 0"
run "tests/test_no_such_file.py"
expect_last "a path with no match is a failure with zero tests" 1 \
  "test: failed: tests 0, failures 0, errors 0, skipped 0"

run -- -k
expect "a selector that starts with - is a usage error" 2 "test: usage error:" "-k"
check "no option of the caller reaches pytest" sh -c '! printf "%s\n" "$1" | grep -q "^pytest "' sh "$out"
run -- --version
expect "a selector --version is a usage error" 2 "test: usage error:"
printf '%s\n' -q "$sample_test" > "$tmp/arguments.txt"
run "@$tmp/arguments.txt"
expect "a selector that starts with @ (a file of pytest arguments) is a usage error" 2 \
  "test: usage error:"
run ""
expect "an empty selector is a usage error" 2 "test: usage error:"

# --- Failures, skipped tests and errors -------------------------------------------------------

put tests/test_more.py <<'PY'
import pytest


def test_passes() -> None:
    assert True


def test_fails() -> None:
    assert 1 == 2


@pytest.mark.skip(reason="not yet")
def test_skipped() -> None:
    assert True
PY
run
expect "a failed test is a failure, and the output names it" 1 \
  "FAILED tests.test_more::test_fails"
expect_last "the total line counts the failed and the skipped test" 1 \
  "test: failed: tests 6, failures 1, errors 0, skipped 1"
run tests/test_more.py::test_passes tests/test_more.py::test_skipped
expect_last "a skipped test is in the total line and is not a pass" 0 \
  "test: passed: tests 2, failures 0, errors 0, skipped 1"
run tests/test_more.py::test_skipped
expect_last "a run where each test is skipped is a failure" 1 \
  "test: failed: tests 1, failures 0, errors 0, skipped 1"
rm -f "$repo/tests/test_more.py"

put tests/test_broken.py <<'PY'
import no_such_module  # noqa: F401


def test_never_runs() -> None:
    assert True
PY
run
expect "a collection error (an import error) is a failure, and the output names it" 1 \
  "ERROR  tests.test_broken" "test: failed:"
rm -f "$repo/tests/test_broken.py"

# pytest exits 4 (a usage error) for a selector with no match, and also for a usage error that
# no selector causes: that one is could not run.
put conftest.py <<'PY'
import no_such_module  # noqa: F401
PY
run
expect "a conftest.py that does not import is a usage error of pytest: could not run" 3 \
  "test: could not run:" "usage error"
rm -f "$repo/conftest.py"
put pytest.ini <<'INI'
[pytest]
addopts = --no-such-option
INI
run
expect "a wrong option in the configuration of pytest is could not run" 3 \
  "test: could not run:" "usage error"
run "$sample_test"
expect "a wrong option in the configuration of pytest is could not run, also with a selector" 3 \
  "test: could not run:" "usage error"
put pytest.ini <<'INI'
[pytest]
addopts = -p no_such_plugin
INI
run
expect "a plugin that cannot be found is could not run" 3 "test: could not run:" "usage error"
put pytest.ini <<'INI'
[pytest]
addopts = -k "("
INI
run
expect "with no selector, a usage error after the start of the run is could not run" 3 \
  "test: could not run:" "usage error"
rm -f "$repo/pytest.ini"
put conftest.py <<'PY'
def pytest_sessionstart(session):
    raise RuntimeError("an internal error")
PY
run
expect "an internal error of pytest is could not run" 3 "test: could not run:" "internal error"
rm -f "$repo/conftest.py"

# --- No new build for a source change ---------------------------------------------------------

cp "$repo/src/text_tools/__init__.py" "$tmp/init.py"
sed 's/return len(/return 1 + len(/' "$tmp/init.py" > "$repo/src/text_tools/__init__.py"
if cmp -s "$tmp/init.py" "$repo/src/text_tools/__init__.py"; then
  echo "FAIL the fixture: word_count of the sample has no line 'return len('"
  fail=$((fail + 1))
fi
run "$sample_test"
expect "a changed source file needs no new build: the test sees the change" 1 \
  "FAILED tests.test_text_tools::test_word_count_counts_the_words"
cp "$tmp/init.py" "$repo/src/text_tools/__init__.py"

# --- The configuration of pytest --------------------------------------------------------------

run PYTEST_ADDOPTS="-k slugify"
expect_last "PYTEST_ADDOPTS of the caller has no effect" 0 \
  "test: passed: tests 3, failures 0, errors 0, skipped 0"
put pytest.ini <<'INI'
[pytest]
addopts = -k slugify
INI
run
expect_last "the configuration of pytest in the repository stays in effect" 0 \
  "test: passed: tests 2, failures 0, errors 0, skipped 0"
rm -f "$repo/pytest.ini"

# --- Stale build output -----------------------------------------------------------------------

for file in pyproject.toml uv.lock; do
  cp "$repo/$file" "$tmp/$file"
  printf '\n' >> "$repo/$file"
  run
  expect "a changed $file makes the build output stale: test exits 3 and names build.sh" 3 \
    "stale" "test: could not run:" "build.sh"
  cp "$tmp/$file" "$repo/$file"
done
run
expect "the build output is current again when pyproject.toml and uv.lock are as they were" 0 "test: passed:"

mv "$repo/.venv/bin/pytest" "$tmp/pytest"
run
expect "no pytest in the environment is could not run" 3 "test: could not run:" "pytest"
mv "$tmp/pytest" "$repo/.venv/bin/pytest"

# --- The toolchain ----------------------------------------------------------------------------

# path_without <dir> <pattern>... — fills <dir> with a link to each command on PATH whose name
# matches no <pattern> (a case glob), and prints a PATH of that one folder.
path_without() {
  local target="$1" dir entry name pattern skip
  shift
  mkdir -p "$target"
  local IFS=:
  for dir in $PATH; do
    [ -d "$dir" ] || continue
    for entry in "$dir"/*; do
      [ -x "$entry" ] && [ ! -d "$entry" ] || continue
      name="${entry##*/}" skip=0
      for pattern in "$@"; do
        case "$name" in $pattern) skip=1 ;; esac
      done
      [ "$skip" -eq 0 ] || continue
      [ -e "$target/$name" ] || ln -s "$entry" "$target/$name"
    done
  done
  printf '%s\n' "$target"
}

no_uv="$(path_without "$tmp/no-uv" 'uv' 'uvx')"
run PATH="$no_uv"
expect "no uv on PATH is could not run" 3 "test: could not run:" "uv"

mkdir -p "$tmp/old-uv"
printf '#!/bin/sh\necho "uv 0.9.18 (0cee76417 2025-12-16)"\n' > "$tmp/old-uv/uv"
chmod +x "$tmp/old-uv/uv"
run PATH="$tmp/old-uv:$PATH"
expect "a uv that does not meet the pin is could not run" 3 "test: could not run:" "0.9.18"

echo
echo "test-test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
