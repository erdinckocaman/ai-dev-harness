#!/usr/bin/env bash
# Tests for the operation version of this Stack at the neutral entry point
# kit/scripts/set-version.sh: exit status, output and the files after the run. They cover what the
# conformance test cannot know:
#
# - read prints the static version of pyproject.toml; a version that is not static is "could not
#   run" (exit 3);
# - set writes the version in pyproject.toml and in the entry of the project in uv.lock, which it
#   finds with PACKAGE_NAME; it changes no dependency version and no other line;
# - set corrects a uv.lock that drifted from pyproject.toml; when a file cannot take the version,
#   set changes no file (exit 3); a changed file keeps its mode;
# - set needs no network, and does not change the environment of the Service;
# - after a set, the build output is stale: test.sh and check.sh exit 3 and name build.sh; after a
#   new build.sh, which accepts the uv.lock that set wrote, both run.
#
# Each case runs on a fresh copy of the sample repository (../sample/repo). The test never calls
# a script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest. The cases of the build output can download the packages of
# the sample and the check tool; the cases of set run with no network.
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

repo="$tmp/repo"
pyproject="$repo/pyproject.toml"
lock="$repo/uv.lock"

# service_env [<line>...] — writes the service.env of the project sample: the Stack keys of the
# sample service.env, then the lines (a later line wins).
service_env() {
  {
    grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
    printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$repo"
    [ $# -eq 0 ] || printf '%s\n' "$@"
  } > "$MS_KIT_PROJECTS_DIR/sample/service.env"
}

# fresh — a new copy of the sample repository, and its service.env.
fresh() {
  rm -rf "$repo"
  cp -R "$stack_dir/sample/repo" "$repo"
  service_env
}

# replace <file> <sed expression> — edits the file with sed, and keeps the file.
replace() {
  sed "$2" "$1" > "$tmp/edit" && cat "$tmp/edit" > "$1"
}

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <script> [<args>...] — runs a kit script for the sample; $out and $got.
run() {
  local script="$1"
  shift
  out="$("$kit/$script" --project sample "$@" 2>&1)"; got=$?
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

# expect_last <case> <line> — the last line of the output of the last run is <line>.
expect_last() {
  local last
  last="$(printf '%s\n' "$out" | tail -n 1)"
  if [ "$last" = "$2" ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$1"
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want the last line "%s"; got "%s"\n%s\n\n' "$1" "$2" "$last" "$out"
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

# holds <file> <line> — the file holds the line, as a whole line.
holds() { grep -qxF -- "$2" "$1"; }

# --- read -------------------------------------------------------------------------------------

fresh
run set-version.sh
expect "the read gives the version of pyproject.toml" 0 "current version: 0.1.0"

replace "$pyproject" 's/^version = "0.1.0"$/dynamic = ["version"]/'
run set-version.sh
expect "a version in project.dynamic is could not run" 3 "not static" "version: could not run"

fresh
replace "$pyproject" '/^version = "0.1.0"$/d'
run set-version.sh
expect "a pyproject.toml with no version is could not run" 3 "not static" "version: could not run"

fresh
rm "$pyproject"
run set-version.sh
expect "a repository with no pyproject.toml is could not run" 3 "pyproject.toml" \
  "version: could not run"

mkdir -p "$tmp/old-uv"
printf '#!/bin/sh\necho "uv 0.1.0 (0000000 2024-01-01)"\n' > "$tmp/old-uv/uv"
chmod +x "$tmp/old-uv/uv"
fresh
out="$(env PATH="$tmp/old-uv:$PATH" "$kit/set-version.sh" --project sample 2>&1)"; got=$?
expect "a uv that does not meet its pin is could not run for read" 3 "uv 0.1.0" \
  "version: could not run"

# --- set --------------------------------------------------------------------------------------

# entry_version <file> — prints the version line after the line name = "text-tools" of uv.lock.
entry_version() {
  grep -A 1 -x 'name = "text-tools"' "$1" | sed -n 2p
}
# changed_lines <before> <after> — prints the lines that differ between the files, with < and >.
changed_lines() {
  diff "$1" "$2" | grep '^[<>]'
}

fresh
cp "$pyproject" "$tmp/pyproject.before"
cp "$lock" "$tmp/lock.before"
run set-version.sh 1.4.0
expect "set changes pyproject.toml and uv.lock" 0 "updated 2 file(s):" "  pyproject.toml" "  uv.lock"
expect_last "set ends with the result line" "version: passed"
check "pyproject.toml holds the new version, and no other line changed" \
  [ "$(changed_lines "$tmp/pyproject.before" "$pyproject")" = '< version = "0.1.0"
> version = "1.4.0"' ]
check "the entry of the project in uv.lock holds the new version" \
  [ "$(entry_version "$lock")" = 'version = "1.4.0"' ]
check "uv.lock changes only the version of the project: no dependency version changed" \
  [ "$(changed_lines "$tmp/lock.before" "$lock")" = '< version = "0.1.0"
> version = "1.4.0"' ]
run set-version.sh
expect "a second read gives the new version" 0 "current version: 1.4.0"

run set-version.sh 1.4.0
expect "set to the version of both files changes no file" 0 "version already 1.4.0 — no change"
expect_last "a set with no change ends with the result line" "version: passed"

# PACKAGE_NAME as pyproject.toml can write it; uv.lock writes the normalized name.
fresh
service_env "PACKAGE_NAME=Text_Tools"
run set-version.sh bump
expect "set finds the entry of uv.lock with the normalized PACKAGE_NAME" 0 "updated 2 file(s):"
check "the entry of the normalized name holds the new version" \
  [ "$(entry_version "$lock")" = 'version = "0.1.1"' ]

# A uv.lock that drifted from pyproject.toml, as uv version --frozen leaves it.
fresh
awk '{ print } $0 == "name = \"text-tools\"" { getline; print "version = \"0.0.9\"" }' "$lock" > "$tmp/edit" \
  && cat "$tmp/edit" > "$lock"
check "the fixture: the entry of uv.lock drifted" [ "$(entry_version "$lock")" = 'version = "0.0.9"' ]
run set-version.sh 0.1.0
expect "set corrects a uv.lock that drifted, when pyproject.toml holds the version" 0 \
  "updated 1 file(s):" "  uv.lock"
check "the drifted entry holds the version" [ "$(entry_version "$lock")" = 'version = "0.1.0"' ]

# An edited file keeps its mode.
fresh
chmod 664 "$pyproject"
chmod 640 "$lock"
run set-version.sh bump major
expect "bump major sets the next major version" 0 "target version: 1.0.0"
check "an edited pyproject.toml keeps its mode" [ "$(ls -l "$pyproject" | cut -c1-10)" = "-rw-rw-r--" ]
check "an edited uv.lock keeps its mode" [ "$(ls -l "$lock" | cut -c1-10)" = "-rw-r-----" ]

# --- The files that cannot take the version ---------------------------------------------------

fresh
cp "$pyproject" "$tmp/pyproject.before"
service_env "PACKAGE_NAME=other-name"
run set-version.sh 0.2.0
expect "no entry of PACKAGE_NAME in uv.lock is could not run" 3 "other-name" "uv.lock" \
  "version: could not run"
check "no entry of PACKAGE_NAME changes no file" cmp -s "$tmp/pyproject.before" "$pyproject"

fresh
rm "$lock"
run set-version.sh 0.2.0
expect "a repository with no uv.lock is could not run for set" 3 "uv.lock" "version: could not run"
check "no uv.lock changes no file" cmp -s "$tmp/pyproject.before" "$pyproject"
check "set does not write a uv.lock" [ ! -e "$lock" ]

fresh
service_env "PACKAGE_NAME="
run set-version.sh 0.2.0
expect "an empty PACKAGE_NAME is a usage error for set" 2 "PACKAGE_NAME"
check "an empty PACKAGE_NAME changes no file" cmp -s "$tmp/pyproject.before" "$pyproject"

# --- No network -------------------------------------------------------------------------------

# An empty cache of uv, offline uv, and a proxy that refuses each connection: a set that locks
# again, or gets a package, fails here.
fresh
out="$(env UV_CACHE_DIR="$tmp/empty-cache" UV_OFFLINE=1 HTTP_PROXY=http://127.0.0.1:9 \
  HTTPS_PROXY=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9 \
  "$kit/set-version.sh" --project sample 3.0.0 2>&1)"; got=$?
expect "set with no network passes" 0 "updated 2 file(s):" "version: passed"
check "the set with no network wrote the entry of uv.lock" \
  [ "$(entry_version "$lock")" = 'version = "3.0.0"' ]

# --- The build output -------------------------------------------------------------------------

# A copy of the sample in git, with an origin: check.sh runs the commit check against
# origin/main first.
fresh
git_quiet() { git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
git_quiet init -b main
git_quiet add -A
git_quiet commit -m "Add the sample"
git clone -q --bare "$repo" "$tmp/origin.git"
git_quiet remote add origin "$tmp/origin.git"
git_quiet fetch origin

# environment_state — prints the record of the build output and the installed packages.
environment_state() {
  cat "$repo/.venv/ms-kit-build.record" 2>/dev/null
  ls "$repo"/.venv/lib/python*/site-packages 2>/dev/null | grep 'dist-info$'
}

run build.sh
expect "the sample builds" 0 "build: passed"
state_before="$(environment_state)"
run set-version.sh 2.0.0
expect "set after a build passes" 0 "version: passed"
check "set does not change the environment of the Service" [ "$(environment_state)" = "$state_before" ]
check "the fixture: the environment holds the project at the version of before" \
  sh -c 'printf "%s\n" "$1" | grep -q "^text_tools-0.1.0.dist-info$"' sh "$state_before"

run test.sh
expect "after a set, test.sh finds stale build output" 3 "build.sh"
run check.sh
expect "after a set, check.sh finds stale build output" 3 "build.sh"

run build.sh
expect "build.sh accepts the uv.lock that set wrote" 0 "build: passed"
run test.sh
expect "after a new build, test.sh runs" 0 "test: passed"
run check.sh
expect "after a new build, check.sh runs" 0 "check: passed"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
