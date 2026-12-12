#!/usr/bin/env bash
# The conformance test of the Stack contract (CONTRACT.md, "The conformance test").
#
# It finds each Stack by its folder in stacks/ and names no Stack. For each Stack it checks the
# manifest, then makes a copy of the sample repository of the Stack in a temp folder, with a git
# history and an origin, and a project folder for it. It then runs each operation through its
# neutral entry point in kit/scripts/, never a script in a Stack folder, and asserts the exit
# status and the output. One operation is one block in run_operations. The entry point of
# detect is the script of the new-project skill: the test runs it with --dry-run, so it writes
# nothing. For a Stack with the optional pair start and stop, it starts the sample with
# run-local.sh, asks the probe itself (one HTTP GET), and stops it; its exit stops a sample that
# still runs.
#
# Usage: bash stacks/test-conformance.sh
# Needs git and the toolchain of each Stack (TOOLCHAIN in its manifest). The first build of a
# sample can download its dependencies.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
kit="$(cd "$here/../kit/scripts" && pwd -P)"
# The entry point of detect.
new_project="$(cd "$here/../.agents/skills/new-project/scripts" && pwd -P)/new-project.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
# The projects whose Service start started; the exit stops each one that still runs.
started=""
stop_started() {
  local project
  for project in $started; do
    "$kit/run-local.sh" --project "$project" --stop > /dev/null 2>&1
  done
}
trap 'stop_started; rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
mkdir -p "$MS_KIT_PROJECTS_DIR" "$tmp/temp"
# The logs of the operations are under the temp folder: keep them in the test folder.
export TMPDIR="$tmp/temp"
# The Stack folders of the harness, never a test folder of the caller.
unset MS_KIT_STACKS_DIR
# The environment of the person who runs the test changes no result: no override of the source
# checkout (kit/scripts/README.md, "The source repository").
unset HARNESS_SOURCE_REPO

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

# check_document <stack> <file> <what> — the Stack has the document, and it is not empty.
check_document() {
  local file="$here/$1/$2"
  if [ -s "$file" ]; then
    ok "$1: $3 exists"
  else
    not_ok "$1: $3 exists" "no $file, or it is empty"
  fi
}

# check_documents <stack> — the Stack has its README.md, which the neutral documents point to,
# and its codebase map notes, which the neutral procedure kit/regenerating-codebase.md reads.
check_documents() {
  check_document "$1" README.md "the README of the Stack"
  check_document "$1" CODEBASE-NOTES.md "the codebase map notes"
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

  # detect, first: on the fresh copy of the sample
  detect_operation "$stack"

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

  # start and stop, after build: start relies on the build output
  start_stop "$stack"

  # version, last: it edits the copy
  version_operation "$stack"
}

# answer_of <report> — the answer of detect in a dry-run report of new-project.sh: the
# service.env values and the findings, without the common values that new-project finds itself
# (SOURCE_REPO, the path; DEFAULT_BRANCH, from origin/HEAD) and without its finding on
# DEFAULT_BRANCH.
answer_of() {
  printf '%s\n' "$1" | sed -n '/^service.env values:$/,/^files in /p' \
    | grep -vE '^(  SOURCE_REPO=|  DEFAULT_BRANCH=|  - `DEFAULT_BRANCH`|files in )'
}

