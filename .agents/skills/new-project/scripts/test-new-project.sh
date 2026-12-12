#!/usr/bin/env bash
# test-new-project.sh — tests for new-project.sh, the script of the new-project skill.
#
# Builds a throwaway harness (a git repository that holds a copy of kit/ and of this skill, and
# stub Stacks) and throwaway repositories in a temp folder, runs the REAL script of the copy
# against them, and asserts its exit status, its report, the files it creates and the
# service.env values. The stub Stacks are written here: the test names no Stack of the starter.
# The discovery of each real Stack is tested by its own tests (stacks/<stack>/tests/), and its
# detect by the conformance test (stacks/test-conformance.sh). Nothing outside the temp folder
# is written. Run after any change to the script or to kit/examples/projects/sample-service/:
#
#   bash .agents/skills/new-project/scripts/test-new-project.sh
#
# Needs git and the BSD or GNU tools; runs on bash 3.2.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd -P)"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT
export HOME="$SANDBOX/home"
# The projects and Stack folders of the harness copy, never a test folder of the caller, and
# never the override of the source checkout of the caller's environment.
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR HARNESS_SOURCE_REPO
REPOS="$HOME/src"
HARNESS="$SANDBOX/harness"
PROJECTS="$HARNESS/projects"
mkdir -p "$REPOS" "$HARNESS/.agents/skills" "$HARNESS/stacks"

git_q() { git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

# --- Stub Stacks -------------------------------------------------------------------------------

# write_stack <stacks dir> <name> <SERVICE_ENV_KEYS> <body of detect.sh> [<contract version>]
#   [<OPTIONAL_OPERATIONS>]
write_stack() {
  local dir="$1/$2"
  mkdir -p "$dir/scripts"
  printf 'CONTRACT_VERSION=%s\nOPTIONAL_OPERATIONS=%s\nSERVICE_ENV_KEYS=%s\nTOOLCHAIN=\n' \
    "${5:-1}" "${6:-}" "$3" >"$dir/manifest.env"
  printf '#!/usr/bin/env bash\n%s\n' "$4" >"$dir/scripts/detect.sh"
  chmod +x "$dir/scripts/detect.sh"
}

# The Stack of the general cases, "toy": it accepts a repository with a toy.conf, takes
# SERVICE_PORT and TOY_MODE from it, and gives each finding= line of it as a finding. It has the
# optional pair start and stop, so its services get the acceptance test folder. Its version
# reads and sets the file VERSION.
write_stack "$HARNESS/stacks" toy "SERVICE_PORT TOY_MODE" '
repo="$1"
[ -f "$repo/toy.conf" ] || { echo "detect: failed: no toy.conf in the repository"; exit 1; }
printf "SERVICE_PORT=%s\n" "$(sed -n "s/^port=//p" "$repo/toy.conf")"
printf "TOY_MODE=%s\n" "$(sed -n "s/^mode=//p" "$repo/toy.conf")"
sed -n "s|^finding=|finding: |p" "$repo/toy.conf"' 1 "start stop"
cat >"$HARNESS/stacks/toy/scripts/version.sh" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  read) cat "$MS_KIT_REPO/VERSION" 2>/dev/null || { echo "version: could not run: no VERSION"; exit 3; } ;;
  set) printf '%s\n' "$2" >"$MS_KIT_REPO/VERSION"; echo "version: passed" ;;
esac
EOF
chmod +x "$HARNESS/stacks/toy/scripts/version.sh"

# The Stacks of the selection cases: alpha and beta each accept a repository with its marker
# file.
marker_detect() {
  printf '[ -f "$1/%s.marker" ] || { echo "detect: failed: no %s.marker"; exit 1; }\necho %s_KEY=%s-value' \
    "$1" "$1" "$2" "$1"
}
SELECT="$SANDBOX/stacks-select"
write_stack "$SELECT" alpha ALPHA_KEY "$(marker_detect alpha ALPHA)"
write_stack "$SELECT" beta BETA_KEY "$(marker_detect beta BETA)"

# Broken Stacks beside alpha: each one cannot answer.
BROKEN="$SANDBOX/stacks-broken"
write_stack "$BROKEN" alpha ALPHA_KEY "$(marker_detect alpha ALPHA)"
write_stack "$BROKEN" lame "LAME_KEY OTHER_KEY" 'echo LAME_KEY=x'
write_stack "$BROKEN" extra EXTRA_KEY 'printf "EXTRA_KEY=x\nSTACK=extra\n"'
write_stack "$BROKEN" crash CRASH_KEY 'echo "detect: could not run: no tool"; exit 3'
write_stack "$BROKEN" old OLD_KEY 'echo OLD_KEY=x' 99

