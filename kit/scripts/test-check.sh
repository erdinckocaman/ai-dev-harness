#!/usr/bin/env bash
# Tests for the commit check of the harness core (CORE-11 to CORE-14) and for the changes helper
# of the kit (lib/changes.sh), at the outer seam of kit/scripts/check.sh: exit status and output.
#
# The test writes a stub Stack in a temp folder (MS_KIT_STACKS_DIR). Its check script lists what
# the changes helper gives it, and passes. Each case copies a small git repository whose branch
# is one commit after origin/main, adds commits or changes, runs check.sh and asserts the exit
# status and the finding line that starts with the rule ID. The join of the commit check and the
# Stack check is tested in kit/scripts/test-dispatch.sh; the rules of a Stack in its own tests.
#
# Usage: bash kit/scripts/test-check.sh
# Needs git. It needs no JDK, and it names no real Stack.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
check="$here/check.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
export MS_KIT_PROJECTS_DIR="$tmp/projects"
export MS_KIT_STACKS_DIR="$tmp/stacks"
# The override of the source checkout of the caller's environment never reaches a case.
unset HARNESS_SOURCE_REPO
mkdir -p "$MS_KIT_PROJECTS_DIR"

# --- Fixture ----------------------------------------------------------------------------------

# put <file> — writes stdin to <file>, creating its folder.
put() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

put "$MS_KIT_STACKS_DIR/stub/manifest.env" <<'EOF'
CONTRACT_VERSION=1
OPTIONAL_OPERATIONS=
SERVICE_ENV_KEYS=
TOOLCHAIN=
EOF
put "$MS_KIT_STACKS_DIR/stub/scripts/check.sh" <<'EOF'
#!/usr/bin/env bash
# The check of the stub: it lists what the changes helper of the kit gives, and passes.
source "$MS_KIT_LIB_DIR/stack.sh"
# show <label> <lines> — prints each line as "stub <label>: <line>", a tab as a space.
show() { [ -z "$2" ] || printf '%s\n' "$2" | tr '\t' ' ' | sed "s/^/stub $1: /"; }
if out="$(changes_files A)"; then show added "$out"; else echo "stub no base: $out"; fi
if out="$(changes_files ACMR)"; then show changed "$out"; fi
if out="$(changes_old_files MDR)"; then show old "$out"; fi
if out="$(changes_commits)"; then echo "stub commits: $(printf '%s' "$out" | grep -c .)"; fi
stack_result check 0
EOF
chmod +x "$MS_KIT_STACKS_DIR/stub/scripts/check.sh"

# git_as_test <args...> — git with a fixed author and no hook or signature of the caller.
git_as_test() {
  git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null "$@"
}

commit() { # commit <repo> <message> — commits every change with that message.
  git_as_test -C "$1" add -A && git_as_test -C "$1" commit -q -m "$2"
}

tpl="$tmp/template"
mkdir -p "$tpl"
# Each file has its own text: git pairs two files with the same text as a rename.
for name in kept changed moved deleted; do
  printf 'the %s file\n' "$name" > "$tpl/$name.txt"
done
printf '*.log\n' > "$tpl/.gitignore"
git_as_test init -q -b main "$tpl"
commit "$tpl" "chore: initial service"
git_as_test -C "$tpl" update-ref refs/remotes/origin/main main
git_as_test -C "$tpl" checkout -q -b feature
printf 'the added file\n' > "$tpl/added.txt"
commit "$tpl" "feat(orders): add the order lookup endpoint

The endpoint returns the name of one order. See
https://example.com/a/very/long/link/that/is/longer/than/seventy-two/characters/in/total"

# new_case <name> — copies the fixture into a new project; prints the repo path.
new_case() {
  local repo="$tmp/cases/$1"
  mkdir -p "$tmp/cases" "$MS_KIT_PROJECTS_DIR/$1"
  cp -Rp "$tpl" "$repo"
  printf 'STACK=stub\nSOURCE_REPO=%s\nDEFAULT_BRANCH=main\n' "$repo" \
    > "$MS_KIT_PROJECTS_DIR/$1/service.env"
  echo "$repo"
}

