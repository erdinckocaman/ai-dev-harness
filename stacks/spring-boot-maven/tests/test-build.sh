#!/usr/bin/env bash
# Tests for the build operation of this Stack at the neutral entry point kit/scripts/build.sh:
# exit status and output. They cover what the conformance test cannot know: how the operation
# finds its toolchain (TOOLCHAIN in ../manifest.env).
#
# - The JDK is found in this order: JAVA_HOME, then the java on PATH, then, on macOS only, the
#   lookup of the system (/usr/libexec/java_home). The first JDK that meets the pin is used.
# - No JDK that meets the pin, and no mvn, are "could not run": exit 3 with the reason.
#
# Each case builds a copy of the sample repository (../sample/repo). The test never calls a
# script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest. The first build can download the dependencies.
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

# fake_jdk <dir> <version> — a JDK home whose java reports <version> and runs nothing.
fake_jdk() {
  mkdir -p "$1/bin"
  cat > "$1/bin/java" <<EOF
#!/bin/sh
echo 'openjdk version "$2"' >&2
echo '    java.home = $1' >&2
echo '    java.version = $2' >&2
EOF
  chmod +x "$1/bin/java"
}
fake_jdk "$tmp/jdk-old" 17.0.1

# path_without <tool> <dir> — fills <dir> with a link to each command on PATH except <tool>, and
# prints a PATH of that one folder.
path_without() {
  local dir entry
  mkdir -p "$2"
  local IFS=:
  for dir in $PATH; do
    [ -d "$dir" ] || continue
    for entry in "$dir"/*; do
      [ -x "$entry" ] && [ ! -d "$entry" ] || continue
      [ -e "$2/${entry##*/}" ] || ln -s "$entry" "$2/${entry##*/}"
    done
  done
  rm -f "$2/$1"
  printf '%s\n' "$2"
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
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want exit %s with %s; got %s\n%s\n\n' "$name" "$want" "$*" "$got" "$out"
  fi
}

# --- The JDK ----------------------------------------------------------------------------------

run PATH="$PATH"
expect "the sample builds" 0 "build: passed"
# "JDK <version> (<where>): <home>" names the JDK that the build used.
jdk_home="$(printf '%s\n' "$out" | sed -n 's/^JDK [^ ]* ([^)]*): //p' | head -n 1)"
if [ -z "$jdk_home" ] || [ ! -x "$jdk_home/bin/java" ]; then
  echo "FAIL the output names the JDK home that the build used: got '$jdk_home'"
  printf '%d passed, %d failed\n' "$pass" "$((fail + 1))"
  exit 1
fi

ln -s "$jdk_home" "$tmp/jdk-link"
run JAVA_HOME="$tmp/jdk-link"
expect "JAVA_HOME comes first" 0 "(JAVA_HOME): $tmp/jdk-link" "build: passed"

mkdir -p "$tmp/path-jdk"
ln -s "$jdk_home/bin/java" "$tmp/path-jdk/java"
run JAVA_HOME="$tmp/jdk-old" PATH="$tmp/path-jdk:$PATH"
expect "a JAVA_HOME that misses the pin is skipped, and the java on PATH is next" 0 \
  "17.0.1" "$tmp/jdk-old" "(PATH): " "build: passed"

run JAVA_HOME="$tmp/jdk-old" PATH="$tmp/jdk-old/bin:$PATH"
pin="$(sed -n 's/^TOOLCHAIN=.*jdk:\([^ ]*\).*/\1/p' "$stack_dir/manifest.env")"
# java_home falls back to another JDK when none meets -v: check the version that it gives.
sys_home=""
[ "$(uname -s)" != Darwin ] || sys_home="$(/usr/libexec/java_home -v "$pin" 2>/dev/null)"
if [ -n "$sys_home" ] && "$sys_home/bin/java" -version 2>&1 | grep -qE "version \"$pin[.\"]"; then
  expect "on macOS the lookup of the system comes last" 0 "(the macOS system lookup): " \
    "build: passed"
else
  expect "no JDK on JAVA_HOME or PATH that meets the pin is could not run" 3 \
    "JAVA_HOME" "PATH" "17.0.1" "jdk:$pin" "build: could not run"
fi

# A copy of the Stack whose manifest pins a JDK that no system has.
mkdir -p "$tmp/stacks"
cp -R "$stack_dir" "$tmp/stacks/$stack"
sed 's/jdk:[^ ]*/jdk:99/' "$stack_dir/manifest.env" > "$tmp/stacks/$stack/manifest.env"
run MS_KIT_STACKS_DIR="$tmp/stacks"
expect "a JDK that does not meet the pin of the manifest is could not run" 3 "jdk:99" \
  "build: could not run"

# --- Maven ------------------------------------------------------------------------------------

run PATH="$(path_without mvn "$tmp/no-mvn")"
expect "no mvn on PATH is could not run" 3 "mvn" "build: could not run"

# --- The build --------------------------------------------------------------------------------

printf 'class Broken {' > "$tmp/repo/items-container/src/main/java/Broken.java"
run PATH="$PATH"
expect "a compile error is a failure" 1 "Broken.java" "build: failed"
rm "$tmp/repo/items-container/src/main/java/Broken.java"

rm "$tmp/repo/pom.xml"
run PATH="$PATH"
expect "a repository with no pom.xml is could not run" 3 "pom.xml" "build: could not run"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