cp -R "$ROOT/kit" "$HARNESS/kit"
cp -R "$ROOT/.agents/skills/new-project" "$HARNESS/.agents/skills/new-project"
git_q -C "$HARNESS" init -q
git_q -C "$HARNESS" add -A
git_q -C "$HARNESS" commit -q -m "harness"
HARNESS_HEAD="$(git -C "$HARNESS" rev-parse HEAD)"
NEW_PROJECT="$HARNESS/.agents/skills/new-project/scripts/new-project.sh"
EXAMPLE="$HARNESS/kit/examples/projects/sample-service"

pass=0
fail=0
report() {
  if [ "$1" = ok ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

# Runs the script from the harness root, with the Stack folder $STACKS (the stacks/ of the copy
# by default); output in $out, exit status in $rc.
STACKS="$HARNESS/stacks"
new_project() {
  out="$(cd "$HARNESS" && MS_KIT_STACKS_DIR="$STACKS" bash "$NEW_PROJECT" "$@" 2>&1)"
  rc=$?
}

expect_rc() {
  if [ "$rc" = "$1" ]; then report ok "$2"; else report fail "$2" "exit $rc, expected $1: $out"; fi
}

expect_out() {
  case "$out" in
    *"$1"*) report ok "$2" ;;
    *) report fail "$2" "output lacks '$1': $out" ;;
  esac
}

expect_no_out() {
  case "$out" in
    *"$1"*) report fail "$2" "output has '$1': $out" ;;
    *) report ok "$2" ;;
  esac
}

expect_file() {
  if [ -f "$1" ]; then report ok "$2"; else report fail "$2" "no file $1"; fi
}

expect_no_path() {
  if [ -e "$1" ]; then report fail "$2" "$1 exists"; else report ok "$2"; fi
}

# git_repo <dir> [<default branch>]: commit the tree; origin/HEAD names the branch.
git_repo() {
  git_q -C "$1" init -q
  git_q -C "$1" add -A
  git_q -C "$1" commit -q -m init
  if [ -n "${2:-}" ]; then
    git -C "$1" update-ref "refs/remotes/origin/$2" HEAD
    git -C "$1" symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$2"
  fi
}

# toy_repo <dir> <toy.conf lines> [<default branch>]: a repository of the Stack toy.
toy_repo() {
  mkdir -p "$1"
  printf '%s\n' "$2" >"$1/toy.conf"
  printf '1.4.2\n' >"$1/VERSION"
  git_repo "$1" "${3:-}"
}

snapshot() { (cd "$1" && find . -type f -exec cksum {} + | LC_ALL=C sort); }

expect_no_path "$EXAMPLE/service.env" "the neutral example project holds no service.env"

# --- A first run ------------------------------------------------------------------------------

BILLING="$REPOS/billing"
toy_repo "$BILLING" "port=8085
mode=fast
finding=The toy finding of billing." main

new_project "$BILLING"
expect_rc 0 "a run on a repository of the one Stack succeeds"
expect_out "stack: toy (the one Stack that accepts)" "the report names the Stack and why"
expect_out "  toy: accepts" "the report gives the answer of each Stack"
P="$PROJECTS/billing"
for f in AGENTS.md CLAUDE.md service.env GLOSSARY.md docs/adr/.gitkeep .scratch/.gitkeep \
  acceptance-tests/README.md acceptance-tests/environments/common.env \
  acceptance-tests/environments/local.env; do
  expect_file "$P/$f" "the run creates $f"
  expect_out "created  $f" "the report lists $f as created"
done
out="$(cat "$P/service.env")"
expect_out "STACK=toy
SOURCE_REPO=~/src/billing
DEFAULT_BRANCH=main
SERVICE_PORT=8085
TOY_MODE=fast" "service.env holds STACK, the common values and the value lines of detect"
expect_no_out "finding" "service.env holds no finding line"

out="$(cat "$P/AGENTS.md")"
expect_out "# billing — AGENTS.md" "AGENTS.md is titled with the project name"
expect_out "Source repository: \`~/src/billing\` (mainline \`main\`)" \
  "AGENTS.md names the source repository and its mainline"
