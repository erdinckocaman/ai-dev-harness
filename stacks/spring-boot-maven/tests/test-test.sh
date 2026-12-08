#!/usr/bin/env bash
# Tests for the test operation of this Stack at the neutral entry point kit/scripts/test.sh: exit
# status and output. They cover what the conformance test cannot know: the selector form of this
# Stack (<Class>[#<method>]), the tests of the Maven Failsafe plugin, the @Nested classes, the
# failures, and the toolchain.
#
# Each case runs on a copy of the sample repository (../sample/repo). Some cases add test
# classes to the copy. The test never calls a script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs the toolchain of the manifest. The first run can download the dependencies.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
test_sh="$(cd "$stack_dir/../../kit/scripts" && pwd -P)/test.sh"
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
tests_dir="$repo/items-container/src/test/java/com/example/items"
container_pom="$repo/items-container/pom.xml"

# put <file> — writes stdin to <file>, creating its folder.
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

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
# run <args...> — runs test.sh for the sample with those selectors; $out and $got.
run() {
  out="$("$test_sh" --project sample "$@" 2>&1)"; got=$?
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

# --- The sample -------------------------------------------------------------------------------

run
expect "the full suite of the sample passes" 0 "ItemServiceTest"
expect_last "the total line of the full suite" "test: passed: tests 2, failures 0, errors 0, skipped 0"

run ItemServiceTest#findReturnsTheItemOfKnownId
expect "a selector of one method runs that method" 0
expect_last "the total line of one method" "test: passed: tests 1, failures 0, errors 0, skipped 0"

run NoSuchTest
expect "a selector with no match is a failure" 1 "No test ran"
expect_last "the total line of a selector with no match" \
  "test: failed: tests 0, failures 0, errors 0, skipped 0"

run --am
expect "a selector that starts with - is a usage error" 2 "--am" "test: usage error"

run 'ItemServiceTest,OtherTest'
expect "a selector with a comma is a usage error" 2 "test: usage error"

# --- Nested classes, skipped tests and the tests of Failsafe ----------------------------------

put "$tests_dir/service/ItemNamesTest.java" <<'EOF'
package com.example.items.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Disabled;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

class ItemNamesTest {

    @Test
    void topLevelTestPasses() {
        assertThat(1).isEqualTo(1);
    }

    @Test
    @Disabled("a skipped test of the fixture")
    void skippedTest() {
    }

    @Nested
    class WhenNested {

        @Test
        void nestedMethodPasses() {
            assertThat(2).isEqualTo(2);
        }

        @Test
        void otherNestedMethodPasses() {
            assertThat(3).isEqualTo(3);
        }
    }
}
EOF
put "$tests_dir/ItemsFlowIT.java" <<'EOF'
package com.example.items;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class ItemsFlowIT {

    @Test
    void flowPasses() {
        assertThat(true).isTrue();
    }
}
EOF
# The Failsafe plugin runs *IT classes in the phase integration-test.
sed 's|<plugins>|<plugins><plugin><groupId>org.apache.maven.plugins</groupId><artifactId>maven-failsafe-plugin</artifactId></plugin>|' \
  "$container_pom" > "$tmp/pom.xml" && mv "$tmp/pom.xml" "$container_pom"

run
expect "the full suite runs the tests of Surefire and Failsafe" 0 "ItemNamesTest" "ItemsFlowIT" \
  "skipped"
expect_last "the total line holds the skipped test and the nested tests" \
  "test: passed: tests 7, failures 0, errors 0, skipped 1"

run ItemNamesTest
expect "a selector of a class runs its nested classes" 0
expect_last "the total line of a class with nested classes" \
  "test: passed: tests 4, failures 0, errors 0, skipped 1"

run ItemNamesTest#nestedMethodPasses
expect "a selector of a method in a nested class runs that method" 0
expect_last "the total line of a method in a nested class" \
  "test: passed: tests 1, failures 0, errors 0, skipped 0"

run ItemsFlowIT ItemServiceTest
expect "a selector selects a test class of Failsafe too" 0 "ItemsFlowIT"
expect_last "the total line of two selectors" "test: passed: tests 3, failures 0, errors 0, skipped 0"

# --- Failures ---------------------------------------------------------------------------------

put "$tests_dir/service/FailingTest.java" <<'EOF'
package com.example.items.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class FailingTest {

    @Test
    void failsOnPurpose() {
        assertThat(1).isEqualTo(2);
    }
}
EOF
run FailingTest ItemServiceTest
expect "a failed test is a failure" 1 "FAILED" "failsOnPurpose"
expect_last "the total line of a failed test" "test: failed: tests 3, failures 1, errors 0, skipped 0"
rm "$tests_dir/service/FailingTest.java"

printf 'class Broken {' > "$tests_dir/Broken.java"
run
expect "a compile error is a failure" 1 "Broken.java" "test: failed"
rm "$tests_dir/Broken.java"

# --- The toolchain ----------------------------------------------------------------------------

# A copy of the Stack whose manifest pins a JDK that no system has.
mkdir -p "$tmp/stacks"
cp -R "$stack_dir" "$tmp/stacks/$stack"
sed 's/jdk:[^ ]*/jdk:99/' "$stack_dir/manifest.env" > "$tmp/stacks/$stack/manifest.env"
out="$(MS_KIT_STACKS_DIR="$tmp/stacks" "$test_sh" --project sample 2>&1)"; got=$?
expect "a JDK that does not meet the pin of the manifest is could not run" 3 "jdk:99" \
  "test: could not run"

out="$(PATH="$(path_without mvn "$tmp/no-mvn")" "$test_sh" --project sample 2>&1)"; got=$?
expect "no mvn on PATH is could not run" 3 "mvn" "test: could not run"

rm "$repo/pom.xml"
run
expect "a repository with no pom.xml is could not run" 3 "pom.xml" "test: could not run"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
