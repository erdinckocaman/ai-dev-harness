#!/usr/bin/env bash
# Tests for the operation check of this Stack at the neutral entry point kit/scripts/check.sh:
# exit status and output. They cover what the conformance test cannot know:
#
# - check runs ruff with the values of the Stack only (checks/): a finding line starts with the
#   rule ID of the guideline; one seeded violation for each stack-check rule is reported;
# - each stack-check rule of the guideline has a code in checks/rule-ids.txt, and each code of
#   the table maps to exactly one rule ID;
# - check reads each source, not only the changed files: a committed violation is reported;
# - a configuration of ruff in the repository, an ignore file of the repository, and a
#   suppression comment in a source file, have no effect;
# - a repository with no Python source is "could not run", not a pass;
# - with no build output, with stale build output (a changed pyproject.toml or uv.lock), or with
#   no check tool, check runs nothing: exit 3, and the output names build.sh;
# - a changed source file needs no new build;
# - a code that the table does not map (a syntax error) is "could not run", not a pass;
# - check writes nothing into the repository.
#
# Each case runs check.sh for a copy of the sample repository (../sample/repo) with a git history
# and an origin, because check.sh runs the commit check of the harness core first. The test never
# calls a script of the Stack folder directly.
#
# Usage: bash <this file>
# Needs git and the toolchain of the manifest. The first build can download the packages of the
# sample and the check tool; it never downloads an interpreter.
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

# --- Fixture ----------------------------------------------------------------------------------

# put <file> — writes stdin to <file>, creating its folder.
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

git_in() { # git_in <repo> <git arguments...>
  local repo="$1"
  shift
  git -C "$repo" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false "$@"
}

# make_repo <project> [<overlay folder>] — a copy of the sample, with the files of the overlay
# folder, in one commit that origin/main also holds; and a project folder for it.
make_repo() {
  local project="$1" overlay="${2:-}" repo="$tmp/$1"
  cp -R "$stack_dir/sample/repo" "$repo"
  [ -z "$overlay" ] || cp -R "$overlay/." "$repo/"
  git_in "$repo" init -q -b main
  git_in "$repo" add -A
  git_in "$repo" commit -q --no-verify -m "chore: the sample"
  git init -q --bare "$tmp/$project-origin.git"
  git_in "$repo" remote add origin "$tmp/$project-origin.git"
  git_in "$repo" push -q origin main
  mkdir -p "$MS_KIT_PROJECTS_DIR/$project"
  {
    grep -vE '^[[:space:]]*(STACK|SOURCE_REPO|DEFAULT_BRANCH)[[:space:]]*=' "$stack_dir/sample/service.env"
    printf 'STACK=%s\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$stack" "$repo"
  } > "$MS_KIT_PROJECTS_DIR/$project/service.env"
}

# reset_repo <project> — the repository as origin/main holds it; the build output stays.
reset_repo() {
  git_in "$tmp/$1" reset -q --hard origin/main
  git_in "$tmp/$1" clean -q -fd
}

# build <project> — build.sh for the project; stops the test when it fails.
build() {
  local log
  if ! log="$("$kit/build.sh" --project "$1" 2>&1)"; then
    printf 'FAIL build.sh for %s\n%s\n' "$1" "$log"
    exit 1
  fi
}

# seed <repo> — one violation of each stack-check rule, each in its own file.
seed() {
  put "$1/src/text_tools/long_line.py" <<'EOF'
MESSAGE = "This line is longer than the limit of the rule, because it holds too many words."
EOF
  put "$1/src/text_tools/unused_import.py" <<'EOF'
import os


def name() -> str:
    return "name"
EOF
  put "$1/src/text_tools/unused_variable.py" <<'EOF'
def total() -> int:
    unused = 2
    return 1
EOF
  put "$1/src/text_tools/bare_except.py" <<'EOF'
def parse(text: str) -> int:
    try:
        return int(text)
    except:
        return 0
EOF
}

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <project> [VAR=value...] — runs check.sh for the project; $out and $got.
run() {
  local project="$1"
  shift
  out="$(env "$@" "$kit/check.sh" --project "$project" 2>&1)"; got=$?
}