expect_out "- The toy finding of billing." "Known limits records the findings of detect"
expect_no_out "None yet. Record here" "Known limits replaces the example's text when there are findings"
if cmp -s "$P/CLAUDE.md" "$EXAMPLE/CLAUDE.md"; then
  report ok "CLAUDE.md is the example's pointer file"
else
  report fail "CLAUDE.md is the example's pointer file" "$(cat "$P/CLAUDE.md")"
fi
out="$(cat "$P/GLOSSARY.md")"
expect_out "# billing" "GLOSSARY.md is titled with the project name"
expect_out "## Language" "GLOSSARY.md has the Language section of the glossary format"
expect_no_out "**Item**" "the sample service's glossary terms are left out"
out="$(cat "$P/acceptance-tests/environments/local.env")"
expect_out "baseUrl=http://localhost:8085" "local.env targets the SERVICE_PORT of detect"
out="$(cat "$P/acceptance-tests/environments/common.env" "$P/acceptance-tests/README.md")"
expect_no_out "skipItem" "the sample service's gates are left out"
expect_no_out "## Fields asserted" "the sample service's asserted fields are left out"
expect_no_path "$P/acceptance-tests/suites" "the sample service's suites are left out"
expect_no_path "$P/acceptance-tests/environments/dev.env" "the sample service's dev target is left out"
expect_no_path "$P/CODEBASE.md" "the script leaves CODEBASE.md to the codebase-map skill"
if grep -rqiE 'orders|example\.com' "$P"; then
  report fail "no identity of the sample service is left" "$(grep -rniE 'orders|example\.com' "$P")"
else
  report ok "no identity of the sample service is left"
fi

out="$(git -C "$HARNESS" status --porcelain --untracked-files=all)"
expect_out "?? projects/billing/service.env" "the new files are untracked in the harness"
expect_no_out "A  " "nothing is staged"
if [ "$(git -C "$HARNESS" rev-parse HEAD)" = "$HARNESS_HEAD" ]; then
  report ok "the run makes no commit"
else
  report fail "the run makes no commit" "HEAD moved"
fi

out="$(cd "$HARNESS" && bash kit/scripts/set-version.sh --project billing 2>&1)"
expect_out "current version: 1.4.2" "the kit scripts read the new service.env"

# --- A repository outside HOME, a dry run and --name ------------------------------------------

ORDERS="$SANDBOX/elsewhere/shop-orders"
toy_repo "$ORDERS" "port=9010
mode=slow" develop

new_project --dry-run "$ORDERS"
expect_rc 0 "a dry run succeeds"
expect_out "project: shop-orders" "the dry run proposes the repository folder name"
expect_out "absent   AGENTS.md" "the dry run lists the files it would create"
expect_out "  SERVICE_PORT=9010" "the dry run reports the service.env values"
expect_no_path "$PROJECTS/shop-orders" "a dry run writes nothing"

# new-project does not read HARNESS_SOURCE_REPO: a wrong form does not stop it, and a value for
# the project does not change its SOURCE_REPO.
out="$(cd "$HARNESS" && HARNESS_SOURCE_REPO=no-colon MS_KIT_STACKS_DIR="$STACKS" bash "$NEW_PROJECT" \
  --dry-run "$ORDERS" 2>&1)"
rc=$?
expect_rc 0 "a wrong form of HARNESS_SOURCE_REPO does not stop new-project"
expect_no_out "HARNESS_SOURCE_REPO" "new-project does not name HARNESS_SOURCE_REPO"
out="$(cd "$HARNESS" && HARNESS_SOURCE_REPO="shop-orders:$SANDBOX/elsewhere" MS_KIT_STACKS_DIR="$STACKS" \
  bash "$NEW_PROJECT" --dry-run "$ORDERS" 2>&1)"
rc=$?
expect_rc 0 "an override for the project does not stop new-project"
expect_out "SOURCE_REPO=$ORDERS" "an override for the project does not change the SOURCE_REPO of new-project"

new_project --name shop "$ORDERS"
expect_rc 0 "a run with --name succeeds"
out="$(cat "$PROJECTS/shop/service.env")"
expect_out "SOURCE_REPO=$ORDERS
DEFAULT_BRANCH=develop" "a repository outside HOME has an absolute SOURCE_REPO"
out="$(cat "$PROJECTS/shop/AGENTS.md")"
expect_out "# shop — AGENTS.md" "--name names the project folder and its title"

