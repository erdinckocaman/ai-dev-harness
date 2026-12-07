#!/usr/bin/env bash
# The conformance test of the Stack contract (CONTRACT.md, "The conformance test").
#
# It finds each Stack by its folder in stacks/ and names no Stack. For each Stack it checks the
# manifest, then makes a copy of the sample repository of the Stack in a temp folder, with a git
# history and an origin, and a project folder for it. It then runs each operation through its
# neutral entry point in kit/scripts/, never a script in a Stack folder, and asserts the exit
# status and the output. One operation is one block in run_operations.
#
# Usage: bash stacks/test-conformance.sh
# Needs git and the toolchain of each Stack (TOOLCHAIN in its manifest). The first build of a
# sample can download its dependencies.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
kit="$(cd "$here/../kit/scripts" && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
mkdir -p "$MS_KIT_PROJECTS_DIR"
# The Stack folders of the harness, never a test folder of the caller.
unset MS_KIT_STACKS_DIR

# The contract version of the harness core.
core_version="$(bash -c '. "$1" && printf "%s" "$MS_KIT_CONTRACT_VERSION"' _ "$kit/lib/service-env.sh")"
# The keys of a manifest, each one mandatory, and the optional operations.
manifest_keys="CONTRACT_VERSION OPTIONAL_OPERATIONS SERVICE_ENV_KEYS TOOLCHAIN"
optional_operations="start stop"
# The form of the total line of test.
total_re='^test: (passed|failed): tests [0-9]+, failures [0-9]+, errors [0-9]+, skipped [0-9]+$'

# --- Assertions -------------------------------------------------------------------------------

out="" got=0

# ok <case> / not_ok <case> <reason> — records one result.
ok() { pass=$((pass + 1)); }
not_ok() {
  fail=$((fail + 1))
  printf 'FAIL %s: %s\n\n' "$1" "$2"
}

# entry <entry point> <project> <args...> — runs kit/scripts/<entry point> for the project (a copy
# of the sample of a Stack, see sample_copy); the output in $out, the exit status in $got.
entry() {
  local script="$1" project="$2"
  shift 2
  out="$("$kit/$script" --project "$project" "$@" 2>&1)"; got=$?
}

# expect <case> <exit> <text>... — the last run exited <exit> and its output holds each text.
expect() {
  local name="$1" want="$2" text missing=""
  shift 2
  for text in "$@"; do
    printf '%s\n' "$out" | grep -qF -- "$text" || missing="$missing \"$text\""
  done
  if [ "$got" -eq "$want" ] && [ -z "$missing" ]; then
    ok "$name"
  else
    not_ok "$name" "want exit $want$([ -n "$missing" ] && printf ' with%s' "$missing"); got exit $got
$out"
  fi
}

# expect_total <case> — the last line of the output of the last run is the total line of test
# (CONTRACT.md, "test"), and it shows one test or more.
expect_total() {
  local last tests
  last="$(printf '%s\n' "$out" | tail -n 1)"
  if ! printf '%s\n' "$last" | grep -qE "$total_re"; then
    not_ok "$1" "want the total line as the last line; got '$last'"
    return
  fi
  tests="$(printf '%s\n' "$last" | sed 's/^test: [a-z]*: tests \([0-9]*\),.*/\1/')"
  if [ "$tests" -ge 1 ]; then
    ok "$1"
  else
    not_ok "$1" "want one test or more; got '$last'"
  fi
}

# expect_rule_line <case> <rule ID> — a line of the output of the last run starts with the rule
# ID and two spaces: a finding of check (CONTRACT.md, "check").
expect_rule_line() {
  if printf '%s\n' "$out" | awk -v start="$2  " 'index($0, start) == 1 { found = 1 } END { exit !found }'; then
    ok "$1"
  else
    not_ok "$1" "want a line that starts with '$2  '
$out"
  fi
}

# expect_last <case> <line> — the last line of the output of the last run is <line>.
expect_last() {
  local last
  last="$(printf '%s\n' "$out" | tail -n 1)"
  if [ "$last" = "$2" ]; then
    ok "$1"
  else
    not_ok "$1" "want the last line '$2'; got '$last'"
  fi
}

# --- The manifest -----------------------------------------------------------------------------

