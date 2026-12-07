#!/usr/bin/env bash
# Tests for the version operation of this Stack at the neutral entry point
# kit/scripts/set-version.sh: exit status, output and the files after the run. They cover what the
# conformance test cannot know: each pom.xml of the reactor, the version of the Spring Boot
# parent, the appVersion of a Helm chart and its drift, the files below target/, the mode of an
# edited file, and the repositories that do not fit.
#
# Each case runs on a fresh copy of the sample repository (../sample/repo). The test never calls
# a script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs no JDK and no Maven: version only edits files.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
set_version="$(cd "$stack_dir/../../kit/scripts" && pwd -P)/set-version.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
unset MS_KIT_STACKS_DIR
mkdir -p "$MS_KIT_PROJECTS_DIR/sample"

repo="$tmp/repo"
root_pom="$repo/pom.xml"
child_pom="$repo/items-container/pom.xml"
chart="$repo/k8s/helm/items/Chart.yaml"

# service_env [<line>...] — writes the service.env of the project sample: the Stack keys of the
# sample service.env, then the lines.
service_env() {
  {
    grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
    printf 'STACK=%s\nSOURCE_REPO=%s\n' "$stack" "$repo"
    [ $# -eq 0 ] || printf '%s\n' "$@"
  } > "$MS_KIT_PROJECTS_DIR/sample/service.env"
}

# fresh — a new copy of the sample repository, and its service.env.
fresh() {
  rm -rf "$repo"
  cp -R "$stack_dir/sample/repo" "$repo"
  service_env
}

# put <file> — writes stdin to <file>, creating its folder.
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <args...> — runs set-version.sh for the sample; $out and $got.
run() {
  out="$("$set_version" --project sample "$@" 2>&1)"; got=$?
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

# expect_file <case> <file> <text> — the file holds the text.
expect_file() {
  if grep -qF -- "$3" "$2"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: %s does not hold "%s"\n%s\n\n' "$1" "$2" "$3" "$(cat "$2")"
  fi
}

# expect_no_file <case> <file> <text> — the file does not hold the text.
expect_no_file() {
  if grep -qF -- "$3" "$2"; then
    fail=$((fail + 1))
    printf 'FAIL %s: %s holds "%s"\n%s\n\n' "$1" "$2" "$3" "$(cat "$2")"
  else
    pass=$((pass + 1))
  fi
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

# --- The reactor ------------------------------------------------------------------------------

fresh
run
expect "the read gives the root version, not the version of the Spring Boot parent" 0 \
  "current version: 1.0.0"

run 1.3.0
expect "set changes the root pom and the pom of each module" 0 "updated 2 file(s):" "  pom.xml" \
  "  items-container/pom.xml"
expect_last "set ends with the result line" "version: passed"
expect_file "the root pom holds the new version" "$root_pom" "<version>1.3.0</version>"
expect_file "the parent of the module holds the new version" "$child_pom" "<version>1.3.0</version>"
expect_no_file "no pom holds the old version" "$child_pom" "<version>1.0.0</version>"
expect_file "the version of the Spring Boot parent stays" "$root_pom" "<version>4.2.0</version>"
run
expect "a second read gives the new version" 0 "current version: 1.3.0"

run 1.3.0
expect "set to the current version changes no file" 0 "version already 1.3.0 — no change"
expect_last "a set with no change ends with the result line" "version: passed"

# The dot of a version is not a wildcard: a tag that differs at a dot stays.
fresh
sed 's|<java.version>21</java.version>|&<other>1</other><version>1x0x0</version>|' "$root_pom" > "$tmp/pom" \
  && cat "$tmp/pom" > "$root_pom"
run bump
expect "bump sets the next patch version" 0 "target version: 1.0.1"
expect_file "a dot of the old version matches only a dot" "$root_pom" "<version>1x0x0</version>"

# A pom.xml below target/ is build output: it stays.
fresh
mkdir -p "$repo/items-container/target"
cp "$child_pom" "$repo/items-container/target/pom.xml"
run bump minor
expect "bump minor sets the next minor version" 0 "target version: 1.1.0" "updated 2 file(s):"
expect_file "a pom.xml below target/ stays" "$repo/items-container/target/pom.xml" "<version>1.0.0</version>"

# An edited file keeps its mode.
fresh
chmod 664 "$root_pom"
run bump major
expect "bump major sets the next major version" 0 "target version: 2.0.0"
mode="$(ls -l "$root_pom" | cut -c1-10)"
if [ "$mode" = "-rw-rw-r--" ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1)); printf 'FAIL an edited file keeps its mode: want -rw-rw-r--; got %s\n\n' "$mode"
fi

# --- The Helm chart ---------------------------------------------------------------------------

fresh
put "$chart" <<'EOF'
apiVersion: v2
name: items
version: 0.1.0
appVersion: "1.0.0"
EOF
run 1.2.0
expect "set changes the appVersion of the chart" 0 "updated 3 file(s):" "  k8s/helm/items/Chart.yaml"
expect_file "the appVersion is the new version" "$chart" 'appVersion: "1.2.0"'
expect_file "the version of the chart, its revision, stays" "$chart" "version: 0.1.0"

printf 'apiVersion: v2\nname: items\nversion: 0.1.0\n  appVersion: 0.9.0\n' > "$chart"
run 1.2.0
expect "set corrects an appVersion that drifted, when the poms hold the version" 0 \
  "updated 1 file(s):" "  k8s/helm/items/Chart.yaml"
expect_file "the drifted appVersion is the version, with its indent" "$chart" '  appVersion: "1.2.0"'

fresh
printf 'apiVersion: v2\nname: items\nversion: 0.1.0\n' | put "$chart"
run 1.2.0
expect "a chart with no appVersion is could not run" 3 "no appVersion field in k8s/helm/items/Chart.yaml"
expect_file "a chart with no appVersion changes no pom" "$root_pom" "<version>1.0.0</version>"

# --- The repositories that do not fit ---------------------------------------------------------

fresh
sed 's|<version>1.0.0</version>|<version>1.0.0-SNAPSHOT</version>|' "$root_pom" > "$tmp/pom" \
  && cat "$tmp/pom" > "$root_pom"
run bump
expect "a SNAPSHOT root version is could not run" 3 "'1.0.0-SNAPSHOT' is not strict MAJOR.MINOR.PATCH"

fresh
awk '/<artifactId>items-service<\/artifactId>/ { print "  <version>1.0.0</version>" } !/<version>1.0.0<\/version>/' \
  "$stack_dir/sample/repo/pom.xml" > "$root_pom"
run
expect "a root version above the root artifactId is not found" 3 "could not determine current version"

fresh
rm "$root_pom"
run
expect "a repository with no pom.xml is could not run" 3 "no pom.xml"
expect_last "the result line of no pom.xml" \
  "version: could not run: no pom.xml in $repo: the Stack versions a Maven reactor"

fresh
grep -v '^ROOT_ARTIFACT_ID=' "$MS_KIT_PROJECTS_DIR/sample/service.env" > "$tmp/service.env"
cp "$tmp/service.env" "$MS_KIT_PROJECTS_DIR/sample/service.env"
run
expect "no ROOT_ARTIFACT_ID is a usage error" 2 "ROOT_ARTIFACT_ID"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