# --- A repository that fits, and one with no origin/HEAD --------------------------------------

FIT="$REPOS/fit"
toy_repo "$FIT" "port=8080
mode=fast" main
new_project "$FIT"
expect_rc 0 "a run on a repository that fits succeeds"
expect_out "findings:
  none" "a repository that fits has no findings"
out="$(cat "$PROJECTS/fit/AGENTS.md")"
expect_out "None yet." "a repository that fits keeps the example's Known limits text"

NOHEAD="$REPOS/no-head"
toy_repo "$NOHEAD" "port=8080"
new_project --dry-run "$NOHEAD"
expect_rc 0 "a run on a repository with no origin/HEAD succeeds"
expect_out "  DEFAULT_BRANCH=
" "DEFAULT_BRANCH is empty with no origin/HEAD"
expect_out "\`DEFAULT_BRANCH\` is empty: the repository has no \`origin/HEAD\`" \
  "new-project gives its own finding for DEFAULT_BRANCH"
expect_out "  TOY_MODE=
" "a value that detect does not find is empty"

# service.env is read by kit/scripts/lib/service-env.sh: an owner edit with spaces after an
# older SOURCE_REPO line still names this repository, because the last line wins.
mv "$PROJECTS/fit" "$PROJECTS/fitting"
{
  printf 'SOURCE_REPO=%s\n' "$ORDERS"
  sed 's|^SOURCE_REPO=.*|  SOURCE_REPO =  ~/src/fit/  |' "$PROJECTS/fitting/service.env"
} >"$PROJECTS/fitting/service.env.new"
mv "$PROJECTS/fitting/service.env.new" "$PROJECTS/fitting/service.env"
new_project --dry-run "$FIT"
expect_rc 0 "a run on a repository whose service.env was edited by hand succeeds"
expect_out "project: fitting (its service.env names this repository and this Stack)" \
  "the last, spaced SOURCE_REPO line names the repository"

# --- A second run -----------------------------------------------------------------------------

printf '\nAn owner edit.\n' >>"$P/AGENTS.md"
printf '\n**Invoice**:\nA request for payment.\n' >>"$P/GLOSSARY.md"
printf 'an owner note\n' >"$P/.scratch/.gitkeep"
rm "$P/acceptance-tests/environments/local.env"
new_project "$BILLING"
expect_rc 0 "a second run succeeds"
expect_out "project: billing (its service.env names this repository and this Stack)" \
  "a second run finds the project whose service.env names the repository"
expect_out "exists   AGENTS.md" "a second run lists an existing file as existing"
expect_out "created  acceptance-tests/environments/local.env" "a second run creates a file that is absent"
if [ "$(tail -n 1 "$P/AGENTS.md")" = "An owner edit." ]; then
  report ok "an existing file is not overwritten"
else
  report fail "an existing file is not overwritten" "$(cat "$P/AGENTS.md")"
fi
if [ "$(tail -n 1 "$P/GLOSSARY.md")" = "A request for payment." ] &&
  [ "$(cat "$P/.scratch/.gitkeep")" = "an owner note" ]; then
  report ok "an existing GLOSSARY.md and .scratch/ file are not overwritten"
else
  report fail "an existing GLOSSARY.md and .scratch/ file are not overwritten" "$(cat "$P/GLOSSARY.md")"
fi
expect_out "exists   GLOSSARY.md" "a second run lists GLOSSARY.md as existing"

# --- Refusals ---------------------------------------------------------------------------------

before="$(snapshot "$PROJECTS")"
new_project --name billing "$ORDERS"
expect_rc 1 "a run into the project of another repository stops"
expect_out "names another repository" "the stop message says the folder belongs to another repository"

mkdir -p "$PROJECTS/notes"
printf '# notes\n' >"$PROJECTS/notes/README.md"
before="$(snapshot "$PROJECTS")"
new_project --name notes "$ORDERS"
expect_rc 1 "a run into a folder without service.env stops"
if [ "$(snapshot "$PROJECTS")" = "$before" ]; then
  report ok "a stopped run writes nothing"
else
  report fail "a stopped run writes nothing" "the projects folder changed"
fi

mkdir -p "$SANDBOX/not-git"
printf 'port=1\n' >"$SANDBOX/not-git/toy.conf"
new_project "$SANDBOX/not-git"
expect_rc 1 "a folder that is not a git repository stops the script"
expect_out "is not in the work tree of a git repository" "a folder in no git repository: the message says so"