# manifest_value <file> <key> — prints the trimmed value of the last KEY= line; parsed, never
# sourced.
manifest_value() {
  awk -v want="$2" '
    /^[[:space:]]*(#|$)/ { next }
    {
      line = $0; sub(/\r$/, "", line)
      key = line; sub(/=.*/, "", key); gsub(/[[:space:]]/, "", key)
      if (key != want) next
      value = line; sub(/^[^=]*=/, "", value)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      found = value
    }
    END { printf "%s", found }
  ' "$1"
}

# check_manifest <stack> — the four keys and no other; the optional operations match the scripts
# that exist; the contract version is the version of the core.
check_manifest() {
  local stack="$1" file="$here/$1/manifest.env" key keys listed op
  if [ ! -f "$file" ]; then
    not_ok "$stack: the manifest exists" "no $file"
    return
  fi
  keys="$(sed -n 's/^[[:space:]]*\([A-Za-z0-9_]*\)[[:space:]]*=.*/\1/p' "$file" | sort -u | tr '\n' ' ')"
  for key in $manifest_keys; do
    case " $keys " in
      *" $key "*) ok "$stack: the manifest has $key" ;;
      *) not_ok "$stack: the manifest has $key" "no $key line in $file" ;;
    esac
  done
  for key in $keys; do
    case " $manifest_keys " in
      *" $key "*) ;;
      *) not_ok "$stack: the manifest has only the four keys" "unknown key $key in $file" ;;
    esac
  done

  listed=" $(manifest_value "$file" OPTIONAL_OPERATIONS) "
  for op in $optional_operations; do
    case "$listed" in
      *" $op "*)
        if [ -x "$here/$stack/scripts/$op.sh" ]; then
          ok "$stack: the listed operation $op has its script"
        else
          not_ok "$stack: the listed operation $op has its script" \
            "OPTIONAL_OPERATIONS lists $op, but scripts/$op.sh is missing or not executable"
        fi
        ;;
      *)
        if [ -e "$here/$stack/scripts/$op.sh" ]; then
          not_ok "$stack: a script of an optional operation is listed" \
            "scripts/$op.sh exists, but OPTIONAL_OPERATIONS does not list $op"
        else
          ok "$stack: the unlisted operation $op has no script"
        fi
        ;;
    esac
  done

  if [ "$(manifest_value "$file" CONTRACT_VERSION)" = "$core_version" ]; then
    ok "$stack: the contract version is the version of the core"
  else
    not_ok "$stack: the contract version is the version of the core" \
      "CONTRACT_VERSION=$(manifest_value "$file" CONTRACT_VERSION), the core is $core_version"
  fi
}

# --- The sample repository --------------------------------------------------------------------

# git_as_test <args...> — git with a fixed author and no hook or signature of the caller.
git_as_test() {
  git -c user.name=conformance -c user.email=conformance@example.com -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null "$@"
}

# sample_value <stack> <key> — prints the value of the key in sample/conformance.env of the Stack:
# a value of the sample that the conformance test cannot know (CONTRACT.md, "The sample
# repository"). Prints nothing when the file or the key is missing.
sample_value() {
  local file="$here/$1/sample/conformance.env"
  [ -f "$file" ] || return 0
  manifest_value "$file" "$2"
}

# sample_copy <stack> [<project>] — copies sample/repo of the Stack into the temp folder
# <project>/repo, commits it, pushes it to a bare origin, and writes the project folder
# projects/<project>/ with the sample service.env of the Stack and the common values of the copy.
# The project is the Stack name when it is not given. Returns 1 when the Stack has no sample.
sample_copy() {
  local stack="$1" project="${2:-$1}" sample="$here/$1/sample"
  local repo="$tmp/$project/repo" origin="$tmp/$project/origin.git"
  if [ ! -d "$sample/repo" ] || [ ! -f "$sample/service.env" ]; then
    not_ok "$stack: the sample repository exists" "no $sample/repo or no $sample/service.env"
    return 1
  fi
  mkdir -p "$tmp/$project" "$MS_KIT_PROJECTS_DIR/$project"
  cp -R "$sample/repo" "$repo"
  git_as_test init -q -b main "$repo" \
    && git_as_test -C "$repo" add -A \
    && git_as_test -C "$repo" commit -q -m "chore: add the sample service" \
    && git_as_test init -q --bare "$origin" \
    && git_as_test -C "$repo" remote add origin "$origin" \
    && git_as_test -C "$repo" push -q origin main \
    || { not_ok "$project: the copy of the sample repository" "git failed"; return 1; }
  {
    grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$sample/service.env"
    printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$repo"
  } > "$MS_KIT_PROJECTS_DIR/$project/service.env"
  ok "$project: the copy of the sample repository"
}

# --- The operations ---------------------------------------------------------------------------

