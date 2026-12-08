#!/usr/bin/env bash
# Tests for the operation detect of this Stack at its neutral entry point, the script of the
# new-project skill (.agents/skills/new-project/scripts/new-project.sh): exit status, report,
# and the service.env and AGENTS.md that it writes. They cover what the conformance test cannot
# know:
#
# - PACKAGE_NAME is the name of the project in pyproject.toml;
# - one finding for each gap of the Service shape: no uv.lock; a version that is not static; a
#   version that is not strict MAJOR.MINOR.PATCH; a uv workspace; no pytest in a default
#   dependency group; .venv/ is not ignored by git;
# - a repository with no pyproject.toml at its root is refused, and detect writes no file;
# - detect runs with no tool of TOOLCHAIN on PATH: no uv and no Python interpreter;
# - with no --stack, new-project selects this Stack for a copy of the sample repository.
#
# The test builds a throwaway harness (a copy of kit/, of the new-project skill and of each Stack
# folder) and throwaway repositories in a temp folder. It never calls a script of the Stack
# folder directly.
#
# Usage: bash <this file>
# Needs git and the BSD or GNU tools; no uv and no Python interpreter.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
stack_dir="$(cd "$here/.." && pwd -P)"
stack="$(basename "$stack_dir")"
root="$(cd "$stack_dir/../.." && pwd -P)"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT
export HOME="$SANDBOX/home"
unset MS_KIT_PROJECTS_DIR MS_KIT_STACKS_DIR
REPOS="$HOME/src"
HARNESS="$SANDBOX/harness"
PROJECTS="$HARNESS/projects"
mkdir -p "$REPOS" "$HARNESS/.agents/skills"
cp -R "$root/kit" "$HARNESS/kit"
# Each Stack folder: a run with no --stack asks each Stack, as in a copy of the starter.
cp -R "$root/stacks" "$HARNESS/stacks"
cp -R "$root/.agents/skills/new-project" "$HARNESS/.agents/skills/new-project"
NEW_PROJECT="$HARNESS/.agents/skills/new-project/scripts/new-project.sh"