# --- Assertions -------------------------------------------------------------------------------

out="" got=0
# run <case> — runs check.sh on the case; the output in $out, the exit status in $got.
run() {
  out="$("$check" --project "$1" 2>&1)"; got=$?
}

# expect <case> <exit> <regex>... — the last run exited <exit>, and a line of its output matches
# each regex.
expect() {
  local name="$1" want="$2" re ok=1
  shift 2
  [ "$got" -eq "$want" ] || ok=0
  for re in "$@"; do
    printf '%s\n' "$out" | grep -qE -- "$re" || ok=0
  done
  if [ "$ok" -eq 1 ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s: want exit %s with %s; got %s\n%s\n\n' "$name" "$want" "$*" "$got" "$out"
  fi
}

# expect_no <case> <regex> — no line of the output of the last run matches the regex.
expect_no() {
  if printf '%s\n' "$out" | grep -qE -- "$2"; then
    fail=$((fail + 1))
    printf 'FAIL %s: a line matches "%s"\n%s\n\n' "$1" "$2" "$out"
  else
    pass=$((pass + 1))
  fi
}

# --- The commit check -------------------------------------------------------------------------

new_case clean > /dev/null
run clean
expect "a branch with a good commit passes; a body line with :// is exempt" 0 '^check: passed$'

r=$(new_case scope-and-bang)
echo two >> "$r/kept.txt"
commit "$r" "refactor(orders)!: rename the order lookup"
run scope-and-bang
expect "a header with a scope and a ! passes" 0 '^check: passed$'

r=$(new_case header)
echo two >> "$r/kept.txt"
commit "$r" "Added a property file"
run header
expect "a header that is not <type>: <subject> is CORE-11" 1 '^CORE-11  [0-9a-f]+ "Added a property file"'

r=$(new_case unknown-type)
echo two >> "$r/kept.txt"
commit "$r" "feature: add a property file"
run unknown-type
expect "a type that is not listed is CORE-11" 1 '^CORE-11  '

r=$(new_case subject)
echo two >> "$r/kept.txt"
commit "$r" "feat: Add a property file."
run subject
expect "a subject with an uppercase start and a period is CORE-12, twice" 1 \
  '^CORE-12  .*lowercase' '^CORE-12  .*period'

r=$(new_case long-header)
echo two >> "$r/kept.txt"
commit "$r" "feat: add a property file with a subject that is much longer than the limit"
run long-header
expect "a header longer than HEADER_MAX is CORE-12" 1 '^CORE-12  .*characters \(max 72\)'

r=$(new_case body)
echo two >> "$r/kept.txt"
commit "$r" "feat: add a property file

This body line is much longer than the limit of seventy-two characters, so it fails."
run body
expect "a body line longer than BODY_MAX is CORE-13" 1 '^CORE-13  .*body line 3'

r=$(new_case line-two)
echo two >> "$r/kept.txt"
commit "$r" "feat: add a property file
The second line is not blank."
run line-two
expect "a second line that is not blank is CORE-13" 1 '^CORE-13  .*line 2'

r=$(new_case fixup)
echo two >> "$r/kept.txt"
commit "$r" "fixup! feat(orders): add the order lookup endpoint"
run fixup
expect "a fixup! header is exempt" 0 '^check: passed$'

r=$(new_case revert)
echo two >> "$r/kept.txt"
commit "$r" 'Revert "feat(orders): add the order lookup endpoint"'
run revert
expect "a Revert header is exempt" 0 '^check: passed$'

r=$(new_case merge)
git_as_test -C "$r" checkout -q -b side main
echo two >> "$r/kept.txt"
commit "$r" "feat: change the kept file"
git_as_test -C "$r" checkout -q feature
git_as_test -C "$r" merge -q --no-ff --no-edit -m "Merge branch side" side
run merge
expect "a merge commit is exempt" 0 '^check: passed$'

r=$(new_case conflict-marker)
printf 'x=1\n<<<<<<< HEAD\nx=2\n=======\nx=3\n>>>>>>> other\n' > "$r/changed.txt"
commit "$r" "feat: change a file"
run conflict-marker
expect "a committed conflict marker is CORE-14, with its file and line" 1 \
  '^CORE-14  changed.txt:2: conflict marker' '^CORE-14  changed.txt:4: ' '^CORE-14  changed.txt:6: '

r=$(new_case uncommitted-conflict-marker)
printf 'x=1\n<<<<<<< HEAD\n' > "$r/changed.txt"
run uncommitted-conflict-marker
expect "a conflict marker that is not committed is CORE-14" 1 '^CORE-14  changed.txt:2: '

r=$(new_case untracked-conflict-marker)
printf '>>>>>>> other\n' > "$r/new.txt"
run untracked-conflict-marker
expect "a conflict marker in an untracked file is CORE-14" 1 '^CORE-14  new.txt:1: '

r=$(new_case unchanged-conflict-marker)
printf '<<<<<<< HEAD\n' > "$r/kept.txt"
commit "$r" "chore: keep a marker"
git_as_test -C "$r" update-ref refs/remotes/origin/main HEAD
run unchanged-conflict-marker
expect "a file that the branch does not change is not checked" 0 '^check: passed$'

r=$(new_case setext-underline)
printf 'Orders\n=======\n\nThe orders service.\n' > "$r/README.md"
commit "$r" "docs: add a readme"
run setext-underline
expect "a ======= line outside a conflict block is a Markdown underline" 0 '^check: passed$'

r=$(new_case no-default-branch)
git_as_test -C "$r" update-ref -d refs/remotes/origin/main
run no-default-branch
expect "no origin/<DEFAULT_BRANCH> is could not run, never a pass" 3 \
  '^Commit check: could not run: no origin/main' '^check: could not run: Commit check$'

# --- The changes helper of the kit ------------------------------------------------------------

r=$(new_case changes)
echo two >> "$r/changed.txt"
git_as_test -C "$r" mv moved.txt renamed.txt
git_as_test -C "$r" rm -q deleted.txt
commit "$r" "feat: change, rename and delete files"
printf 'the untracked file\n' > "$r/untracked.txt"
printf 'the ignored file\n' > "$r/ignored.log"
echo three >> "$r/kept.txt"
run changes
expect "changes_files A: the added files, committed and untracked" 0 \
  '^stub added: added.txt$' '^stub added: untracked.txt$'
expect_no "changes_files A: no changed, renamed or ignored file" \
  '^stub added: (changed|renamed|kept|ignored)'
expect "changes_files ACMR: the added, changed and renamed files, committed or not" 0 \
  '^stub changed: added.txt$' '^stub changed: changed.txt$' '^stub changed: renamed.txt$' \
  '^stub changed: kept.txt$' '^stub changed: untracked.txt$'
expect_no "changes_files ACMR: no deleted or ignored file" '^stub changed: (deleted|ignored)'
expect "changes_old_files MDR: the status and the path on the default branch" 0 \
  '^stub old: M changed.txt$' '^stub old: R moved.txt$' '^stub old: D deleted.txt$' \
  '^stub old: M kept.txt$'
expect "changes_commits: the commits after origin/main" 0 '^stub commits: 2$'

run no-default-branch
expect "a changes helper prints the reason when there is no default branch" 3 \
  '^stub no base: no origin/main'

# --- The override of the source checkout --------------------------------------------------------

# The project keeps its SOURCE_REPO, a clean copy. HARNESS_SOURCE_REPO names a second checkout,
# with one more commit and one more file.
new_case override > /dev/null
r="$tmp/cases/override-checkout"
cp -Rp "$tpl" "$r"
printf 'the file of the second checkout\n' > "$r/second.txt"
commit "$r" "Added the second file"
out="$(HARNESS_SOURCE_REPO="override:$r" "$check" --project override 2>&1)"; got=$?
expect "check.sh reads the commits and the changed files of the checkout of the override" 1 \
  '^CORE-11  [0-9a-f]+ "Added the second file"' '^stub commits: 2$' '^stub added: second.txt$'

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