# run_operations <stack> — one block for each operation, through its neutral entry point.
run_operations() {
  local stack="$1"

  # check, before build: its precondition does not hold
  entry check.sh "$stack"
  expect "$stack: check.sh before build.sh exits 3 and names build.sh" 3 "build.sh" \
    "check: could not run"

  # build
  entry build.sh "$stack"
  expect "$stack: build.sh exits 0 for the sample repository" 0
  expect_last "$stack: build.sh ends with its result line" "build: passed"

  # test
  local selector
  entry test.sh "$stack"
  expect "$stack: test.sh exits 0 for the sample repository" 0
  expect_total "$stack: the total line of test.sh shows one test or more"
  selector="$(sample_value "$stack" TEST_SELECTOR)"
  if [ -z "$selector" ]; then
    not_ok "$stack: the sample supplies a test selector" \
      "no TEST_SELECTOR in $here/$stack/sample/conformance.env"
  else
    entry test.sh "$stack" "$selector"
    expect "$stack: test.sh with the sample selector exits 0" 0
    expect_total "$stack: the total line of test.sh with the sample selector shows one test or more"
  fi

  # check
  entry check.sh "$stack"
  expect "$stack: check.sh exits 0 for the sample repository" 0
  expect_last "$stack: check.sh ends with its result line" "check: passed"
  check_violation "$stack"

  # version, last: it edits the copy
  version_operation "$stack"
}

# read_version <stack> — runs set-version.sh with no argument; sets read_now to the version of
# its line "current version: <X.Y.Z>", or to nothing when the read does not exit 0.
read_version() {
  entry set-version.sh "$1"
  read_now=""
  [ "$got" -ne 0 ] \
    || read_now="$(printf '%s\n' "$out" | sed -n 's/^current version: \([0123456789]*\.[0123456789]*\.[0123456789]*\)$/\1/p' | head -n 1)"
}

# version_operation <stack> — version reads, sets and bumps the version of the sample, and a
# second read gives the new value each time.
version_operation() {
  local stack="$1" current major target
  read_version "$stack"
  current="$read_now"
  if [ -z "$current" ]; then
    not_ok "$stack: set-version.sh reads the version of the sample" \
      "want a line 'current version: <MAJOR.MINOR.PATCH>'; got exit $got
$out"
    return
  fi
  ok "$stack: set-version.sh reads the version of the sample"

  major="${current%%.*}"
  target="$((major + 1)).2.3"
  entry set-version.sh "$stack" "$target"
  expect "$stack: set-version.sh $target exits 0" 0
  expect_last "$stack: set-version.sh $target ends with its result line" "version: passed"
  expect_read "$stack: a second read gives the set version" "$stack" "$target"

  entry set-version.sh "$stack" bump
  expect "$stack: set-version.sh bump exits 0" 0
  expect_read "$stack: a read after bump gives the next patch version" "$stack" "$((major + 1)).2.4"

  entry set-version.sh "$stack" bump minor
  expect "$stack: set-version.sh bump minor exits 0" 0
  expect_read "$stack: a read after bump minor gives the next minor version" "$stack" "$((major + 1)).3.0"
}

# expect_read <case> <stack> <version> — a read through set-version.sh gives the version.
expect_read() {
  read_version "$2"
  if [ "$read_now" = "$3" ]; then
    ok "$1"
  else
    not_ok "$1" "want $3; got '$read_now' (exit $got)
$out"
  fi
}

# check_violation <stack> — check reports the seeded violation of the sample: a second copy of
# the sample, with the files of sample/violation/ copied over it, builds, and check.sh exits 1
# with a finding of CHECK_RULE of the sample.
check_violation() {
  local stack="$1" rule project="$1-violation"
  rule="$(sample_value "$stack" CHECK_RULE)"
  if [ -z "$rule" ] || [ ! -d "$here/$stack/sample/violation" ]; then
    not_ok "$stack: the sample supplies a seeded violation" \
      "no CHECK_RULE in $here/$stack/sample/conformance.env, or no $here/$stack/sample/violation/"
    return
  fi
  sample_copy "$stack" "$project" || return
  cp -R "$here/$stack/sample/violation/." "$tmp/$project/repo/"
  entry build.sh "$project"
  expect "$stack: build.sh exits 0 for the sample with its seeded violation" 0
  entry check.sh "$project"
  expect "$stack: check.sh exits 1 for the seeded violation" 1
  expect_rule_line "$stack: check.sh reports the seeded violation with a line that starts with $rule" \
    "$rule"
}

# --- Each Stack -------------------------------------------------------------------------------

stacks=0
for dir in "$here"/*/; do
  [ -d "$dir" ] || continue
  stack="$(basename "$dir")"
  stacks=$((stacks + 1))
  echo "== $stack"
  check_manifest "$stack"
  sample_copy "$stack" || continue
  run_operations "$stack"
done
if [ "$stacks" -eq 0 ]; then
  not_ok "the conformance test finds a Stack" "no Stack folder in $here"
fi

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