new_project
expect_rc 2 "a run without a repository is a usage error"
new_project --bogus "$BILLING"
expect_rc 2 "an unknown option is a usage error"
new_project "$BILLING" --stack
expect_rc 2 "--stack without a name is a usage error"

# --- A relative SOURCE_REPO -------------------------------------------------------------------
# A relative SOURCE_REPO is relative to the project folder, for new-project and the kit scripts.

mkdir -p "$PROJECTS/relative"
printf 'STACK=toy\nSOURCE_REPO=../../../home/src/billing\n' >"$PROJECTS/relative/service.env"
new_project --dry-run --name relative "$BILLING"
expect_rc 0 "a run into a project whose relative SOURCE_REPO names the repository succeeds"
out="$(cd "$HARNESS" && bash kit/scripts/set-version.sh --project relative 2>&1)"
expect_out "current version: 1.4.2" "the kit scripts resolve a relative SOURCE_REPO against the project folder"

# --- The selection of the Stack ---------------------------------------------------------------
# The Stacks alpha and beta (stacks-select): each accepts a repository with its marker file.

STACKS="$SELECT"
ONLY_ALPHA="$REPOS/only-alpha"
NEITHER="$REPOS/neither"
BOTH="$REPOS/both"
mkdir -p "$ONLY_ALPHA" "$NEITHER" "$BOTH"
touch "$ONLY_ALPHA/alpha.marker" "$BOTH/alpha.marker" "$BOTH/beta.marker"
printf 'hello\n' >"$NEITHER/README.md"
git_repo "$ONLY_ALPHA" main
git_repo "$NEITHER" main
git_repo "$BOTH" main

new_project "$ONLY_ALPHA"
expect_rc 0 "one Stack accepts: the run succeeds"
expect_out "stack: alpha (the one Stack that accepts)" "one Stack accepts: new-project uses it"
expect_out "  beta: refuses: no beta.marker" "one Stack accepts: the report gives the reason of the other"
out="$(cat "$PROJECTS/only-alpha/service.env")"
expect_out "STACK=alpha" "one Stack accepts: service.env names it"
expect_out "ALPHA_KEY=alpha-value" "one Stack accepts: service.env holds its value lines"
expect_no_out "BETA_KEY" "one Stack accepts: service.env holds no key of the other Stack"

before="$(snapshot "$PROJECTS")"
new_project "$NEITHER"
expect_rc 1 "no Stack accepts: the run stops"
expect_out "no Stack accepts" "no Stack accepts: the message says so"
expect_out "  alpha: refuses: no alpha.marker" "no Stack accepts: the message gives the reason of alpha"
expect_out "  beta: refuses: no beta.marker" "no Stack accepts: the message gives the reason of beta"
expect_out "Nothing was written." "no Stack accepts: the message says that nothing was written"
new_project "$BOTH"
expect_rc 1 "two Stacks accept: the run stops"
expect_out "more than one Stack accepts" "two Stacks accept: the message says so"
expect_out "alpha, beta" "two Stacks accept: the message lists them"
expect_out "--stack <stack>" "two Stacks accept: the message asks for --stack"
if [ "$(snapshot "$PROJECTS")" = "$before" ]; then
  report ok "no Stack and two Stacks: the run writes nothing"
else
  report fail "no Stack and two Stacks: the run writes nothing" "the projects folder changed"
fi

new_project --stack beta "$BOTH"
expect_rc 0 "--stack selects one of two Stacks that accept"
expect_out "stack: beta (given with --stack)" "--stack: the report names the given Stack"
expect_no_out "alpha" "--stack: only the given Stack is asked"
out="$(cat "$PROJECTS/both/service.env")"
expect_out "STACK=beta" "--stack: service.env names the given Stack"
expect_out "BETA_KEY=beta-value" "--stack: service.env holds the value lines of the given Stack"

# One repository, two services of two Stacks.
new_project --stack alpha "$BOTH"
expect_rc 1 "--stack: the project of the other Stack of the repository is not completed"
expect_out "with the Stack beta, not alpha" "--stack: the message names the Stack of the existing project"
expect_out "--name" "--stack: the message asks for another project name"
new_project --stack alpha --name both-alpha "$BOTH"
expect_rc 0 "--stack and --name register the repository as a second service"
out="$(cat "$PROJECTS/both-alpha/service.env")"
expect_out "STACK=alpha
SOURCE_REPO=~/src/both" "the second service names the same repository with the other Stack"
new_project --dry-run --stack alpha "$BOTH"
expect_out "project: both-alpha (its service.env names this repository and this Stack)" \
  "a second run with --stack finds the service of that Stack"