# detect_operation <stack> — detect accepts the copy of the sample and gives a value line for
# each Stack key (SERVICE_ENV_KEYS of the manifest), and writes no file in it; it gives the same
# answer for the same files in a folder below the top folder of a git repository; detect refuses
# an empty repository with exit 1. Each run is a dry run of new-project.sh with --stack.
detect_operation() {
  local stack="$1" key repo="$tmp/$1/repo" empty="$tmp/$1-empty" mono="$tmp/$1-mono" answer
  out="$(bash "$new_project" --dry-run --stack "$stack" "$repo" 2>&1)"; got=$?
  expect "$stack: detect accepts the sample repository" 0 "stack: $stack (given with --stack)" \
    "  $stack: accepts"
  for key in $(manifest_value "$here/$stack/manifest.env" SERVICE_ENV_KEYS); do
    if printf '%s\n' "$out" | grep -q "^  $key="; then
      ok "$stack: detect gives a value line for $key"
    else
      not_ok "$stack: detect gives a value line for $key" "no service.env line '$key=' in the report
$out"
    fi
  done
  if [ -z "$(git -C "$repo" status --porcelain --ignored 2>&1)" ]; then
    ok "$stack: detect writes no file in the repository"
  else
    not_ok "$stack: detect writes no file in the repository" "$(git -C "$repo" status --porcelain --ignored 2>&1)"
  fi

  # The same files in a folder below the top folder of a repository of more than one service.
  answer="$(answer_of "$out")"
  mkdir -p "$mono"
  cp -R "$repo" "$mono/service"
  rm -rf "$mono/service/.git"
  printf 'a repository of more than one service\n' > "$mono/README.md"
  git_as_test init -q -b main "$mono" \
    && git_as_test -C "$mono" add -A \
    && git_as_test -C "$mono" commit -q -m "chore: add the service in a folder" \
    || not_ok "$stack: the repository with the sample in a folder" "git failed"
  out="$(bash "$new_project" --dry-run --stack "$stack" "$mono/service" 2>&1)"; got=$?
  expect "$stack: detect accepts the sample in a folder below the top folder" 0 "  $stack: accepts"
  if [ -n "$answer" ] && [ "$(answer_of "$out")" = "$answer" ]; then
    ok "$stack: detect gives the same answer for the sample in a folder below the top folder"
  else
    not_ok "$stack: detect gives the same answer for the sample in a folder below the top folder" \
      "at the top folder:
$answer
in a folder:
$(answer_of "$out")"
  fi

  mkdir -p "$empty"
  git_as_test init -q "$empty"
  out="$(bash "$new_project" --dry-run --stack "$stack" "$empty" 2>&1)"; got=$?
  expect "$stack: detect refuses an empty repository with exit 1" 1 "  $stack: refuses: "
}

# http_status <url> — prints the status line of one HTTP GET on a local URL
# (http://127.0.0.1:<port><path>); nothing when no process answers.
http_status() {
  local rest="${1#http://127.0.0.1:}" port path line
  port="${rest%%/*}"
  path="/${rest#*/}"
  line="$( (exec 3<>"/dev/tcp/127.0.0.1/$port" || exit 1
    printf 'GET %s HTTP/1.0\r\nHost: 127.0.0.1:%s\r\nConnection: close\r\n\r\n' "$path" "$port" >&3
    IFS= read -r -t 5 line <&3 && printf '%s' "$line") 2>/dev/null)"
  printf '%s\n' "${line%$'\r'}"
}

# start_stop <stack> — for a Stack with the optional pair: start exits 0, the probe answers, stop
# exits 0, and the port is free. For a Stack with no pair: run-local.sh exits 2 and says that
# the Stack has no start.
start_stop() {
  local stack="$1" probe url want status port
  case " $(manifest_value "$here/$stack/manifest.env" OPTIONAL_OPERATIONS) " in
    *" start "*) ;;
    *)
      entry run-local.sh "$stack"
      expect "$stack: run-local.sh for a Stack with no start exits 2" 2 \
        "the Stack '$stack' has no start"
      return
      ;;
  esac

  started="$started $stack"
  entry run-local.sh "$stack"
  expect "$stack: run-local.sh starts the sample and exits 0" 0 "log: "
  expect_last "$stack: run-local.sh ends with its result line" "start: passed"
  # "probe: <url> <200|any>": the probe that answered (kit/scripts/lib/service-run.sh).
  probe="$(printf '%s\n' "$out" | sed -n 's/^probe: //p' | tail -n 1)"
  url="${probe% *}"
  want="${probe##* }"
  status="$(http_status "$url")"
  case "$want:$status" in
    200:"HTTP/"*" 200"|200:"HTTP/"*" 200 "*|any:HTTP/*) ok "$stack: the probe of the started sample answers" ;;
    *) not_ok "$stack: the probe of the started sample answers" "probe '$probe'; GET gives '$status'" ;;
  esac

  entry run-local.sh "$stack" --stop
  expect "$stack: run-local.sh --stop exits 0" 0
  expect_last "$stack: run-local.sh --stop ends with its result line" "stop: passed"
  port="${url#http://127.0.0.1:}"
  port="${port%%/*}"
  if [ -n "$port" ] && ! (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    ok "$stack: the port $port is free after stop"
  else
    not_ok "$stack: the port is free after stop" "a process accepts a connection on port '$port'"
  fi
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
  check_documents "$stack"
  sample_copy "$stack" || continue
  run_operations "$stack"
done
if [ "$stacks" -eq 0 ]; then
  not_ok "the conformance test finds a Stack" "no Stack folder in $here"
fi

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