record() { # record <case> <ok 0|1> <detail>
  if [ "$2" -eq 1 ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$1"
  else
    fail=$((fail + 1)); printf 'FAIL %s: %s\n%s\n\n' "$1" "$3" "$out"
  fi
}

# expect <case> <exit> <text>... — the last run exited <exit> and its output holds each text.
expect() {
  local name="$1" want="$2" text ok=1
  shift 2
  [ "$got" -eq "$want" ] || ok=0
  for text in "$@"; do
    printf '%s\n' "$out" | grep -qF -- "$text" || ok=0
  done
  record "$name" "$ok" "want exit $want with $*; got $got"
}

# expect_line <case> <extended regular expression> — a line of the last run matches it.
expect_line() {
  local ok=0
  printf '%s\n' "$out" | grep -qE -- "$2" && ok=1
  record "$1" "$ok" "want a line that matches $2"
}

# expect_no_line <case> <extended regular expression> — no line of the last run matches it.
expect_no_line() {
  local ok=1
  printf '%s\n' "$out" | grep -qE -- "$2" && ok=0
  record "$1" "$ok" "want no line that matches $2"
}

check() { # check <case> <command...> — the command succeeds.
  local name="$1"
  shift
  if "$@"; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n' "$name"
  fi
}

# --- The table of the rule IDs ----------------------------------------------------------------

table="$stack_dir/checks/rule-ids.txt"
table_rows="$(grep -vE '^[[:space:]]*(#|$)' "$table" 2>/dev/null)"
check "the table maps each code to exactly one rule ID" sh -c '
  [ -n "$1" ] || exit 1
  printf "%s\n" "$1" | awk "NF != 2 || seen[\$1]++ { bad = 1 } END { exit bad }"' sh "$table_rows"
for rule in $(sed -n 's/^- \*\*\([A-Z]*-[0-9]*\)\*\* .stack-check.*/\1/p' "$stack_dir"/guidelines/*.md); do
  check "the table holds a code for the stack-check rule $rule" \
    sh -c 'printf "%s\n" "$1" | awk -v rule="$2" "\$2 == rule { found = 1 } END { exit !found }"' \
    sh "$table_rows" "$rule"
done

# --- The precondition -------------------------------------------------------------------------

make_repo sample
seed "$tmp/sample"
run sample
expect "check before build is could not run and names build.sh" 3 "build.sh" \
  "check: could not run"
expect_no_line "check before build runs no check" '^PY-[0-9]+  '
reset_repo sample

build sample
run sample
expect "the sample passes check" 0 "check: passed"
check "check writes nothing into the repository" \
  [ "$(git -C "$tmp/sample" status --porcelain --ignored)" = '!! .venv/' ]

# --- The rules --------------------------------------------------------------------------------

mkdir -p "$tmp/seeded-overlay"
seed "$tmp/seeded-overlay"
make_repo seeded "$tmp/seeded-overlay"
build seeded
run seeded
expect "a committed violation of each stack-check rule is a violation" 1 "check: failed"
expect_line "PY-1: a line longer than 88 characters" '^PY-1  src/text_tools/long_line\.py:1:[0-9]+: .*\(E501\)$'
expect_line "PY-2: an unused import" '^PY-2  src/text_tools/unused_import\.py:1:[0-9]+: .*\(F401\)$'
expect_line "PY-2: an unused local variable" '^PY-2  src/text_tools/unused_variable\.py:2:[0-9]+: .*\(F841\)$'
expect_line "PY-3: a bare except" '^PY-3  src/text_tools/bare_except\.py:4:[0-9]+: .*\(E722\)$'

# --- The values of the Stack only -------------------------------------------------------------

# A configuration of ruff in the repository: [tool.ruff] in pyproject.toml, ruff.toml and
# .ruff.toml at the root, and a ruff.toml in a source folder. Each one turns off the four codes.
reset_repo sample
seed "$tmp/sample"
cat >> "$tmp/sample/pyproject.toml" <<'EOF'

[tool.ruff]
line-length = 200

[tool.ruff.lint]
select = []
ignore = ["E501", "F401", "F841", "E722"]
EOF
for file in ruff.toml .ruff.toml src/text_tools/ruff.toml; do
  put "$tmp/sample/$file" <<'EOF'
line-length = 200

[lint]
select = []
ignore = ["E501", "F401", "F841", "E722"]
EOF
done
build sample
run sample
expect "a configuration of ruff in the repository has no effect" 1 "check: failed"
expect_line "the configuration of the repository does not change the line limit" '^PY-1  src/text_tools/long_line\.py:'
expect_line "the configuration of the repository does not turn off a code" '^PY-3  src/text_tools/bare_except\.py:'
reset_repo sample
build sample

# A suppression comment: on the line, with and without a code, for the file, and for a range.
put "$tmp/sample/src/text_tools/noqa_line.py" <<'EOF'
import os  # noqa
import sys  # noqa: F401
EOF
put "$tmp/sample/src/text_tools/noqa_file.py" <<'EOF'
# ruff: noqa
import os
EOF
put "$tmp/sample/src/text_tools/noqa_flake8.py" <<'EOF'
# flake8: noqa
import os
EOF
put "$tmp/sample/src/text_tools/noqa_range.py" <<'EOF'
# ruff: disable[F401]
import os
# ruff: enable[F401]
EOF
run sample
expect "a suppression comment has no effect" 1 "check: failed"
expect_line "a line comment noqa has no effect" '^PY-2  src/text_tools/noqa_line\.py:1:'
expect_line "a line comment noqa with a code has no effect" '^PY-2  src/text_tools/noqa_line\.py:2:'
expect_line "a file comment ruff: noqa has no effect" '^PY-2  src/text_tools/noqa_file\.py:2:'
expect_line "a file comment flake8: noqa has no effect" '^PY-2  src/text_tools/noqa_flake8\.py:2:'
expect_line "a range comment ruff: disable has no effect" '^PY-2  src/text_tools/noqa_range\.py:2:'
reset_repo sample

# An ignore file of the repository: .gitignore, .ignore and .git/info/exclude, each of which
# ignores each Python file. ruff obeys them by default; check does not.
for file in .gitignore .ignore .git/info/exclude; do
  reset_repo sample
  seed "$tmp/sample"
  printf '\n*.py\n' >> "$tmp/sample/$file"
  run sample
  expect "the ignore file $file of the repository has no effect" 1 "check: failed"
  expect_line "with $file, the seeded violation of PY-3 is reported" '^PY-3  src/text_tools/bare_except\.py:'
  git_in "$tmp/sample" checkout -q -- .gitignore
  rm -f "$tmp/sample/.ignore"
  sed '$d' "$tmp/sample/.git/info/exclude" > "$tmp/exclude" && cat "$tmp/exclude" > "$tmp/sample/.git/info/exclude"
done
reset_repo sample

# A repository with no Python source: nothing to check is could not run, not a pass.
find "$tmp/sample" -path "$tmp/sample/.venv" -prune -o -name '*.py' -type f -exec rm -f {} +
run sample
expect "a repository with no Python source is could not run, not a pass" 3 \
  "no Python source" "check: could not run"
reset_repo sample

# --- The build output -------------------------------------------------------------------------

run sample
expect "after a build the sample passes check" 0 "check: passed"
cat >> "$tmp/sample/src/text_tools/__init__.py" <<'EOF'
import os
EOF
run sample
expect "a changed source file needs no new build" 1 "check: failed"
expect_line "the changed source file is checked" '^PY-2  src/text_tools/__init__\.py:'
reset_repo sample

seed "$tmp/sample"
printf '\n# A changed project file.\n' >> "$tmp/sample/pyproject.toml"
run sample
expect "a changed pyproject.toml is could not run and names build.sh" 3 "stale" "build.sh" \
  "check: could not run"
expect_no_line "with stale build output check runs no check" '^PY-[0-9]+  '
reset_repo sample

printf '\n# A changed lock file.\n' >> "$tmp/sample/uv.lock"
run sample
expect "a changed uv.lock is could not run and names build.sh" 3 "stale" "build.sh" \
  "check: could not run"
reset_repo sample

# A copy of the Stack folder with no environment of the check tool: the record of the build
# output of the sample still holds, and the check tool is missing.
mkdir -p "$tmp/stacks"
cp -R "$stack_dir" "$tmp/stacks/$stack"
rm -rf "$tmp/stacks/$stack/checks/env"
run sample MS_KIT_STACKS_DIR="$tmp/stacks"
expect "no check tool is could not run and names build.sh" 3 "check tool" "build.sh" \
  "check: could not run"

# --- A code with no rule ID -------------------------------------------------------------------

put "$tmp/sample/src/text_tools/broken.py" <<'EOF'
def broken(:
    return 1
EOF
run sample
expect "a file that ruff cannot parse is could not run, not a pass" 3 "broken.py" \
  "check: could not run"
reset_repo sample

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
