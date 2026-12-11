#!/usr/bin/env bash
# test-standards-gate.sh -- tests for hooks/standards-gate.sh.
#
# Builds a throwaway harness in a temp directory: a copy of the gate and of the
# service.env library, a fixture common tree (standards/), fixture Stacks
# (stacks/<stack>/ with a route file and guidelines), and projects/*/service.env
# files that register temp source repositories and name their Stack. Then it feeds
# the gate hook payloads, the same JSON the agent tool sends, and checks the exit
# status and the block message. Read sets go to a temp TMPDIR, so the developer's
# own sessions are never touched.
#
# The test names no real Stack and reads no real guideline: the fixture Stacks are
# stack-one, stack-two and no-routes. The routes of a real Stack are tested in the
# tests/ folder of that Stack.
#
# The test unsets HARNESS_SOURCE_REPO at its start, and sets it only for the cases of the
# override of the source checkout (section 18).
#
# Usage: bash hooks/test-standards-gate.sh     (runs on the macOS /bin/bash 3.2 and on Linux)

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL_ROOT="$(cd "$HERE/.." && pwd)"

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
export TMPDIR="$SANDBOX/tmp"
mkdir -p "$TMPDIR"
export HOME="$SANDBOX/home"
mkdir -p "$HOME"
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR
# The environment of the person who runs the test changes no result.
unset HARNESS_SOURCE_REPO

# fixture_file <path> <text>: writes one line of text to a new file.
fixture_file() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" > "$1"
}