new_project --dry-run --stack beta "$BOTH"
expect_out "project: both (its service.env names this repository and this Stack)" \
  "a second run with the other Stack finds the other service"

new_project --stack beta "$ONLY_ALPHA"
expect_rc 1 "--stack with a Stack that refuses stops"
expect_out "does not accept" "--stack with a Stack that refuses: the message says so"
expect_out "  beta: refuses: no beta.marker" "--stack with a Stack that refuses: the message gives its reason"
new_project --stack gamma "$ONLY_ALPHA"
expect_rc 2 "--stack with no Stack folder is a usage error"
expect_out "alpha, beta" "--stack with no Stack folder: the message lists the Stack folders"
new_project --stack ../stacks-select/alpha "$ONLY_ALPHA"
expect_rc 2 "--stack with a path is a usage error"

STACKS="$SANDBOX/no-stacks"
mkdir -p "$STACKS"
new_project "$ONLY_ALPHA"
expect_rc 1 "no Stack folder: the run stops"
expect_out "no Stack folder" "no Stack folder: the message says so"

# A Stack that cannot answer: its answer is not a refusal, so the selection is not certain.
STACKS="$BROKEN"
before="$(snapshot "$PROJECTS")"
new_project "$ONLY_ALPHA"
expect_rc 1 "a Stack that cannot answer stops the selection, also when one Stack accepts"
expect_out "cannot answer" "a Stack that cannot answer: the message says so"
expect_out "  lame: cannot answer: its detect exited 0 with no value line for OTHER_KEY" \
  "a detect with no value line for a Stack key cannot answer"
expect_out "  extra: cannot answer: its detect exited 0 with a line that is not a value line" \
  "a detect with a line of another key cannot answer"
expect_out "  crash: cannot answer: its detect exited 3: detect: could not run: no tool" \
  "a detect that could not run cannot answer"
expect_out "  old: cannot answer: " "a Stack of another contract version cannot answer"
expect_out "contract version 1" "a Stack of another contract version: the message names the version"
if [ "$(snapshot "$PROJECTS")" = "$before" ]; then
  report ok "a Stack that cannot answer: the run writes nothing"
else
  report fail "a Stack that cannot answer: the run writes nothing" "the projects folder changed"
fi
new_project --dry-run --stack alpha "$ONLY_ALPHA"
expect_rc 0 "--stack asks only the given Stack: a broken Stack beside it does not stop the run"

# --- A service in a folder below the top folder -----------------------------------------------
# One repository holds two services of two Stacks, each in a folder below the top folder. A run
# takes the folder as the repository: detect reads the folder, SOURCE_REPO names it, and
# DEFAULT_BRANCH comes from origin/HEAD of the repository that holds it.

STACKS="$SELECT"
# MONO: one repository of more than one service (a monorepo).
MONO="$REPOS/mono"
mkdir -p "$MONO/catalog" "$MONO/payments"
touch "$MONO/catalog/alpha.marker" "$MONO/payments/beta.marker"
printf 'two services\n' >"$MONO/README.md"
git_repo "$MONO" trunk

new_project "$MONO/catalog"
expect_rc 0 "a folder below the top folder: the run succeeds"
expect_out "stack: alpha (the one Stack that accepts)" \
  "a folder below the top folder: detect reads the folder"
out="$(cat "$PROJECTS/catalog/service.env")"
expect_out "STACK=alpha
SOURCE_REPO=~/src/mono/catalog
DEFAULT_BRANCH=trunk
ALPHA_KEY=alpha-value" \
  "a folder below the top folder: SOURCE_REPO names the folder, DEFAULT_BRANCH is the repository's"
new_project "$MONO/payments"
expect_rc 0 "the folder of the second service: the run succeeds"
out="$(cat "$PROJECTS/payments/service.env")"
expect_out "STACK=beta
SOURCE_REPO=~/src/mono/payments
DEFAULT_BRANCH=trunk" "the folder of the second service: its own Stack and its own folder"
new_project --dry-run "$MONO"
expect_rc 1 "the top folder of the repository of two services: no Stack accepts it"
new_project "$MONO/.git"
expect_rc 1 "the git folder of a repository stops the script"
expect_out "is not in the work tree of a git repository" "the git folder: the message says so"

