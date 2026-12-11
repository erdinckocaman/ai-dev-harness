#!/usr/bin/env bash
# Tests for the operation build of this Stack at the neutral entry point kit/scripts/build.sh:
# exit status and output. They cover what the conformance test cannot know:
#
# - build makes the environment of the Service from uv.lock, and the environment of the check
#   tool of the Stack; it names uv, the interpreter and the check tool that it used;
# - build never changes uv.lock, and makes no distribution file;
# - a uv.lock that does not match pyproject.toml is a failure (exit 1);
# - no uv.lock, no pyproject.toml, no uv on PATH, a uv that does not meet its pin, and no
#   interpreter of the pin are "could not run" (exit 3);
# - no operation downloads an interpreter: on a machine with no interpreter of the pin, build
#   stops, also when the caller permits downloads;
# - the environment of the caller does not move the environment of the Service, and does not
#   turn off the check of the lock file.
#
# Each case builds a copy of the sample repository (../sample/repo). The test never calls a
# script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest. The first build can download the packages of the sample
# and the check tool; it never downloads an interpreter.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
build="$(cd "$stack_dir/../../kit/scripts" && pwd -P)/build.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
unset MS_KIT_STACKS_DIR
mkdir -p "$MS_KIT_PROJECTS_DIR/sample"

# --- Fixture ----------------------------------------------------------------------------------

cp -R "$stack_dir/sample/repo" "$tmp/repo"
{
  grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
  printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$tmp/repo"
} > "$MS_KIT_PROJECTS_DIR/sample/service.env"

uv_pin="$(sed -n 's/^TOOLCHAIN=.*uv:\([^ ]*\).*/\1/p' "$stack_dir/manifest.env")"
python_pin="$(sed -n 's/^TOOLCHAIN=.*python:\([^ ]*\).*/\1/p' "$stack_dir/manifest.env")"
ruff_pin="$(sed -n 's/^ruff==//p' "$stack_dir/checks/requirements.txt" 2>/dev/null)"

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

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run [VAR=value...] — runs build.sh for the sample with those variables; $out and $got.
run() {
  out="$(env "$@" "$build" --project sample 2>&1)"; got=$?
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

lock_sum() { cksum < "$tmp/repo/uv.lock"; }
no_distribution() {
  [ -z "$(find "$tmp/repo" -path "$tmp/repo/.venv" -prune -o \( -name '*.whl' -o -name '*.tar.gz' -o -name dist \) -print)" ]
}

# --- The build --------------------------------------------------------------------------------

lock_before="$(lock_sum)"
run PATH="$PATH"
expect "the sample builds" 0 "uv $uv_pin" "Python $python_pin" "ruff $ruff_pin" "build: passed"
check "build does not change uv.lock" [ "$(lock_sum)" = "$lock_before" ]
check "build makes no distribution file" no_distribution
check "the environment of the Service is .venv/ at the root" [ -x "$tmp/repo/.venv/bin/python" ]
check "the project and the dev group are in the environment" \
  "$tmp/repo/.venv/bin/python" -c 'import text_tools, pytest'

# "ruff <version>: <path>" names the check tool that the build made.
ruff="$(printf '%s\n' "$out" | sed -n 's/^ruff [^ ]*: //p' | head -n 1)"
check "the check tool meets the pin of checks/requirements.txt" \
  sh -c '[ -n "$2" ] && "$1" --version | grep -qx "ruff $2"' sh "$ruff" "$ruff_pin"

run PATH="$PATH"
expect "a second build keeps the current environment of the check tool" 0 \
  "The check tool is current" "build: passed"

run PATH="$PATH" UV_PROJECT_ENVIRONMENT="$tmp/elsewhere" UV_NO_EDITABLE=1 UV_NO_DEV=1
expect "the environment of the caller does not change the environment of the Service" 0 \
  "build: passed"
check "no environment outside the repository" [ ! -e "$tmp/elsewhere" ]
check "the dev group stays in the environment" "$tmp/repo/.venv/bin/python" -c 'import pytest'

# --- The lock file ----------------------------------------------------------------------------

cp "$tmp/repo/pyproject.toml" "$tmp/pyproject.toml"
sed 's/^dependencies = \[\]/dependencies = ["iniconfig"]/' "$tmp/pyproject.toml" > "$tmp/repo/pyproject.toml"
if cmp -s "$tmp/pyproject.toml" "$tmp/repo/pyproject.toml"; then
  echo "FAIL the fixture: the sample pyproject.toml has no line 'dependencies = []'"
  fail=$((fail + 1))
fi
lock_before="$(lock_sum)"
run PATH="$PATH"
expect "a uv.lock that does not match pyproject.toml is a failure" 1 "uv.lock" "build: failed"
check "a failed build does not change uv.lock" [ "$(lock_sum)" = "$lock_before" ]
run PATH="$PATH" UV_FROZEN=1
expect "UV_FROZEN of the caller does not turn off the check of uv.lock" 1 "build: failed"
cp "$tmp/pyproject.toml" "$tmp/repo/pyproject.toml"

mv "$tmp/repo/uv.lock" "$tmp/uv.lock"
run PATH="$PATH"
expect "a repository with no uv.lock is could not run" 3 "uv.lock" "build: could not run"
check "build does not write a uv.lock" [ ! -e "$tmp/repo/uv.lock" ]
mv "$tmp/uv.lock" "$tmp/repo/uv.lock"

mv "$tmp/repo/pyproject.toml" "$tmp/pyproject.toml"
run PATH="$PATH"
expect "a repository with no pyproject.toml is could not run" 3 "pyproject.toml" \
  "build: could not run"
mv "$tmp/pyproject.toml" "$tmp/repo/pyproject.toml"

# --- The toolchain ----------------------------------------------------------------------------

run PATH="$(path_without "$tmp/no-uv" uv)"
expect "no uv on PATH is could not run" 3 "uv:$uv_pin" "build: could not run"

mkdir -p "$tmp/old-uv"
printf '#!/bin/sh\necho "uv 0.1.0 (0000000 2024-01-01)"\n' > "$tmp/old-uv/uv"
chmod +x "$tmp/old-uv/uv"
run PATH="$tmp/old-uv:$PATH"
expect "a uv that does not meet its pin is could not run" 3 "0.1.0" "uv:$uv_pin" \
  "build: could not run"

# A machine with no interpreter of the pin: no python on PATH and no managed interpreter. The
# caller permits downloads; build must not download one.
mkdir -p "$tmp/no-pythons"
run PATH="$(path_without "$tmp/path-no-python" 'python*' 'pypy*')" \
  UV_PYTHON_INSTALL_DIR="$tmp/no-pythons" UV_PYTHON_DOWNLOADS=automatic
expect "no interpreter of the pin is could not run" 3 "python:$python_pin" "build: could not run"
check "build downloads no interpreter" [ -z "$(ls -A "$tmp/no-pythons")" ]

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