git_q() { git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

pass=0
fail=0
report() {
  if [ "$1" = ok ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

# Runs the script from the harness root; output in $out, exit status in $rc.
new_project() {
  out="$(cd "$HARNESS" && bash "$NEW_PROJECT" "$@" 2>&1)"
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

# fit_repo <dir>: a repository in the Service shape of this Stack. PYPROJECT replaces the
# project file; NO_LOCK=1 leaves out uv.lock; GITIGNORE replaces .gitignore.
fit_repo() {
  mkdir -p "$1/src/fit" "$1/tests"
  printf '%s\n' "${PYPROJECT:-[project]
name = \"fit-lib\"
version = \"1.2.3\"
requires-python = \">=3.12\"
dependencies = []

[dependency-groups]
dev = [
    \"pytest>=8\",
]}" >"$1/pyproject.toml"
  [ "${NO_LOCK:-0}" = 1 ] || printf 'version = 1\n' >"$1/uv.lock"
  printf '%s\n' "${GITIGNORE-.venv/}" >"$1/.gitignore"
  printf 'def hello():\n    return "hello"\n' >"$1/src/fit/__init__.py"
  printf 'from fit import hello\n\n\ndef test_hello():\n    assert hello() == "hello"\n' \
    >"$1/tests/test_fit.py"
}

# --- A repository that fits the shape ---------------------------------------------------------

FIT="$REPOS/fit"
fit_repo "$FIT"
git_repo "$FIT" main
new_project "$FIT"
expect_rc 0 "a repository that fits: the run succeeds"
expect_out "stack: $stack (the one Stack that accepts)" "a repository that fits: the one Stack that accepts is this Stack"
expect_out "findings:
  none" "a repository that fits the shape has no findings"
out="$(cat "$PROJECTS/fit/service.env" 2>&1)"
expect_out "STACK=$stack
SOURCE_REPO=~/src/fit
DEFAULT_BRANCH=main
PACKAGE_NAME=fit-lib" "service.env holds PACKAGE_NAME, the name of the project in pyproject.toml"
if [ -z "$(git -C "$FIT" status --porcelain --ignored)" ]; then
  report ok "detect writes no file in the repository"
else
  report fail "detect writes no file in the repository" "$(git -C "$FIT" status --porcelain --ignored)"
fi

# --- PACKAGE_NAME: the name in the table [project] only ---------------------------------------
# A name of another table comes first, the value has single quotes and a comment.

NAMED="$REPOS/named"
PYPROJECT="[build-system]
requires = [\"uv_build>=0.9,<0.10\"]
build-backend = \"uv_build\"

[tool.other]
name = \"not-this-one\"

[project]
version = \"0.1.0\"   # the version
name = 'named-lib'  # the name

[dependency-groups]
dev = [\"pytest\"]" fit_repo "$NAMED"
git_repo "$NAMED" main
new_project --dry-run "$NAMED"
expect_rc 0 "a name with single quotes after another table: the run succeeds"
expect_out "  PACKAGE_NAME=named-lib
" "PACKAGE_NAME is the name of the table [project], with no quotes and no comment"
expect_out "findings:
  none" "a project with the version above the name has no findings"

NONAME="$REPOS/no-name"
PYPROJECT="[project]
version = \"0.1.0\"

[dependency-groups]
dev = [\"pytest\"]" fit_repo "$NONAME"
git_repo "$NONAME" main
new_project --dry-run "$NONAME"
expect_rc 0 "a project with no name: the run succeeds"
expect_out "  PACKAGE_NAME=
" "a project with no name: PACKAGE_NAME is empty"
expect_out "\`PACKAGE_NAME\` is empty: the table \`[project]\` of \`pyproject.toml\` has no \`name\`." \
  "a project with no name: a finding says so"

# --- A repository that is not a service of this Stack -----------------------------------------

mkdir -p "$REPOS/no-python/sub"
printf 'hello\n' >"$REPOS/no-python/README.md"
# A project file below the root does not make a Python project.
printf '[project]\nname = "sub"\n' >"$REPOS/no-python/sub/pyproject.toml"
git_repo "$REPOS/no-python" main
new_project "$REPOS/no-python"
expect_rc 1 "a repository with no pyproject.toml at its root is refused"
expect_out "  $stack: refuses: the repository has no pyproject.toml at its root" "the refusal gives the reason"
new_project --stack "$stack" "$REPOS/no-python"
expect_rc 1 "a repository with no pyproject.toml at its root is refused with --stack too"
if [ -e "$PROJECTS/no-python" ]; then
  report fail "a refused repository gets no project folder" "$PROJECTS/no-python exists"
else
  report ok "a refused repository gets no project folder"
fi

# --- The fit check: one finding for each gap of the Service shape ------------------------------

# finding_case <case> <finding text> — runs a dry run on the repository $REPOS/<case>, which the
# caller wrote and committed, and expects exit 0 and the finding.
finding_case() {
  new_project --dry-run "$REPOS/$1"
  expect_rc 0 "$1: the run succeeds"
  expect_out "$2" "$1: a finding says so"
}

# no_finding_case <case> <text> — a dry run gives no finding that holds the text.
no_finding_case() {
  new_project --dry-run "$REPOS/$1"
  expect_rc 0 "$1: the run succeeds"
  expect_no_out "$2" "$1: no finding"
}

NO_LOCK=1 fit_repo "$REPOS/no-lock"
git_repo "$REPOS/no-lock" main
finding_case no-lock "- The repository has no \`uv.lock\`: \`build.sh\` makes the environment from the lock file only, and cannot run."

PYPROJECT="[project]
name = \"dynamic\"
dynamic = [
    \"version\",  # from the tags
]

[dependency-groups]
dev = [\"pytest\"]" fit_repo "$REPOS/dynamic-version"
git_repo "$REPOS/dynamic-version" main
finding_case dynamic-version "- The version is not static: \`project.dynamic\` of \`pyproject.toml\` lists \`version\`. \`set-version.sh\` cannot read or set it."

PYPROJECT="[project]
name = \"no-version\"

[dependency-groups]
dev = [\"pytest\"]" fit_repo "$REPOS/no-version"
git_repo "$REPOS/no-version" main
finding_case no-version "- The version is not static: the table \`[project]\` of \`pyproject.toml\` has no \`version\`. \`set-version.sh\` cannot read or set it."

PYPROJECT="[project]
name = \"rc\"
version = \"1.0.0rc1\"

[dependency-groups]
dev = [\"pytest\"]" fit_repo "$REPOS/not-strict"
git_repo "$REPOS/not-strict" main
finding_case not-strict "- The version \`1.0.0rc1\` is not strict \`MAJOR.MINOR.PATCH\`: \`set-version.sh\` rejects it."

workspace_finding="declares a uv workspace (\`tool.uv.workspace\`): the operations of this Stack serve the root project only, not the members of the workspace."
PYPROJECT="[project]
name = \"root\"
version = \"1.0.0\"

[dependency-groups]
dev = [\"pytest\"]

[tool.uv.workspace]
members = [\"packages/*\"]" fit_repo "$REPOS/workspace"
git_repo "$REPOS/workspace" main
finding_case workspace "$workspace_finding"

PYPROJECT="[project]
name = \"root\"
version = \"1.0.0\"

[dependency-groups]
dev = [\"pytest\"]

[tool.uv]
workspace = { members = [\"packages/*\"] }" fit_repo "$REPOS/inline-workspace"
git_repo "$REPOS/inline-workspace" main
finding_case inline-workspace "$workspace_finding"

pytest_finding="No default dependency group of \`pyproject.toml\` holds \`pytest\`: \`build.sh\` installs no test tool, and \`test.sh\` cannot run the tests."
PYPROJECT="[project]
name = \"no-groups\"
version = \"1.0.0\"
dependencies = [\"pytest\"]" fit_repo "$REPOS/no-groups"
git_repo "$REPOS/no-groups" main
finding_case no-groups "$pytest_finding"

# pytest-cov is not pytest; the group test is not a default group.
PYPROJECT="[project]
name = \"other-group\"
version = \"1.0.0\"

[dependency-groups]
dev = [\"pytest-cov>=6\"]
test = [\"pytest>=8\"]" fit_repo "$REPOS/other-group"
git_repo "$REPOS/other-group" main
finding_case other-group "$pytest_finding"

# default-groups replaces dev; a group includes another one; a group name is normalized.
PYPROJECT="[project]
name = \"included\"
version = \"1.0.0\"

[dependency-groups]
dev = [\"ruff\"]
\"Test_Tools\" = [\"Pytest[testing] >= 8\"]
ci = [
    {include-group = \"test-tools\"},
]

[tool.uv]
default-groups = [\"ci\"]" fit_repo "$REPOS/included"
git_repo "$REPOS/included" main
no_finding_case included "pytest"

PYPROJECT="[project]
name = \"not-default\"
version = \"1.0.0\"

[dependency-groups]
dev = [\"pytest\"]

[tool.uv]
default-groups = [\"lint\"]" fit_repo "$REPOS/not-default"
git_repo "$REPOS/not-default" main
finding_case not-default "$pytest_finding"

PYPROJECT="[project]
name = \"all-groups\"
version = \"1.0.0\"

[dependency-groups]
lint = [\"pytest\"]

[tool.uv]
default-groups = \"all\"" fit_repo "$REPOS/all-groups"
git_repo "$REPOS/all-groups" main
no_finding_case all-groups "pytest"

# The list of uv before dependency groups: uv merges it into the group dev.
PYPROJECT="[project]
name = \"legacy\"
version = \"1.0.0\"

[tool.uv]
dev-dependencies = [\"pytest\"]" fit_repo "$REPOS/legacy-dev"
git_repo "$REPOS/legacy-dev" main
no_finding_case legacy-dev "pytest"

venv_finding="git does not ignore \`.venv/\`, the environment folder: an environment that has no \`.gitignore\` of uv in it shows as untracked files, and the commit check reads them as added files."
GITIGNORE="__pycache__/" fit_repo "$REPOS/not-ignored"
git_repo "$REPOS/not-ignored" main
finding_case not-ignored "$venv_finding"
GITIGNORE="/.venv" fit_repo "$REPOS/ignored"
git_repo "$REPOS/ignored" main
no_finding_case ignored ".venv"

# --- detect needs no tool of TOOLCHAIN -------------------------------------------------------
# PATH holds only the tools of the harness core: each command of /bin and /usr/bin, and git,
# with no uv and no Python interpreter. new-project with no --stack runs the detect of each
# Stack, so a person who has only the toolchain of another Stack can select a Stack.

CORE_BIN="$SANDBOX/core-bin"
mkdir -p "$CORE_BIN"
for dir in /bin /usr/bin; do
  for tool in "$dir"/*; do
    name="${tool##*/}"
    case "$name" in
      python*|uv|uvx|pip*|pydoc*|idle*|2to3*) continue ;;
    esac
    [ -x "$tool" ] && [ ! -e "$CORE_BIN/$name" ] && ln -s "$tool" "$CORE_BIN/$name"
  done
done
git_tool="$(command -v git)"
rm -f "$CORE_BIN/git"
ln -s "$git_tool" "$CORE_BIN/git"
if PATH="$CORE_BIN" command -v uv >/dev/null 2>&1 || PATH="$CORE_BIN" command -v python3 >/dev/null 2>&1; then
  report fail "the core PATH holds no uv and no python3" "$(PATH="$CORE_BIN" command -v uv python3)"
else
  report ok "the core PATH holds no uv and no python3"
fi

PYPROJECT="[project]
name = \"no-tools\"
version = \"2.0.0rc1\"" GITIGNORE="" fit_repo "$REPOS/no-tools"
git_repo "$REPOS/no-tools" main
out="$(cd "$HARNESS" && PATH="$CORE_BIN" bash "$NEW_PROJECT" --dry-run "$REPOS/no-tools" 2>&1)"
rc=$?
expect_rc 0 "with no tool of TOOLCHAIN on PATH, the run succeeds"
expect_out "stack: $stack (the one Stack that accepts)" "with no tool of TOOLCHAIN on PATH, new-project selects this Stack"
expect_out "  PACKAGE_NAME=no-tools
" "with no tool of TOOLCHAIN on PATH, detect gives PACKAGE_NAME"
expect_out "\`2.0.0rc1\` is not strict" "with no tool of TOOLCHAIN on PATH, the fit check reads the version"
expect_out "$pytest_finding" "with no tool of TOOLCHAIN on PATH, the fit check reads the groups"
expect_out "$venv_finding" "with no tool of TOOLCHAIN on PATH, the fit check reads the ignore rules"

# --- The sample repository --------------------------------------------------------------------
# With no --stack, new-project selects this Stack for a copy of the sample, and the sample fits.

SAMPLE="$REPOS/sample"
cp -R "$stack_dir/sample/repo" "$SAMPLE"
git_repo "$SAMPLE" main
new_project "$SAMPLE"
expect_rc 0 "the sample: the run succeeds"
expect_out "stack: $stack (the one Stack that accepts)" "the sample: new-project with no --stack selects this Stack"
expect_out "findings:
  none" "the sample fits the Service shape: no finding"
want="$(grep '^PACKAGE_NAME=.' "$stack_dir/sample/service.env" 2>/dev/null)"
out="$(cat "$PROJECTS/sample/service.env" 2>&1)"
if [ -z "$want" ]; then
  report fail "the sample: PACKAGE_NAME is the value of sample/service.env" "sample/service.env has no PACKAGE_NAME value"
else
  expect_out "$want" "the sample: PACKAGE_NAME is the value of sample/service.env"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