# --- The acceptance test folder: only for a Stack with start and stop -------------------------
# A service whose Stack has no start cannot run, so it has no acceptance suite
# (kit/WORKFLOW.md, the close-out). new-project reads OPTIONAL_OPERATIONS of the manifest.

PAIR="$SANDBOX/stacks-pair"
write_stack "$PAIR" lib LIB_KEY "$(marker_detect lib LIB)"
write_stack "$PAIR" svc SERVICE_PORT \
  '[ -f "$1/svc.marker" ] || { echo "detect: failed: no svc.marker"; exit 1; }; echo SERVICE_PORT=9100' \
  1 "start stop"
STACKS="$PAIR"

LIBRARY="$REPOS/library"
mkdir -p "$LIBRARY"
touch "$LIBRARY/lib.marker"
git_repo "$LIBRARY" main

new_project --dry-run "$LIBRARY"
expect_rc 0 "no start: a dry run succeeds"
expect_out "stack: lib (the one Stack that accepts)" "no start: the dry run selects the Stack with no pair"
expect_out "absent   AGENTS.md" "no start: the dry run lists the files it would create"
expect_no_out "acceptance-tests" "no start: the dry run lists no file of the acceptance test folder"

new_project "$LIBRARY"
expect_rc 0 "no start: a run succeeds"
expect_no_out "acceptance-tests" "no start: the report lists no file of the acceptance test folder"
L="$PROJECTS/library"
for f in AGENTS.md CLAUDE.md service.env GLOSSARY.md docs/adr/.gitkeep .scratch/.gitkeep; do
  expect_file "$L/$f" "no start: the run creates $f"
done
expect_no_path "$L/acceptance-tests" "no start: the run writes no acceptance test folder"
out="$(grep '^|' "$L/AGENTS.md")"
expect_no_out "acceptance" "no start: AGENTS.md has no row for the acceptance suites"
expect_out "| Module layout, build/test/run commands |" "no start: AGENTS.md keeps the other rows"
expect_out "\`../../kit/scripts/README.md\`" "no start: AGENTS.md keeps the row of the kit scripts"
out="$(cat "$L/AGENTS.md")"
expect_no_out "acceptance-tests/" "no start: no line of AGENTS.md points to the acceptance test folder"

# A project folder that already holds an acceptance test folder keeps it.
mkdir -p "$L/acceptance-tests/suites"
printf 'an owner suite\n' >"$L/acceptance-tests/suites/owner.hurl"
new_project "$LIBRARY"
expect_rc 0 "no start: a second run succeeds"
expect_no_out "acceptance-tests" "no start: a second run lists no file of the acceptance test folder"
if [ "$(cat "$L/acceptance-tests/suites/owner.hurl" 2>/dev/null)" = "an owner suite" ]; then
  report ok "no start: an existing acceptance test folder is kept"
else
  report fail "no start: an existing acceptance test folder is kept" "the owner suite is gone"
fi

SERVICE="$REPOS/service"
mkdir -p "$SERVICE"
touch "$SERVICE/svc.marker"
git_repo "$SERVICE" main
new_project "$SERVICE"
expect_rc 0 "start and stop: a run succeeds"
expect_out "stack: svc (the one Stack that accepts)" "start and stop: the run selects the Stack with the pair"
S="$PROJECTS/service"
for f in acceptance-tests/README.md acceptance-tests/environments/common.env \
  acceptance-tests/environments/local.env; do
  expect_file "$S/$f" "start and stop: the run creates $f"
  expect_out "created  $f" "start and stop: the report lists $f as created"
done
expect_out "left out acceptance-tests/suites/" "start and stop: the report lists the sample suites as left out"
out="$(cat "$S/acceptance-tests/environments/local.env")"
expect_out "baseUrl=http://localhost:9100" "start and stop: local.env targets the SERVICE_PORT of detect"
out="$(grep '^|' "$S/AGENTS.md")"
expect_out "| This service's acceptance suites and their gated blocks | \`acceptance-tests/README.md\` |" \
  "start and stop: AGENTS.md has the row for the acceptance suites"
expect_out "| Run, test, version, acceptance suites | \`../../kit/scripts/README.md\` |" \
  "start and stop: AGENTS.md has the row of the kit scripts with the acceptance suites"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