# make_harness <dir>: a harness copy with the gate, the service.env library, a fixture
# common tree and the fixture Stacks, no projects/.
#   stack-one  a '*' row for its own GUIDELINES.md, a code route, a production route, and
#              two test routes (one to the common tree, one to its own folder).
#   stack-two  no '*' row, a code route, and two test routes.
#   no-routes  guidelines, but no route file.
make_harness() {
  local h="$1"
  mkdir -p "$h/hooks" "$h/kit/scripts/lib"
  cp "$REAL_ROOT/hooks/standards-gate.sh" "$h/hooks/"
  cp "$REAL_ROOT/kit/scripts/lib/service-env.sh" "$h/kit/scripts/lib/"
  fixture_file "$h/standards/GUIDELINES.md" '# Fixture routing table'
  fixture_file "$h/standards/guidelines/core.md" '# Fixture core'
  fixture_file "$h/standards/guidelines/shared-tests.md" '# Fixture shared tests'
  fixture_file "$h/standards/guidelines/docs.md" '# Fixture docs'
  cat > "$h/standards/gate-routes.txt" <<'ROUTES'
# Fixture common routes.
*  | standards/GUIDELINES.md       | the routing table: every edit starts here
*  | standards/guidelines/core.md  | every task starts here: the fixture core rules
ROUTES
  fixture_file "$h/stacks/stack-one/GUIDELINES.md" '# Fixture routing table of stack-one'
  fixture_file "$h/stacks/stack-one/guidelines/one-code.md" '# Fixture one code'
  fixture_file "$h/stacks/stack-one/guidelines/one-layers.md" '# Fixture one layers'
  fixture_file "$h/stacks/stack-one/guidelines/one-tests.md" '# Fixture one tests'
  cat > "$h/stacks/stack-one/gate-routes.txt" <<'ROUTES'
# Fixture routes of stack-one.
*                 | stacks/stack-one/GUIDELINES.md            | the routing table of stack-one
*.one             | stacks/stack-one/guidelines/one-code.md   | you are editing a .one file: the code rules of stack-one
*/src/main/*.one  | stacks/stack-one/guidelines/one-layers.md | you are editing production code: the layers of stack-one
*/tests/*         | standards/guidelines/shared-tests.md      | you are editing a test: the shared test rules
*/tests/*         | stacks/stack-one/guidelines/one-tests.md  | you are editing a test: the test rules of stack-one
ROUTES
  fixture_file "$h/stacks/stack-two/guidelines/two-code.md" '# Fixture two code'
  fixture_file "$h/stacks/stack-two/guidelines/two-tests.md" '# Fixture two tests'
  cat > "$h/stacks/stack-two/gate-routes.txt" <<'ROUTES'
# Fixture routes of stack-two.
*.two      | stacks/stack-two/guidelines/two-code.md   | you are editing a .two file: the code rules of stack-two
*/tests/*  | standards/guidelines/shared-tests.md      | you are editing a test: the shared test rules
*/tests/*  | stacks/stack-two/guidelines/two-tests.md  | you are editing a test: the test rules of stack-two
ROUTES
  fixture_file "$h/stacks/no-routes/guidelines/none.md" '# Fixture guideline of a Stack with no route file'
}

H="$SANDBOX/harness"
make_harness "$H"
ALPHA="$SANDBOX/src/alpha-service"       # stack-one, registered by an absolute path
BETA="$HOME/code/beta-service"           # stack-one, registered by a ~/ path
GAMMA="$SANDBOX/src/gamma-service"       # stack-two, registered by a path relative to its project folder
DELTA="$SANDBOX/src/delta-service"       # stack-one, registered by a spaced line, after an older value
DELTA_OLD="$SANDBOX/src/delta-old"
SHARED="$SANDBOX/src/shared-service"     # two Services: stack-one and stack-two
OUTSIDE="$SANDBOX/src/unregistered-service"
NOSTACK="$SANDBOX/src/nostack-service"   # the fail-closed cases of STACK, one repository each
EMPTYSTACK="$SANDBOX/src/emptystack-service"
UNKNOWN="$SANDBOX/src/unknown-service"
PATHSTACK="$SANDBOX/src/pathstack-service"
UPPER="$SANDBOX/src/upper-service"
NOROUTES="$SANDBOX/src/noroutes-service"
HALF="$SANDBOX/src/half-service"         # two Services: one valid, one with no STACK
mkdir -p "$ALPHA" "$BETA" "$GAMMA" "$DELTA" "$DELTA_OLD" "$SHARED" "$OUTSIDE" "$NOSTACK" \
  "$EMPTYSTACK" "$UNKNOWN" "$PATHSTACK" "$UPPER" "$NOROUTES" "$HALF"

# project <name> <service.env text>
project() {
  mkdir -p "$H/projects/$1"
  printf '%b' "$2" > "$H/projects/$1/service.env"
}
project alpha "# alpha\nSTACK=stack-one\nSOURCE_REPO=$ALPHA\nSERVICE_NAME=alpha\n"
project beta 'SOURCE_REPO=~/code/beta-service/\nSTACK=stack-one\n'
project gamma 'STACK=stack-two\nSOURCE_REPO=../../../src/gamma-service\n'
project delta "SOURCE_REPO=$DELTA_OLD\n  SOURCE_REPO =  $DELTA  \r\n  STACK = stack-one \r\n"
project no-repo '# no source repository yet\nSTACK=stack-one\nSERVICE_NAME=draft\nNOT_A_KEY_LINE\n'
mkdir -p "$H/projects/no-env"
project shared-one "STACK=stack-one\nSOURCE_REPO=$SHARED\n"
project shared-two "STACK=stack-two\nSOURCE_REPO=$SHARED\n"
project nostack "SOURCE_REPO=$NOSTACK\n"
project emptystack "SOURCE_REPO=$EMPTYSTACK\nSTACK=\n"
project unknown "SOURCE_REPO=$UNKNOWN\nSTACK=missing-stack\n"
project pathstack "SOURCE_REPO=$PATHSTACK\nSTACK=../stacks/stack-one\n"
project upper "SOURCE_REPO=$UPPER\nSTACK=Stack-One\n"
project noroutes "SOURCE_REPO=$NOROUTES\nSTACK=no-routes\n"
project half-good "SOURCE_REPO=$HALF\nSTACK=stack-one\n"
project half-bad "SOURCE_REPO=$HALF\n"

GATE="$H/hooks/standards-gate.sh"

pass=0
fail=0

report() {
  if [ "$1" = "ok" ]; then
    pass=$((pass + 1))
    printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

# Runs the gate. Sets last_code and last_stderr (globals: a $(...) subshell
# would lose the stderr capture).
# The gate runs from GATE_PWD, the working directory of the agent session.
GATE_PWD="$SANDBOX"
last_code=0
last_stderr=""
run_gate() {
  local gate="$1" mode="$2" payload="$3" err="$SANDBOX/stderr.out"
  last_code=0
  (cd "$GATE_PWD" && printf '%s' "$payload" | /bin/bash "$gate" "$mode" 2>"$err" >/dev/null) || last_code=$?
  last_stderr="$(cat "$err")"
}

run_pre() { run_gate "$GATE" pre "$1"; }

edit_payload() {
  local session="$1" field="$2" path="$3"
  printf '{"session_id":"%s","hook_event_name":"PreToolUse","tool_name":"Edit","tool_input":{"%s":"%s","old_string":"a","new_string":"b"}}' \
    "$session" "$field" "$path"
}

# A Read of a guideline by its absolute path, as the agent tool reports it. The
# guideline is a path from the harness root.
record_read() {
  local session="$1" guideline="$2"
  run_gate "$GATE" post "$(printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":"%s/%s"},"tool_response":{"type":"text"}}' \
    "$session" "$H" "$H" "$guideline")"
}

# A Bash command, with an optional cwd (empty: no cwd field).
record_bash() {
  local session="$1" cwd="$2" command="$3" cwd_field=""
  [ -z "$cwd" ] || cwd_field="$(printf '"cwd":"%s",' "$cwd")"
  run_gate "$GATE" post "$(printf '{"session_id":"%s",%s"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"%s"},"tool_response":{"stdout":""}}' \
    "$session" "$cwd_field" "$command")"
}

BASE="standards/GUIDELINES.md standards/guidelines/core.md"
ONE_BASE="stacks/stack-one/GUIDELINES.md"
ONE_CODE="stacks/stack-one/guidelines/one-code.md"
ONE_LAYERS="stacks/stack-one/guidelines/one-layers.md"
ONE_TESTS="stacks/stack-one/guidelines/one-tests.md"
TWO_CODE="stacks/stack-two/guidelines/two-code.md"
TWO_TESTS="stacks/stack-two/guidelines/two-tests.md"
SHARED_TESTS="standards/guidelines/shared-tests.md"
ALL_GUIDELINES="$BASE $SHARED_TESTS standards/guidelines/docs.md $ONE_BASE $ONE_CODE $ONE_LAYERS $ONE_TESTS
$TWO_CODE $TWO_TESTS stacks/no-routes/guidelines/none.md"

record_all() {
  local g
  for g in $ALL_GUIDELINES; do record_read "$1" "$g"; done
}

assert_blocked() {
  if [ "$last_code" = "2" ]; then report ok "$1"; else report fail "$1" "expected exit 2, got $last_code (stderr: $last_stderr)"; fi
}

assert_allowed() {
  if [ "$last_code" = "0" ]; then report ok "$1"; else report fail "$1" "expected exit 0, got $last_code (stderr: $last_stderr)"; fi
}

assert_mentions() {
  if printf '%s' "$last_stderr" | grep -qF -- "$2"; then report ok "$1"; else report fail "$1" "block message does not name '$2' (stderr: $last_stderr)"; fi
}

assert_not_mentions() {
  if printf '%s' "$last_stderr" | grep -qF -- "$2"; then report fail "$1" "block message names '$2'"; else report ok "$1"; fi
}

# check_kind <label> <session> <path> <required guidelines, space separated>
# A cold edit is blocked and names exactly the required set; reading all but
# the last one still blocks; reading the last one allows the edit.
check_kind() {
  local label="$1" session="$2" path="$3" required="$4" g last=""
  run_pre "$(edit_payload "$session" file_path "$path")"
  assert_blocked "$label: cold edit is blocked"
  for g in $ALL_GUIDELINES; do
    case " $(echo $required) " in
      *" $g "*) assert_mentions "$label: names $g" "$H/$g" ;;
      *) assert_not_mentions "$label: does not demand $g" "$H/$g" ;;
    esac
  done
  for g in $required; do last="$g"; done
  for g in $required; do
    [ "$g" = "$last" ] || record_read "$session" "$g"
  done
  run_pre "$(edit_payload "$session" file_path "$path")"
  assert_blocked "$label: still blocked while $last is unread"
  assert_mentions "$label: names the last unread guideline" "$H/$last"
  record_read "$session" "$last"
  run_pre "$(edit_payload "$session" file_path "$path")"
  assert_allowed "$label: allowed once the routed set is read"
}

# 1. Two Services with two Stacks in one harness: each edit requires the common set
#    plus the set of its own Stack, and never the set of the other Stack.
check_kind "stack-one production code" k1 "$ALPHA/core/src/main/pkg/Order.one" \
  "$BASE $ONE_BASE $ONE_CODE $ONE_LAYERS"
check_kind "stack-one test" k2 "$ALPHA/tests/pkg/OrderTest.one" \
  "$BASE $ONE_BASE $ONE_CODE $SHARED_TESTS $ONE_TESTS"
check_kind "stack-one other file" k3 "$ALPHA/README.md" "$BASE $ONE_BASE"
check_kind "stack-one: a file of the other Stack's kind" k4 "$ALPHA/src/main/Order.two" "$BASE $ONE_BASE"
check_kind "stack-two code" k5 "$GAMMA/src/main/Order.two" "$BASE $TWO_CODE"
check_kind "stack-two test" k6 "$GAMMA/tests/OrderTest.two" "$BASE $TWO_CODE $SHARED_TESTS $TWO_TESTS"
check_kind "stack-two: a file of the other Stack's kind" k7 "$GAMMA/src/main/Order.one" "$BASE"
check_kind "stack-two other file" k8 "$GAMMA/README.md" "$BASE"

# 2. Two Services with one source repository: the routes of the Stack of each Service apply.
check_kind "one repository, two Stacks: .one file" k9 "$SHARED/src/main/Order.one" \
  "$BASE $ONE_BASE $ONE_CODE $ONE_LAYERS"
check_kind "one repository, two Stacks: .two file" k10 "$SHARED/src/main/Order.two" \
  "$BASE $ONE_BASE $TWO_CODE"
check_kind "one repository, two Stacks: test" k11 "$SHARED/tests/OrderTest.one" \
  "$BASE $ONE_BASE $ONE_CODE $SHARED_TESTS $ONE_TESTS $TWO_TESTS"

# 3. The block message quotes the reason from the route file of the common tree and of the Stack.
run_pre "$(edit_payload r1 file_path "$ALPHA/src/main/A.one")"
assert_mentions "block message: quotes a common route reason" "every task starts here: the fixture core rules"
assert_mentions "block message: quotes a Stack route reason" "the layers of stack-one"
assert_mentions "block message: names the edited file" "$ALPHA/src/main/A.one"
assert_mentions "block message: names the project" "project 'alpha'"

# 4. Reading the base set alone unlocks nothing beyond the base set.
record_read b1 standards/GUIDELINES.md
record_read b1 standards/guidelines/core.md
run_pre "$(edit_payload b1 file_path "$ALPHA/tests/ATest.one")"
assert_blocked "base set alone: test edit still blocked"
assert_not_mentions "base set alone: GUIDELINES.md no longer missing" "$H/standards/GUIDELINES.md"

# 5. Every registered repository is guarded: ~/ and project-relative SOURCE_REPO,
#    a trailing slash, and the physical form of a path behind a symlink.
run_pre "$(edit_payload g1 file_path "$BETA/src/main/B.one")"
assert_blocked "second repo (~/ path): edit is blocked"
assert_mentions "second repo: names its Stack route" "$H/$ONE_LAYERS"
run_pre "$(edit_payload g2 file_path "$GAMMA/build.file")"
assert_blocked "third repo (project-relative path): edit is blocked"
PHYSICAL_ALPHA="$(cd "$ALPHA" && pwd -P)/README.md"
ln -s "$ALPHA" "$SANDBOX/alpha-link"
run_pre "$(edit_payload g3 file_path "$SANDBOX/alpha-link/README.md")"
assert_blocked "symlinked path into a repo: edit is blocked"
run_pre "$(edit_payload g4 file_path "$PHYSICAL_ALPHA")"
assert_blocked "physical path of a repo: edit is blocked"
run_pre "$(edit_payload g5 file_path "$SANDBOX/src/other/../alpha-service/README.md")"
assert_blocked "path with ..: normalized before the check"
#    service.env is read by kit/scripts/lib/service-env.sh: key and value trimmed, the last
#    SOURCE_REPO line wins.
run_pre "$(edit_payload g6 file_path "$DELTA/build.file")"
assert_blocked "spaced SOURCE_REPO and STACK lines: edit is blocked"
assert_mentions "spaced STACK line: its Stack routes apply" "$H/$ONE_BASE"
run_pre "$(edit_payload g7 file_path "$DELTA_OLD/build.file")"
assert_allowed "an earlier SOURCE_REPO line of the same file: not guarded"

# 6. Edits outside every registered repository are never blocked.
run_pre "$(edit_payload o1 file_path "$OUTSIDE/src/main/C.one")"
assert_allowed "unregistered repo: allowed with no reads"
run_pre "$(edit_payload o2 file_path "$H/projects/alpha/AGENTS.md")"
assert_allowed "harness file: allowed with no reads"
run_pre "$(edit_payload o3 file_path "$SANDBOX/src/alpha-service-old/A.one")"
assert_allowed "sibling with the repo name as a prefix: allowed"
run_pre "$(edit_payload o4 file_path "$H/stacks/stack-one/guidelines/one-code.md")"
assert_allowed "a guideline of a Stack folder: allowed"

# 7. The other target fields: notebook_path (NotebookEdit) and path (Copilot CLI),
#    and a relative path resolved against the payload's cwd.
run_pre "$(edit_payload f1 notebook_path "$ALPHA/notebooks/load.ipynb")"
assert_blocked "notebook_path field: blocked"
assert_mentions "notebook_path field: names the notebook" "$ALPHA/notebooks/load.ipynb"
run_pre "$(edit_payload f2 path "$ALPHA/src/main/A.one")"
assert_blocked "path field: blocked"
run_pre "$(printf '{"session_id":"f3","cwd":"%s","tool_input":{"file_path":"src/main/A.one"}}' "$ALPHA")"
assert_blocked "relative path with cwd in a repo: blocked"

# 8. Session reset: a new session id needs fresh reads.
for g in $BASE $ONE_BASE $ONE_CODE $ONE_LAYERS; do
  record_read s1 "$g"
done
run_pre "$(edit_payload s1 file_path "$ALPHA/src/main/A.one")"
assert_allowed "session reset: first session is allowed"
run_pre "$(edit_payload s2 file_path "$ALPHA/src/main/A.one")"
assert_blocked "session reset: a new session is blocked"

# 9. Fail closed: a payload the gate cannot parse but that names a registered
#    repository requires the base set ('*' rows) of the common tree and of the Stack;
#    one that names none is let through.
run_pre "this is not json, but it names $BETA/src/main/B.one"
assert_blocked "unparsed payload naming a repo: blocked"
assert_mentions "unparsed payload: names GUIDELINES.md" "$H/standards/GUIDELINES.md"
assert_mentions "unparsed payload: names core.md" "$H/standards/guidelines/core.md"
assert_mentions "unparsed payload: names the base row of the Stack" "$H/$ONE_BASE"
assert_not_mentions "unparsed payload: no path route applies" "one-code.md"
run_pre "$(printf '{"session_id":"u2","tool_input":{"content":"see %s/x.one"}}' "$ALPHA")"
assert_blocked "payload with no target field but a repo path: blocked"
run_pre "this is not json and names nothing the gate guards"
assert_allowed "unparsed payload naming no repo: allowed"

# 10. Fail closed on STACK: a Service with no valid STACK, or a Stack with no route file,
#     blocks each edit in its source repository, also when every guideline is read. The
#     message names the project folder and the key.
record_all v1
check_stack_block() {
  local label="$1" repo="$2" project="$3" fragment="$4"
  run_pre "$(edit_payload v1 file_path "$repo/src/main/A.one")"
  assert_blocked "$label: blocked with every guideline read"
  assert_mentions "$label: names the project folder" "$H/projects/$project"
  assert_mentions "$label: names the key" "STACK"
  assert_mentions "$label: says why" "$fragment"
  run_pre "$(edit_payload v1 file_path "$repo/README.md")"
  assert_blocked "$label: any file of the repository is blocked"
}
check_stack_block "no STACK line" "$NOSTACK" nostack "no value for STACK"
check_stack_block "an empty STACK value" "$EMPTYSTACK" emptystack "no value for STACK"
check_stack_block "a STACK with no Stack folder" "$UNKNOWN" unknown "STACK=missing-stack names no Stack folder"
assert_mentions "a STACK with no Stack folder: lists the Stack folders" "stack-one"
check_stack_block "a STACK that is a path" "$PATHSTACK" pathstack "names no Stack folder"
check_stack_block "a STACK in another case" "$UPPER" upper "STACK=Stack-One names no Stack folder"
check_stack_block "a Stack with no route file" "$NOROUTES" noroutes "$H/stacks/no-routes/gate-routes.txt"
check_stack_block "one repository, one of two Services with no STACK" "$HALF" half-bad "no value for STACK"
#    A route file that the gate cannot use: a row it would skip, or a file it cannot read.
cp "$H/stacks/stack-one/gate-routes.txt" "$SANDBOX/stack-one-routes"
printf '%s\n' '*.one | stacks/stack-one/guidelines/one-code.md' >> "$H/stacks/stack-one/gate-routes.txt"
check_stack_block "a Stack route file with a row of two fields" "$ALPHA" alpha "stacks/stack-one/gate-routes.txt:7"
printf '%s\n' '*.one | stacks/stack-one/guidelines/one-code.md |  ' > "$H/stacks/stack-one/gate-routes.txt"
check_stack_block "a Stack route file with an empty reason" "$ALPHA" alpha "stacks/stack-one/gate-routes.txt:1"
cp "$SANDBOX/stack-one-routes" "$H/stacks/stack-one/gate-routes.txt"
chmod 000 "$H/stacks/stack-one/gate-routes.txt"
if [ -r "$H/stacks/stack-one/gate-routes.txt" ]; then
  echo "skip a Stack route file that cannot be read: this user reads any file (root)"
else
  check_stack_block "a Stack route file that cannot be read" "$ALPHA" alpha "cannot be read"
fi
chmod 644 "$H/stacks/stack-one/gate-routes.txt"
run_pre "this is not json, but it names $NOSTACK/src/main/A.one"
assert_blocked "unparsed payload naming a repository with no STACK: blocked"
assert_mentions "unparsed payload with no STACK: names the project folder" "$H/projects/nostack"
run_pre "$(edit_payload v2 file_path "$OUTSIDE/README.md")"
assert_allowed "no valid STACK elsewhere: an edit outside every repository is allowed"
#    The gate reads its own stacks/ and projects/: the variables of the kit tests do not move them.
mkdir -p "$SANDBOX/other-stacks/stack-one"
export MS_KIT_STACKS_DIR="$SANDBOX/other-stacks" MS_KIT_PROJECTS_DIR="$SANDBOX/other-projects"
run_pre "$(edit_payload v3 file_path "$ALPHA/src/main/A.one")"
unset MS_KIT_STACKS_DIR MS_KIT_PROJECTS_DIR
assert_blocked "MS_KIT_STACKS_DIR and MS_KIT_PROJECTS_DIR set: still guarded"
assert_mentions "MS_KIT_STACKS_DIR set: the routes of the harness Stack apply" "$H/$ONE_LAYERS"

# 11. How a read is recognized.
#    A relative path counts when it resolves, against the payload's cwd, to a
#    guideline of the common tree or of a Stack folder of this harness. Other
#    folders never count.
record_bash p1 "$H" "cat standards/GUIDELINES.md ./standards/guidelines/core.md"
record_bash p1 "$H/stacks/stack-one" "sed -n 1,80p GUIDELINES.md guidelines/one-code.md"
record_bash p1 "$H/projects/alpha" "cat ../../stacks/stack-one/guidelines/one-layers.md"
run_pre "$(edit_payload p1 file_path "$ALPHA/src/main/A.one")"
assert_allowed "relative reads that resolve into the common tree and a Stack folder: recorded"
record_bash p2 "$SANDBOX" "cat standards/GUIDELINES.md"
record_bash p2 "" "cat standards/guidelines/core.md"
record_bash p2 "$H" "cat guidelines/one-code.md GUIDELINES.md"
record_bash p2 "$H" "cat /elsewhere/stacks/stack-one/guidelines/one-layers.md"
record_bash p2 "$H/stacks" "cat stack-one/sub/guidelines/one-layers.md"
run_pre "$(edit_payload p2 file_path "$ALPHA/src/main/A.one")"
assert_blocked "relative reads outside the harness, look-alikes: not recorded"
assert_mentions "not recorded: GUIDELINES.md still missing" "$H/standards/GUIDELINES.md"
assert_mentions "not recorded: core.md still missing" "$H/standards/guidelines/core.md"
assert_mentions "not recorded: the Stack GUIDELINES.md still missing" "$H/$ONE_BASE"
assert_mentions "not recorded: one-code.md still missing" "$H/$ONE_CODE"
assert_mentions "not recorded: one-layers.md still missing" "$H/$ONE_LAYERS"
#    A read of a Stack guideline counts only for that guideline: the same name in the
#    other Stack is another file.
record_bash p8 "$H" "cat stacks/stack-two/guidelines/one-code.md stacks/stack-two/GUIDELINES.md"
run_pre "$(edit_payload p8 file_path "$ALPHA/src/main/A.one")"
assert_mentions "the same name in another Stack folder: not a read of this one" "$H/$ONE_CODE"
assert_mentions "GUIDELINES.md of another Stack folder: not a read of this one" "$H/$ONE_BASE"
#    With no cwd in the payload, the gate's own working directory applies.
GATE_PWD="$H"
record_bash p5 "" "cat standards/GUIDELINES.md stacks/stack-one/GUIDELINES.md"
GATE_PWD="$SANDBOX"
run_pre "$(edit_payload p5 file_path "$ALPHA/README.md")"
assert_not_mentions "no cwd field: resolved against the gate's working directory" "$H/standards/GUIDELINES.md"
assert_not_mentions "no cwd field: a Stack guideline resolved too" "$H/$ONE_BASE"
#    A ~/ path to the harness counts.
mkdir -p "$HOME/work"
ln -s "$H" "$HOME/work/harness"
record_bash p3 "" "cat ~/work/harness/standards/GUIDELINES.md ~/work/harness/stacks/stack-one/GUIDELINES.md"
run_pre "$(edit_payload p3 file_path "$ALPHA/README.md")"
assert_not_mentions "~/ path through a link to the harness: recorded" "$H/standards/GUIDELINES.md"
assert_not_mentions "~/ path through a link to a Stack folder: recorded" "$H/$ONE_BASE"
#    A glob is expanded against the harness; each guideline it matches counts.
record_bash p6 "$H" "cat standards/GUIDELINES.md 'standards/guidelines/core*.md' stacks/stack-one/guidelines/one-c*"
run_pre "$(edit_payload p6 file_path "$ALPHA/src/main/A.one")"
assert_blocked "glob read: a guideline the glob does not match is still missing"
assert_not_mentions "glob read: a matched Stack guideline is recorded" "$H/$ONE_CODE"
assert_not_mentions "glob read: a quoted glob is expanded" "$H/standards/guidelines/core.md"
assert_mentions "glob read: one-layers.md still missing" "$H/$ONE_LAYERS"
record_bash p6 "$H" "head -n 5 stacks/*/GUIDELINES.md stacks/*/guidelines/*.md"
run_pre "$(edit_payload p6 file_path "$ALPHA/src/main/A.one")"
assert_allowed "glob read: stacks/*/guidelines/*.md records every Stack guideline"
record_bash p7 "$H" "cat $SANDBOX/src/*/stacks/*/guidelines/*.md /elsewhere/standards/guidelines/*.md"
run_pre "$(edit_payload p7 file_path "$ALPHA/README.md")"
assert_mentions "glob outside the harness: not recorded" "$H/standards/guidelines/core.md"
#    What a tool returns is not a read: a routing table names guidelines, so its text
#    must not unlock the files it names.
run_gate "$GATE" post "$(printf '{"session_id":"p4","cwd":"%s/standards","tool_name":"Read","tool_input":{"file_path":"%s/standards/GUIDELINES.md"},"tool_response":{"file":{"content":"guidelines/core.md %s/stacks/stack-one/guidelines/one-code.md"}}}' "$H" "$H" "$H")"
run_pre "$(edit_payload p4 file_path "$ALPHA/src/main/A.one")"
assert_blocked "tool response text: not recorded"
assert_not_mentions "tool response: the file read itself is recorded" "$H/standards/GUIDELINES.md"
assert_mentions "tool response: a guideline it names is still missing" "$H/$ONE_CODE"
#    A post payload the gate cannot parse records nothing and never fails.
run_gate "$GATE" post "not json $H/standards/GUIDELINES.md"
assert_allowed "unparsed post payload: exit 0"

# 12. The routes are data: a new row in a route file is enforced with no change to the gate.
printf '%s\n' '*/docs/*.md | standards/guidelines/docs.md | you are editing service docs: the fixture row' >> "$H/stacks/stack-two/gate-routes.txt"
record_all d1
record_bash d1 "$H" "true"
run_pre "$(edit_payload d1 file_path "$ALPHA/docs/api.md")"
assert_allowed "new route row of stack-two: not applied to a Service of stack-one"
run_pre "$(edit_payload d2 file_path "$GAMMA/docs/api.md")"
assert_blocked "new route row of the Stack: enforced"
assert_mentions "new route row: names its guideline" "$H/standards/guidelines/docs.md"
assert_mentions "new route row: quotes its reason" "you are editing service docs: the fixture row"
record_read d2 standards/GUIDELINES.md
record_read d2 standards/guidelines/core.md
record_read d2 standards/guidelines/docs.md
run_pre "$(edit_payload d2 file_path "$GAMMA/docs/api.md")"
assert_allowed "new route row: allowed once its guideline is read"

# 13. No common route file: a guarded edit is blocked, an unguarded one is not.
mv "$H/standards/gate-routes.txt" "$H/standards/gate-routes.off"
record_all m1
run_pre "$(edit_payload m1 file_path "$ALPHA/README.md")"
assert_blocked "missing route file: guarded edit blocked"
assert_mentions "missing route file: says so" "standards/gate-routes.txt"
run_pre "$(edit_payload m1 file_path "$OUTSIDE/README.md")"
assert_allowed "missing route file: unguarded edit allowed"
mv "$H/standards/gate-routes.off" "$H/standards/gate-routes.txt"
cp "$H/standards/gate-routes.txt" "$SANDBOX/common-routes"
printf '%s\n' '*.one | standards/guidelines/core.md | a | b' >> "$H/standards/gate-routes.txt"
run_pre "$(edit_payload m1 file_path "$ALPHA/README.md")"
assert_blocked "common route file with a row of four fields: guarded edit blocked"
assert_mentions "common route file with a bad row: names the file and the line" "standards/gate-routes.txt:4"
run_pre "$(edit_payload m1 file_path "$OUTSIDE/README.md")"
assert_allowed "common route file with a bad row: unguarded edit allowed"
cp "$SANDBOX/common-routes" "$H/standards/gate-routes.txt"
chmod 000 "$H/standards/gate-routes.txt"
if [ -r "$H/standards/gate-routes.txt" ]; then
  echo "skip a common route file that cannot be read: this user reads any file (root)"
else
  run_pre "$(edit_payload m1 file_path "$ALPHA/README.md")"
  assert_blocked "common route file that cannot be read: guarded edit blocked"
  assert_mentions "common route file that cannot be read: says so" "cannot be read"
fi
chmod 644 "$H/standards/gate-routes.txt"

# 14. A harness with no projects/ folder guards nothing and does not crash.
H2="$SANDBOX/bare-harness"
make_harness "$H2"
run_gate "$H2/hooks/standards-gate.sh" pre "$(edit_payload n1 file_path "$ALPHA/README.md")"
assert_allowed "no projects/ folder: edit allowed"
if [ -z "$last_stderr" ]; then report ok "no projects/ folder: no error output"; else report fail "no projects/ folder: no error output" "$last_stderr"; fi

# 15. Without the service.env library the gate cannot read SOURCE_REPO. It blocks an edit
#     whose payload names the folder of any SOURCE_REPO value, and lets every other edit pass.
H3="$SANDBOX/no-lib-harness"
make_harness "$H3"
rm "$H3/kit/scripts/lib/service-env.sh"
cp -R "$H/projects" "$H3/projects"
run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l1 file_path "$ALPHA/README.md")"
assert_blocked "no service.env library: a guarded edit is blocked"
assert_mentions "no service.env library: says so" "kit/scripts/lib/service-env.sh"
run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l2 file_path "$BETA/src/A.one")"
assert_blocked "no service.env library: an edit in a ~/ repository is blocked"
run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l3 file_path "$OUTSIDE/README.md")"
assert_allowed "no service.env library: an edit outside every repository is allowed"
run_gate "$H3/hooks/standards-gate.sh" post "$(printf '{"session_id":"l4","tool_input":{"file_path":"%s/standards/GUIDELINES.md"}}' "$H3")"
assert_allowed "no service.env library: a post call still exits 0"

# 16. A missing or unknown mode is a usage error, not a pass.
run_gate "$GATE" "" "{}"
if [ "$last_code" != "0" ] && [ "$last_code" != "2" ]; then report ok "no mode: usage error"; else report fail "no mode: usage error" "got exit $last_code"; fi

# 17. The route files of this repository pass their own check.
if bash "$REAL_ROOT/standards/check-routes.sh" "$REAL_ROOT" >/dev/null; then
  report ok "the route files of this repository pass check-routes.sh"
else
  report fail "the route files of this repository pass check-routes.sh" "run bash standards/check-routes.sh"
fi

# 18. The override of the source checkout: HARNESS_SOURCE_REPO=<project>:<path> names one more
#     guarded path of the named project. RUN is the checkout of a run at another path: it is no
#     SOURCE_REPO.
RUN="$SANDBOX/runs/run-17"
mkdir -p "$RUN"

# with_override <value> <command...>: runs the command with HARNESS_SOURCE_REPO set to the value.
with_override() {
  local value="$1"
  shift
  export HARNESS_SOURCE_REPO="$value"
  "$@"
  unset HARNESS_SOURCE_REPO
}

#    A value of the wrong form blocks each edit of the session: also an edit outside each
#    repository, and an edit with every guideline read. The message names the variable and the form.
record_all w0
check_wrong_form() {
  local label="$1" value="$2"
  with_override "$value" run_pre "$(edit_payload w0 file_path "$OUTSIDE/README.md")"
  assert_blocked "wrong form, $label: an edit outside each repository is blocked"
  assert_mentions "wrong form, $label: names the variable" "HARNESS_SOURCE_REPO"
  assert_mentions "wrong form, $label: names the form" "<project>:<path>"
  with_override "$value" run_pre "$(edit_payload w0 file_path "$H/projects/alpha/AGENTS.md")"
  assert_blocked "wrong form, $label: an edit of a harness file is blocked"
  with_override "$value" run_pre "$(edit_payload w0 file_path "$ALPHA/README.md")"
  assert_blocked "wrong form, $label: an edit in a repository is blocked with every guideline read"
  with_override "$value" run_pre "this is not json and names nothing the gate guards"
  assert_blocked "wrong form, $label: an unparsed payload is blocked"
}
check_wrong_form "no colon" "gamma"
check_wrong_form "no project" ":$RUN"
check_wrong_form "no path" "gamma:"
check_wrong_form "a project with a /" "a/b:$RUN"
check_wrong_form "a project with a leading dot" ".hidden:$RUN"
check_wrong_form "a path that is not absolute" "gamma:runs/run-17"
with_override "gamma" run_gate "$GATE" post "$(printf '{"session_id":"w1","tool_input":{"file_path":"%s/standards/GUIDELINES.md"}}' "$H")"
assert_allowed "wrong form: a post call still exits 0"

#    An edit in the checkout of the override is blocked until the session has read the routed
#    guidelines, and then passes. The routes are the common routes plus the routes of the Stack
#    of the named project: never a guideline of another Stack.
with_override "alpha:$RUN" check_kind "override for a stack-one project: code" h1 \
  "$RUN/src/main/pkg/Order.one" "$BASE $ONE_BASE $ONE_CODE $ONE_LAYERS"
with_override "alpha:$RUN" check_kind "override for a stack-one project: a file of the other Stack's kind" h2 \
  "$RUN/src/main/Order.two" "$BASE $ONE_BASE"
with_override "gamma:$RUN" check_kind "override for a stack-two project: code" h3 \
  "$RUN/src/main/Order.two" "$BASE $TWO_CODE"
with_override "gamma:$RUN" check_kind "override for a stack-two project: test" h4 \
  "$RUN/tests/OrderTest.two" "$BASE $TWO_CODE $SHARED_TESTS $TWO_TESTS"
with_override "gamma:$RUN" check_kind "override for a stack-two project: a file of the other Stack's kind" h5 \
  "$RUN/src/main/Order.one" "$BASE"

#    The override adds, and never replaces: the SOURCE_REPO of the named project stays guarded,
#    and a Service that the override does not name is guarded as before.
with_override "gamma:$RUN" check_kind "override set: the SOURCE_REPO of the named project" h6 \
  "$GAMMA/src/main/Order.two" "$BASE $TWO_CODE"
with_override "gamma:$RUN" check_kind "override set: a Service that the override does not name" h7 \
  "$ALPHA/core/src/main/pkg/Order.one" "$BASE $ONE_BASE $ONE_CODE $ONE_LAYERS"
with_override "gamma:$RUN" run_pre "$(edit_payload h8 file_path "$OUTSIDE/README.md")"
assert_allowed "override set: an edit outside each guarded path is allowed"

#    A symlink to the path of the override, and the physical path, both match.
ln -s "$RUN" "$SANDBOX/run-link"
PHYSICAL_RUN="$(cd "$RUN" && pwd -P)"
with_override "gamma:$SANDBOX/run-link" run_pre "$(edit_payload h9 file_path "$SANDBOX/run-link/src/main/A.two")"
assert_blocked "override through a symlink: an edit through the symlink is blocked"
with_override "gamma:$SANDBOX/run-link" run_pre "$(edit_payload h9 file_path "$PHYSICAL_RUN/src/main/A.two")"
assert_blocked "override through a symlink: an edit of the physical path is blocked"
assert_mentions "override through a symlink: the routes of the named project apply" "$H/$TWO_CODE"
with_override "gamma:$PHYSICAL_RUN" run_pre "$(edit_payload h9 file_path "$SANDBOX/run-link/src/main/A.two")"
assert_blocked "override of the physical path: an edit through a symlink is blocked"
with_override "gamma:$PHYSICAL_RUN" run_pre "$(edit_payload h9 file_path "$RUN/src/main/A.two")"
assert_blocked "override of the physical path: an edit of the path as the test wrote it is blocked"

#    A payload with no target path that the gate can read, whose raw text names the path of the
#    override: the base set of the common routes and of the Stack of the named project applies.
with_override "alpha:$RUN" run_pre "this is not json, but it names $RUN/src/main/A.one"
assert_blocked "unparsed payload that names the path of the override: blocked"
assert_mentions "unparsed payload, override: names core.md" "$H/standards/guidelines/core.md"
assert_mentions "unparsed payload, override: names the base row of the Stack of the named project" "$H/$ONE_BASE"
assert_not_mentions "unparsed payload, override: no path route applies" "one-code.md"
assert_mentions "unparsed payload, override: names the variable" "HARNESS_SOURCE_REPO"

#    The path of the override is also the SOURCE_REPO of another Service: the routes of both
#    Services apply, as for two Services with one source repository.
with_override "gamma:$ALPHA" check_kind "override at the SOURCE_REPO of another Service: test" h11 \
  "$ALPHA/tests/OrderTest.one" "$BASE $ONE_BASE $ONE_CODE $SHARED_TESTS $ONE_TESTS $TWO_TESTS"
with_override "gamma:$ALPHA" run_pre "$(edit_payload h12 file_path "$ALPHA/README.md")"
assert_mentions "override at the SOURCE_REPO of another Service: names both projects" "the projects 'alpha', 'gamma'"

#    A path of the override that is not a folder is guarded as written.
with_override "gamma:$SANDBOX/runs/not-yet" run_pre "$(edit_payload h13 file_path "$SANDBOX/runs/not-yet/src/A.two")"
assert_blocked "override path that is not a folder: an edit in it is blocked"
assert_mentions "override path that is not a folder: the routes of the named project apply" "$H/$TWO_CODE"
with_override "gamma:$SANDBOX/runs/not-yet" run_pre "$(edit_payload h13 file_path "$SANDBOX/runs/not-yet-2/A.two")"
assert_allowed "override path that is not a folder: a sibling with its name as a prefix is allowed"

#    An empty variable is the same as no variable: the gate works as today.
run_pre "$(edit_payload h14 file_path "$ALPHA/src/main/A.one")"
unset_code="$last_code"
unset_stderr="$last_stderr"
with_override "" run_pre "$(edit_payload h14 file_path "$ALPHA/src/main/A.one")"
if [ "$last_code" = "$unset_code" ] && [ "$last_stderr" = "$unset_stderr" ]; then
  report ok "empty variable: the same exit and message as no variable"
else
  report fail "empty variable: the same exit and message as no variable" "exit $last_code, not $unset_code (stderr: $last_stderr)"
fi
with_override "" run_pre "$(edit_payload h14 file_path "$OUTSIDE/README.md")"
assert_allowed "empty variable: an edit outside each repository is allowed"

#    A trailing / of the path of the override changes nothing.
with_override "gamma:$SANDBOX/runs/not-yet/" run_pre "$(edit_payload h13 file_path "$SANDBOX/runs/not-yet/src/A.two")"
assert_blocked "override path that is not a folder, with a trailing /: an edit in it is blocked"
with_override "gamma:$RUN/" run_pre "$(edit_payload h13 file_path "$RUN/src/A.two")"
assert_blocked "override path with a trailing /: an edit in it is blocked"

#    The block message for an edit in the path of the override names the project of the override.
with_override "gamma:$RUN" run_pre "$(edit_payload h15 file_path "$RUN/src/main/A.two")"
assert_mentions "block message, override: names the project" "project 'gamma'"
assert_mentions "block message, override: names the variable" "HARNESS_SOURCE_REPO"
with_override "gamma:$RUN" run_pre "$(edit_payload h15 file_path "$GAMMA/src/main/A.two")"
assert_blocked "block message, the SOURCE_REPO of the named project: blocked"
assert_not_mentions "block message, the SOURCE_REPO of the named project: does not name the variable" \
  "HARNESS_SOURCE_REPO"

#    A project with no folder, or with no service.env, in this harness: each edit in the path of
#    the override is blocked, also with every guideline read, and the message names the project.
#    An edit outside the path passes.
check_missing_project() {
  local label="$1" project="$2" fragment="$3"
  with_override "$project:$RUN" run_pre "$(edit_payload w0 file_path "$RUN/src/main/A.one")"
  assert_blocked "$label: an edit in the path of the override is blocked with every guideline read"
  assert_mentions "$label: names the project" "'$project'"
  assert_mentions "$label: names the variable" "HARNESS_SOURCE_REPO"
  assert_mentions "$label: says why" "$fragment"
  with_override "$project:$RUN" run_pre "this is not json, but it names $RUN/src/main/A.one"
  assert_blocked "$label: an unparsed payload that names the path is blocked"
  with_override "$project:$RUN" run_pre "$(edit_payload w0 file_path "$OUTSIDE/README.md")"
  assert_allowed "$label: an edit outside the path is allowed"
  with_override "$project:$RUN" run_pre "$(edit_payload w0 file_path "$ALPHA/README.md")"
  assert_allowed "$label: an edit in another repository, with its guidelines read, is allowed"
}
check_missing_project "a project with no folder" ghost "this project folder does not exist"
check_missing_project "a project with no service.env" no-env "this project folder has no service.env"

#    A project with no valid STACK: each edit in its guarded paths is blocked, as today for a
#    Service, and the path of the override is one of them.
with_override "nostack:$RUN" check_stack_block "override for a project with no STACK" "$RUN" nostack \
  "no value for STACK"
with_override "unknown:$RUN" check_stack_block "override for a project with a STACK of no Stack folder" \
  "$RUN" unknown "STACK=missing-stack names no Stack folder"
with_override "nostack:$RUN" run_pre "$(edit_payload v1 file_path "$NOSTACK/README.md")"
assert_blocked "override for a project with no STACK: its SOURCE_REPO stays blocked"

#    Without the service.env library, the crude block also covers the last folder of the path of
#    the override: an edit that names that folder is blocked.
run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l5 file_path "$RUN/src/A.one")"
assert_allowed "no service.env library, no override: an edit in the path of a run is allowed"
with_override "gamma:$RUN" run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l5 file_path "$RUN/src/A.one")"
assert_blocked "no service.env library: an edit that names the last folder of the override is blocked"
assert_mentions "no service.env library, override: names the variable" "HARNESS_SOURCE_REPO"
assert_mentions "no service.env library, override: names the folder" "'run-17'"
assert_mentions "no service.env library, override: says why" "kit/scripts/lib/service-env.sh"
with_override "gamma:$RUN/" run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l5 file_path "$RUN/src/A.one")"
assert_blocked "no service.env library: a trailing / of the override changes nothing"
with_override "gamma:$RUN" run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l5 file_path "$OUTSIDE/README.md")"
assert_allowed "no service.env library, override: an edit outside each repository is allowed"
with_override "gamma:$RUN" run_gate "$H3/hooks/standards-gate.sh" pre "$(edit_payload l5 file_path "$ALPHA/README.md")"
assert_blocked "no service.env library, override: an edit in a SOURCE_REPO stays blocked"

#    A service.env library with no parse of the override is broken: the crude block applies.
H4="$SANDBOX/old-lib-harness"
make_harness "$H4"
printf '%s\n' 'unset -f source_override_parse' >> "$H4/kit/scripts/lib/service-env.sh"
with_override "gamma:$RUN" run_gate "$H4/hooks/standards-gate.sh" pre "$(edit_payload l6 file_path "$RUN/src/A.one")"
assert_blocked "a service.env library with no parse of the override: the crude block applies"
assert_mentions "a service.env library with no parse of the override: says why" "kit/scripts/lib/service-env.sh"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
