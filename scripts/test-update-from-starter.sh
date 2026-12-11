#!/usr/bin/env bash
# Tests for update-from-starter.sh, the three-way update of a copy of the starter, at its outer
# seam: the exit status, the report and the tree of the copy.
#
# The test builds throwaway git repositories in a temp folder, with no network: a small starter
# with release tags, each with its release record and its release notes, over three Harness
# versions; and copies made from one release or commit as "Use this template" makes them (one
# first commit, with no history of the starter), each with the changes of an owner, and some with
# tickets. It runs the script of this tree against them. Nothing outside the temp folder is
# written.
#
# Usage: bash scripts/test-update-from-starter.sh
# Needs git and the BSD or GNU tools; runs on bash 3.2.
set -u
here="$(cd "$(dirname "$0")" && pwd -P)"
update="$here/update-from-starter.sh"
SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT
pass=0 fail=0
umask 022

# The test reads no git setting of the person who runs it, and no git variable of the session.
export HOME="$SANDBOX/home" XDG_CONFIG_HOME="$SANDBOX/home/.config"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
mkdir -p "$HOME"

git_q() {
  git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null "$@" > /dev/null 2>&1
}
commit() { git_q -C "$1" add -A && git_q -C "$1" commit -q -m "$2"; }

# put <file> <text>: writes the text with printf (so \n and \000 work), creating its folder.
put() { mkdir -p "$(dirname "$1")" && printf "$2" > "$1"; }

report() {
  if [ "$1" = ok ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$2"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     %s\n' "$2" "$3"
  fi
}

# run_update <args...>: runs the script; output in $out, exit status in $rc.
run_update() { out="$(bash "$update" "$@" 2>&1)"; rc=$?; }

expect_rc() {
  if [ "$rc" = "$1" ]; then report ok "$2"; else report fail "$2" "exit $rc, expected $1: $out"; fi
}
# expect_line <line> <name>: the output has the line, whole.
expect_line() {
  if printf '%s\n' "$out" | grep -qxF -- "$1"; then report ok "$2"
  else report fail "$2" "no line '$1' in: $out"; fi
}
expect_no_line() {
  if printf '%s\n' "$out" | grep -qF -- "$1"; then report fail "$2" "a line has '$1': $out"
  else report ok "$2"; fi
}
# expect_last <line> <name>: the last line of the output.
expect_last() {
  local last; last="$(printf '%s\n' "$out" | tail -n 1)"
  if [ "$last" = "$1" ]; then report ok "$2"
  else report fail "$2" "last line '$last', expected '$1'"; fi
}
# expect_head <text> <name>: the first lines of the output are the lines of the text.
expect_head() {
  local n head; n="$(($(printf '%s\n' "$1" | wc -l)))"
  head="$(printf '%s\n' "$out" | head -n "$n")"
  if [ "$head" = "$1" ]; then report ok "$2"; else report fail "$2" "the output starts with:
$head
--- expected:
$1"; fi
}
# expect_lines <n> <name>: the count of the lines of the report before its last line.
expect_lines() {
  local n; n="$(($(printf '%s\n' "$out" | sed '$d' | grep -c .)))"
  if [ "$n" = "$1" ]; then report ok "$2"; else report fail "$2" "$n lines, expected $1: $out"; fi
}
expect_same() {
  if [ "$1" = "$2" ]; then report ok "$3"; else report fail "$3" "differs:
$1
---
$2"; fi
}
# expect_text <file> <text> <name>: the file is a regular file with this text (printf form).
expect_text() {
  local want; want="$(printf "$2"; printf x)"
  if [ -L "$1" ] || [ ! -f "$1" ]; then report fail "$3" "$1 is not a regular file"
  elif [ "$(cat "$1"; printf x)" = "$want" ]; then report ok "$3"
  else report fail "$3" "$1 holds: $(cat "$1")"; fi
}
expect_exec() {
  if [ ! -L "$1" ] && [ -x "$1" ]; then report ok "$2"
  else report fail "$2" "$1 is not executable"; fi
}
expect_not_exec() {
  if [ -f "$1" ] && [ ! -x "$1" ]; then report ok "$2"
  else report fail "$2" "$1 is executable or missing"; fi
}
# expect_link <path> <target> <name>: the path is a symlink to the target.
expect_link() {
  if [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ]; then report ok "$3"
  else report fail "$3" "$1 is not a symlink to $2"; fi
}
expect_no_path() {
  if [ -e "$1" ] || [ -L "$1" ]; then report fail "$2" "$1 exists"; else report ok "$2"; fi
}

# snapshot <dir>: each path of the tree with its type, its content or link target, and for a
# file the executable bit of its owner, the one bit of the mode that git records.
snapshot() {
  (cd "$1" && find . -name .git -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do
    if [ -L "$p" ]; then printf 'L %s -> %s\n' "$p" "$(readlink "$p")"
    elif [ -d "$p" ]; then printf 'D %s\n' "$p"
    else printf 'F %s %s %s\n' "$p" "$(ls -ld "$p" | cut -c4)" "$(cksum < "$p")"; fi
  done)
}

# notes <dir> <tag> <line>: the release notes of a release in the fixed form, with the line for the
# spec folders of the version before ("accepted" or "not accepted").
notes() {
  local text="# Starter release $2\n\nSpec folders of the version before: $3\n\n"
  text="$text## What changed\n\nRelease $2.\n\n## Update steps by hand\n\n"
  put "$1/docs/releases/$2.md" "${text}This release has no update step by hand.\n"
}

# --- The starter --------------------------------------------------------------------------------

# The default branch: a first commit with no version file (EARLY), a commit before any release
# (PRE: the version file, no release record, no release notes), then the releases v1.0, v1.1
# and v1.2 of Harness version 1, v2.0 and v2.1 of Harness version 2, and v3.0. v1.1 changes each
# kind of path; v1.2 changes two files. v2.0 raises the Harness version and states "not
# accepted"; v3.0 raises it and states "accepted". Each release changes the release record and
# adds its release notes. The tag v2 has another form than a release tag, and is on v2.1.
STARTER="$SANDBOX/starter"
S="$STARTER"
mkdir -p "$S"
git_q -C "$S" init -q
put "$S/README.md" '# Starter\n'
put "$S/taken.txt" 'starter text 1\n'
put "$S/tool.sh" '#!/bin/sh\necho one\n'
put "$S/exec-off.sh" '#!/bin/sh\necho off\n'; chmod +x "$S/exec-off.sh"
put "$S/old/removed.txt" 'stale\n'
put "$S/merge.md" \
  'line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n'
put "$S/clash.md" 'alpha\nbeta\ngamma\ndelta\nepsilon\n'
put "$S/target-removes.md" 'target removes this\n'
put "$S/copy-removes.md" 'copy removes this\n'
put "$S/image.bin" 'BIN\000one\n'
put "$S/typed.txt" 'a plain file\n'
ln -s taken.txt "$S/link"
ln -s README.md "$S/link-taken"
put "$S/stack-x/a.md" 'a\n'
put "$S/stack-x/sub/b.md" 'b\n'
put "$S/docs/guide.md" 'guide 1\n'
put "$S/same.md" 'same 1\n'
put "$S/owner.md" 'owner 1\n'
put "$S/mode-a.sh" '#!/bin/sh\necho a\n'
put "$S/mode-b.sh" '#!/bin/sh\necho b\n'
put "$S/file-to-dir" 'a file\n'
put "$S/starter-typed.txt" 'the starter makes this a symlink\n'
commit "$S" "Before the version file"
EARLY="$(git -C "$S" rev-parse HEAD)"
put "$S/HARNESS_VERSION" '1\n'
commit "$S" "Before the first release"
PRE="$(git -C "$S" rev-parse HEAD)"

put "$S/STARTER_RELEASE" 'v1.0\n'
notes "$S" v1.0 accepted
commit "$S" "v1.0" && git_q -C "$S" tag v1.0

put "$S/STARTER_RELEASE" 'v1.1\n'
notes "$S" v1.1 accepted
put "$S/taken.txt" 'starter text 2\n'
put "$S/tool.sh" '#!/bin/sh\necho two\n'; chmod +x "$S/tool.sh"
chmod -x "$S/exec-off.sh"
put "$S/new/dir/file.md" 'new file\n'
put "$S/new/dir/run.sh" '#!/bin/sh\necho run\n'; chmod +x "$S/new/dir/run.sh"
ln -s new/dir/file.md "$S/newlink"
rm -r "$S/old"
put "$S/merge.md" \
  'line 1\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8 starter\nline 9\nline 10\n'
put "$S/clash.md" 'alpha\nbeta\ngamma starter\ndelta\nepsilon\n'
rm "$S/target-removes.md"
put "$S/copy-removes.md" 'copy removes this, the starter changed it\n'
put "$S/both-added.md" 'starter text\n'
put "$S/both-added-same.md" 'added by both\n'
put "$S/image.bin" 'BIN\000two\n'
put "$S/typed.txt" 'a plain file, changed\n'
rm "$S/link" && ln -s README.md "$S/link"
rm "$S/link-taken" && ln -s taken.txt "$S/link-taken"
put "$S/stack-x/sub/b.md" 'b 2\n'
put "$S/stack-x/c.md" 'c\n'
put "$S/docs/guide.md" 'guide 2\n'
put "$S/same.md" 'same 2\n'
chmod +x "$S/mode-a.sh"
put "$S/mode-b.sh" '#!/bin/sh\necho b two\n'
rm "$S/file-to-dir" && put "$S/file-to-dir/inner.md" 'inner\n'
rm "$S/starter-typed.txt" && ln -s README.md "$S/starter-typed.txt"
commit "$S" "v1.1" && git_q -C "$S" tag v1.1

put "$S/STARTER_RELEASE" 'v1.2\n'
notes "$S" v1.2 accepted
put "$S/README.md" '# Starter\n\nRelease 1.2.\n'
commit "$S" "v1.2" && git_q -C "$S" tag v1.2

put "$S/STARTER_RELEASE" 'v2.0\n'
put "$S/HARNESS_VERSION" '2\n'
notes "$S" v2.0 'not accepted'
put "$S/v2.md" 'version 2\n'
commit "$S" "v2.0" && git_q -C "$S" tag v2.0

put "$S/STARTER_RELEASE" 'v2.1\n'
notes "$S" v2.1 accepted
commit "$S" "v2.1" && git_q -C "$S" tag v2.1 && git_q -C "$S" tag v2

put "$S/STARTER_RELEASE" 'v3.0\n'
put "$S/HARNESS_VERSION" '3\n'
notes "$S" v3.0 accepted
commit "$S" "v3.0" && git_q -C "$S" tag v3.0

if [ "$(git -C "$S" tag | tr '\n' ' ')" = "v1.0 v1.1 v1.2 v2 v2.0 v2.1 v3.0 " ]; then
  report ok "the starter has the tags v1.0, v1.1, v1.2, v2, v2.0, v2.1 and v3.0"
else
  report fail "the starter has the tags v1.0, v1.1, v1.2, v2, v2.0, v2.1 and v3.0" \
    "$(git -C "$S" tag)"
fi

# --- The copies ---------------------------------------------------------------------------------

# A folder outside each copy: the targets of the owner's symlinks. The script never writes here.
OUTSIDE="$SANDBOX/outside"
put "$OUTSIDE/docs/guide.md" 'the owner guide\n'
put "$OUTSIDE/typed-target.txt" 'outside text\n'

# make_copy <dir> <revision> [<starter>]: a copy as "Use this template" makes it: the tree of
# the revision of the starter (default: $STARTER), with one first commit and no history of the
# starter. It gets a project folder and a file of the owner, which the starter does not have.
make_copy() {
  rm -rf "$1" && mkdir -p "$1"
  git -C "${3:-$STARTER}" archive "$2" | tar -x -C "$1"
  git_q -C "$1" init -q
  commit "$1" "Initial commit"
  put "$1/projects/billing/AGENTS.md" '# billing\n'
  put "$1/own-notes.md" 'the notes of the owner\n'
  commit "$1" "Add a project and notes"
}

# make_owner_copy <dir>: a copy of v1.0 with each change of an owner that the cases need.
make_owner_copy() {
  local c="$1"
  make_copy "$c" v1.0
  put "$c/merge.md" \
    'line 1\nline 2 owner\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\n'
  put "$c/clash.md" 'alpha\nbeta\ngamma owner\ndelta\nepsilon\n'
  put "$c/target-removes.md" 'target removes this, the owner changed it\n'
  rm "$c/copy-removes.md"
  put "$c/both-added.md" 'owner text\n'
  put "$c/both-added-same.md" 'added by both\n'
  put "$c/image.bin" 'BIN\000owner\n'
  rm "$c/typed.txt" && ln -s "$OUTSIDE/typed-target.txt" "$c/typed.txt"
  rm "$c/link" && ln -s merge.md "$c/link"
  rm -r "$c/stack-x"
  rm -r "$c/docs" && ln -s "$OUTSIDE/docs" "$c/docs"
  put "$c/same.md" 'same 2\n'
  put "$c/owner.md" 'owner 2\n'
  put "$c/mode-a.sh" '#!/bin/sh\necho a owner\n'
  chmod +x "$c/mode-b.sh"
  put "$c/starter-typed.txt" 'the owner changed this\n'
  commit "$c" "The changes of the owner"
}

# --- Usage errors -------------------------------------------------------------------------------

COPY="$SANDBOX/copy-usage"
make_copy "$COPY" v1.0
before="$(snapshot "$COPY")"
run_update
expect_rc 2 "no argument is a usage error"
expect_last "update: usage error: --starter is missing" "the result line names the missing argument"
run_update --starter "$STARTER" --from v1.0 --to v1.1
expect_rc 2 "no --copy is a usage error"
expect_last "update: usage error: --copy is missing" "the result line names --copy"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to
expect_rc 2 "an option with no value is a usage error"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1 --fast
expect_rc 2 "an unknown argument is a usage error"
expect_last "update: usage error: unknown argument '--fast'" \
  "the result line names the unknown argument"
run_update --starter "$SANDBOX/outside" --copy "$COPY" --from v1.0 --to v1.1
expect_rc 2 "a starter that is not a git repository is a usage error"
run_update --starter "$STARTER" --copy "$SANDBOX/no-such-copy" --from v1.0 --to v1.1
expect_rc 2 "a copy that is not a folder is a usage error"
run_update --starter "$STARTER" --copy "$COPY" --from v0.9 --to v1.1
expect_rc 2 "a from-release that the starter does not have is a usage error"
expect_last "update: usage error: the starter has no release or commit 'v0.9'" \
  "the result line names the from-release"
mkdir -p "$SANDBOX/not-a-repo"
run_update --starter "$STARTER" --copy "$SANDBOX/not-a-repo" --to v1.1
expect_rc 2 "a copy that is not a git repository is a usage error"
expect_last \
  "update: usage error: the copy '$SANDBOX/not-a-repo' is not the root of a git work tree" \
  "the result line names the copy that is not a git repository"
run_update --starter "$STARTER" --copy "$COPY/projects" --to v1.1
expect_rc 2 "a folder below the root of the copy is a usage error"
expect_last "update: usage error: the copy '$COPY/projects' is not the root of a git work tree" \
  "the result line names the folder below the root of the copy"
expect_same "$before" "$(snapshot "$COPY")" "a usage error writes nothing"

# --- The target ---------------------------------------------------------------------------------

# The target is a release tag of the starter that is newer than the from-release.
COPY="$SANDBOX/copy-older"
make_copy "$COPY" v1.1
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "a target equal to the from-release: exit 2"
expect_last "update: usage error: the target v1.1 is not newer than the from-release v1.1" \
  "a target equal to the from-release: the result line"
run_update --starter "$STARTER" --copy "$COPY" --to v1.0
expect_rc 2 "a target older than the from-release: exit 2"
expect_last "update: usage error: the target v1.0 is not newer than the from-release v1.1" \
  "a target older than the from-release: the result line"
for to in v2 "$PRE" v9.0; do
  run_update --starter "$STARTER" --copy "$COPY" --to "$to"
  expect_rc 2 "a target '$to' that is not a release tag of the starter: exit 2"
  expect_last \
    "update: usage error: the target '$to' is not a release tag of the starter: a tag v<H>.<N>" \
    "a target '$to' that is not a release tag of the starter: the result line"
done
run_update --starter "$STARTER" --copy "$COPY" --to v1.0 --plan
expect_rc 2 "a target that is not newer, in the plan mode: exit 2"
expect_same "$before" "$(snapshot "$COPY")" \
  "a target that is not newer, or not a release tag: no write"

# --- The copy equals the base: the copy takes the target ------------------------------------------

# The copy states its release in its release record, so the call names no from-release.
COPY="$SANDBOX/copy-clean"
make_copy "$COPY" v1.0
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 0 "a copy equal to the base: exit 0"
for line in "added both-added-same.md" "added both-added.md" "added file-to-dir/inner.md" \
  "added new/dir/file.md" "added new/dir/run.sh" "added newlink" "added stack-x/c.md" \
  "added docs/releases/v1.1.md" "taken STARTER_RELEASE" "taken clash.md" "taken copy-removes.md" \
  "taken docs/guide.md" "taken exec-off.sh" "taken image.bin" "taken link" "taken link-taken" \
  "taken merge.md" "taken mode-a.sh" "taken mode-b.sh" "taken same.md" "taken stack-x/sub/b.md" \
  "taken taken.txt" "taken tool.sh" "taken typed.txt" "taken starter-typed.txt" \
  "removed file-to-dir" "removed old/removed.txt" "removed target-removes.md"; do
  expect_line "$line" "a copy equal to the base: the line '$line'"
done
expect_head "release v1.1 accepted" \
  "a copy equal to the base: the report starts with the release of the range"
expect_lines 29 "a copy equal to the base: one line for the release and one for each changed path"
expect_last \
  "update: from v1.0 to v1.1: added 8, taken 17, removed 3, merged 0, conflict 0, skipped 0" \
  "a copy equal to the base: the last line"
REF="$SANDBOX/ref-v1.1"
make_copy "$REF" v1.1
expect_same "$(snapshot "$REF")" "$(snapshot "$COPY")" \
  "a copy equal to the base: the tree equals the target, with the owner's project and notes"
expect_text "$COPY/taken.txt" 'starter text 2\n' "a taken file has the content of the target"
expect_exec "$COPY/tool.sh" "a taken file gets the executable bit of the target"
expect_not_exec "$COPY/exec-off.sh" "a taken file loses the executable bit that the target dropped"
expect_exec "$COPY/new/dir/run.sh" "an added file has the executable bit of the target"
expect_link "$COPY/newlink" new/dir/file.md "an added symlink is a symlink"
expect_link "$COPY/link-taken" taken.txt "a taken symlink is a symlink to the target of the target"
expect_link "$COPY/starter-typed.txt" README.md "a file that the target made a symlink is a symlink"
expect_no_path "$COPY/old" "the folder of a removed file goes when it is empty"
expect_text "$COPY/file-to-dir/inner.md" 'inner\n' \
  "a file that the target made a folder is a folder"
expect_text "$COPY/STARTER_RELEASE" 'v1.1\n' "the release record takes the target"

# The next update starts from the release record that the first update wrote, after a commit.
commit "$COPY" "Update to v1.1"
run_update --starter "$STARTER" --copy "$COPY" --to v1.2
expect_rc 0 "the next update of the same copy: exit 0"
expect_line "taken STARTER_RELEASE" "the next update takes the release record"
expect_line "taken README.md" "the next update takes the changed file"
expect_line "added docs/releases/v1.2.md" "the next update adds the release notes of the target"
expect_last \
  "update: from v1.1 to v1.2: added 1, taken 2, removed 0, merged 0, conflict 0, skipped 0" \
  "the next update: the last line"
expect_text "$COPY/STARTER_RELEASE" 'v1.2\n' "the release record names the newer target"

# --- The releases in the range -----------------------------------------------------------------

# The report starts with one line for each release in the range, in the order of the releases,
# with its line for the spec folders of the version before, from the release notes of the target.
COPY="$SANDBOX/copy-range"
make_copy "$COPY" v1.0
run_update --starter "$STARTER" --copy "$COPY" --to v1.2
expect_rc 0 "an update across two releases: exit 0"
expect_head "release v1.1 accepted
release v1.2 accepted" \
  "an update across two releases: one line for each release, in their order, first"
expect_last \
  "update: from v1.0 to v1.2: added 9, taken 18, removed 3, merged 0, conflict 0, skipped 0" \
  "an update across two releases: the last line"

# --- Uncommitted changes -----------------------------------------------------------------------

# The copy has uncommitted changes or untracked files in a path that git tracks in the base or in
# the target: the script stops before any write. A path that only the copy has does not count.
COPY="$SANDBOX/copy-dirty"
make_copy "$COPY" v1.0
dirty_line() {
  local paths="paths"; [ "$1" != 1 ] || paths="path"
  echo "update: usage error: the copy has uncommitted changes or untracked files in $1 $paths" \
    "that the update compares (first: $2): commit or remove them before the update"
}
put "$COPY/README.md" '# Starter, changed\n'
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "an uncommitted change in a path that the release does not change: exit 2"
expect_last "$(dirty_line 1 README.md)" "an uncommitted change: the result line names the path"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1 --plan
expect_rc 2 "an uncommitted change, in the plan mode: exit 2"
expect_same "$before" "$(snapshot "$COPY")" "an uncommitted change: no write"
put "$COPY/new/dir/file.md" 'the owner wrote this\n'
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "an untracked file in a path that the target adds: exit 2"
expect_last "$(dirty_line 2 README.md)" "two such paths: the result line counts them"
git_q -C "$COPY" checkout -- README.md
rm -r "$COPY/new"
put "$COPY/taken.txt" 'staged by the owner\n'
git_q -C "$COPY" add taken.txt
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "a staged change: exit 2"
expect_last "$(dirty_line 1 taken.txt)" "a staged change: the result line names the path"
git_q -C "$COPY" reset -q --hard
rm "$COPY/owner.md"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "an uncommitted removal: exit 2"
expect_last "$(dirty_line 1 owner.md)" "an uncommitted removal: the result line names the path"
git_q -C "$COPY" checkout -- owner.md
put "$COPY/own-draft.md" 'a draft of the owner\n'
put "$COPY/projects/billing/draft.md" 'a draft of the owner\n'
put "$COPY/own-notes.md" 'the notes of the owner, changed\n'
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 0 "changes in paths that only the copy has: the update runs, exit 0"
expect_text "$COPY/own-draft.md" 'a draft of the owner\n' "an untracked file of the owner stays"

# --- The range rule and the default target -------------------------------------------------------

# An update crosses at most one raise of the Harness version: v2.0 and v3.0 are raises. With no
# target, the target is the newest release that the range rule permits.
COPY="$SANDBOX/copy-raises"
make_copy "$COPY" v1.2
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --to v3.0
expect_rc 2 "a range across two raises: exit 2"
want="update: usage error: the range from v1.2 to v3.0 crosses more than one raise of the Harness"
want="$want version (v2.0, v3.0): an update crosses at most one; the newest target that the range"
expect_last "$want rule permits is v2.1" \
  "a range across two raises: the result line names the raises and the newest target it permits"
run_update --starter "$STARTER" --copy "$COPY" --to v3.0 --plan
expect_rc 2 "a range across two raises, in the plan mode: exit 2"
expect_same "$before" "$(snapshot "$COPY")" "a range across two raises: no write"

run_update --starter "$STARTER" --copy "$COPY"
expect_rc 0 "no target: exit 0"
expect_head "release v2.0 not accepted
release v2.1 accepted" "no target: the target is the newest release before the second raise"
for line in "taken STARTER_RELEASE" "taken HARNESS_VERSION" "added v2.md" \
  "added docs/releases/v2.0.md" "added docs/releases/v2.1.md"; do
  expect_line "$line" "no target: the line '$line'"
done
expect_last \
  "update: from v1.2 to v2.1: added 3, taken 2, removed 0, merged 0, conflict 0, skipped 0" \
  "no target: the last line names the default target"
expect_text "$COPY/STARTER_RELEASE" 'v2.1\n' "no target: the record names the default target"

commit "$COPY" "Update to v2.1"
run_update --starter "$STARTER" --copy "$COPY"
expect_rc 0 "no target, one raise ahead: exit 0"
expect_head "release v3.0 accepted" "no target, one raise ahead: the target is the newest release"
expect_last \
  "update: from v2.1 to v3.0: added 1, taken 2, removed 0, merged 0, conflict 0, skipped 0" \
  "no target, one raise ahead: the last line"

commit "$COPY" "Update to v3.0"
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY"
expect_rc 2 "no target, and no newer release: exit 2"
expect_last "update: usage error: no release of the starter is newer than v3.0" \
  "no target, and no newer release: the result line"
expect_same "$before" "$(snapshot "$COPY")" "no target, and no newer release: no write"

# --- The spec folders of the version before ---------------------------------------------------

# ticket <file> <status line>: a ticket file with this Status line (printf form).
ticket() { put "$1" "# A ticket\n\n$2\n\nThe work.\n"; }

# v2.0 states "not accepted". A copy with an open spec folder stops before any write: a spec
# folder, at the root or in a project folder, with a ticket that has no terminal state.
COPY="$SANDBOX/copy-open"
make_copy "$COPY" v1.2
put "$COPY/.scratch/feature/spec.md" '# Spec\n\nStatus: open\n'
ticket "$COPY/.scratch/feature/issues/01-first.md" 'Status: ready-for-agent'
ticket "$COPY/.scratch/feature/issues/02-second.md" 'Status: done — commit abc123'
ticket "$COPY/.scratch/closed/issues/01-only.md" '**Status:** done — commit abc123'
put "$COPY/.scratch/no-tickets/spec.md" '# Spec\n\nStatus: open\n'
ticket "$COPY/.scratch/deep/issues/later/01-later.md" 'Status: ready-for-human'
ticket "$COPY/projects/billing/.scratch/refunds/issues/01-schema.md" '**Status:** needs-triage'
ticket "$COPY/projects/billing/.scratch/old/issues/01-gone.md" 'Status: `wontfix` — not needed'
put "$COPY/projects/billing/.scratch/old/issues/notes.txt" 'Status: open\n'
commit "$COPY" "The tickets of the owner"
before="$(snapshot "$COPY")"
stop_report="release v2.0 not accepted
open .scratch/deep/
open .scratch/feature/
open projects/billing/.scratch/refunds/
update: stopped: a release in the range does not accept the spec folders of the version before"
stop_report="$stop_report (v2.0), and the copy has 3 open spec folders: complete or cancel each"
stop_report="$stop_report one before the update"
run_update --starter "$STARTER" --copy "$COPY" --to v2.0
expect_rc 1 "a release with 'not accepted' and open spec folders: exit 1"
expect_same "$stop_report" "$out" \
  "a release with 'not accepted' and open spec folders: the report lists each open spec folder"
run_update --starter "$STARTER" --copy "$COPY" --to v2.0 --plan
expect_rc 1 "a release with 'not accepted' and open spec folders, in the plan mode: exit 1"
expect_same "$stop_report" "$out" "the plan mode stops with the same report"
run_update --starter "$STARTER" --copy "$COPY"
expect_rc 1 "no target, a release with 'not accepted' and open spec folders: exit 1"
expect_head "release v2.0 not accepted
release v2.1 accepted
open .scratch/deep/" "no target: the report gives the releases, then the open spec folders"
expect_same "$before" "$(snapshot "$COPY")" "open spec folders: no write"

# Each ticket has a terminal state: the update runs, and changes no ticket.
ticket "$COPY/.scratch/feature/issues/01-first.md" 'Status: done — commit def456'
ticket "$COPY/.scratch/deep/issues/later/01-later.md" 'Status: wontfix — moved'
ticket "$COPY/projects/billing/.scratch/refunds/issues/01-schema.md" '**Status:** done'
commit "$COPY" "The tickets are done"
run_update --starter "$STARTER" --copy "$COPY" --to v2.0
expect_rc 0 "a release with 'not accepted' and each ticket done: exit 0"
expect_head "release v2.0 not accepted" "each ticket done: the report starts with the release"
expect_no_line "open " "each ticket done: no open spec folder"
expect_last \
  "update: from v1.2 to v2.0: added 2, taken 2, removed 0, merged 0, conflict 0, skipped 0" \
  "each ticket done: the last line"
expect_text "$COPY/.scratch/feature/issues/01-first.md" \
  '# A ticket\n\nStatus: done — commit def456\n\nThe work.\n' \
  "each ticket done: the update changes no ticket"

# With no release that states "not accepted" in the range, an open ticket does not stop the update.
COPY="$SANDBOX/copy-open-accepted"
make_copy "$COPY" v1.0
ticket "$COPY/.scratch/feature/issues/01-first.md" 'Status: ready-for-agent'
commit "$COPY" "An open ticket"
run_update --starter "$STARTER" --copy "$COPY" --to v1.2
expect_rc 0 "an open spec folder and only 'accepted' in the range: exit 0"
expect_no_line "open " "only 'accepted' in the range: no open spec folder in the report"

# --- A copy with no release record ---------------------------------------------------------------

# A copy made from a commit of the starter before the first release has no release record. The
# call names the from-release: a release tag or a commit of the starter.
COPY="$SANDBOX/copy-norecord"
make_copy "$COPY" "$PRE"
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "a copy with no release record and no from-release: exit 2"
want="update: usage error: the copy has no release record STARTER_RELEASE: name the release or the"
expect_last "$want commit of the starter that the copy came from with --from" \
  "a copy with no release record and no from-release: the result line"
expect_same "$before" "$(snapshot "$COPY")" \
  "a copy with no release record and no from-release: no write"
run_update --starter "$STARTER" --copy "$COPY" --from "$PRE" --to v1.1
expect_rc 0 "a copy with no release record and a commit as the from-release: exit 0"
expect_head "release v1.0 accepted
release v1.1 accepted" "a commit as the from-release: the range holds each release after the commit"
for line in "added STARTER_RELEASE" "added docs/releases/v1.0.md" "added docs/releases/v1.1.md" \
  "taken taken.txt" "removed old/removed.txt"; do
  expect_line "$line" "a commit as the from-release: the line '$line'"
done
expect_last \
  "update: from $PRE to v1.1: added 10, taken 16, removed 3, merged 0, conflict 0, skipped 0" \
  "a commit as the from-release: the last line names the commit"
expect_same "$(snapshot "$REF")" "$(snapshot "$COPY")" \
  "a commit as the from-release: the tree equals the target, with the owner's project and notes"
expect_text "$COPY/STARTER_RELEASE" 'v1.1\n' \
  "a copy with no release record gets the record of the target"

# With a commit as the from-release and no target, the releases after the commit count; the version
# file of the commit states Harness version 1, so v1.0 is no raise, v2.0 is one, and v3.0 a second.
COPY="$SANDBOX/copy-norecord-default"
make_copy "$COPY" "$PRE"
run_update --starter "$STARTER" --copy "$COPY" --from "$PRE" --plan
expect_rc 0 "a commit as the from-release and no target: exit 0"
expect_head "release v1.0 accepted
release v1.1 accepted
release v1.2 accepted
release v2.0 not accepted
release v2.1 accepted" "a commit as the from-release and no target: the target is v2.1"

# The version file of the commit gives the Harness version of the base: a commit with version 1,
# here the commit of v1.2, makes v2.0 a raise, so the default target stops before v3.0. The copy
# removed its record, so the record is a conflict.
COPY="$SANDBOX/copy-norecord-version"
make_copy "$COPY" v1.2
rm "$COPY/STARTER_RELEASE" && commit "$COPY" "No release record"
run_update --starter "$STARTER" --copy "$COPY" --from "$(git -C "$STARTER" rev-parse v1.2)" --plan
expect_rc 1 "the commit of v1.2 as the from-release and no target: exit 1, the record is a conflict"
expect_head "release v2.0 not accepted
release v2.1 accepted
taken HARNESS_VERSION" \
  "the commit of v1.2 as the from-release: the releases after it, up to the target v2.1"
expect_line "conflict STARTER_RELEASE removed-in-copy" \
  "the copy with no record: the record is a conflict"
want="update: from $(git -C "$STARTER" rev-parse v1.2) to v2.1: added 3, taken 1, removed 0,"
expect_last "$want merged 0, conflict 1, skipped 0" \
  "the version file of the commit gives the Harness version of the base"

# A commit with no version file has no Harness version: the first release after it does not raise.
COPY="$SANDBOX/copy-early"
make_copy "$COPY" "$EARLY"
run_update --starter "$STARTER" --copy "$COPY" --from "$EARLY" --plan
expect_rc 0 "a commit with no version file as the from-release: exit 0"
expect_head "release v1.0 accepted
release v1.1 accepted
release v1.2 accepted
release v2.0 not accepted
release v2.1 accepted
added HARNESS_VERSION" "a commit with no version file: v1.0 does not raise, so the target is v2.1"

run_update --starter "$STARTER" --copy "$COPY" --from v0.9 --to v1.1
expect_rc 2 "a copy with no release record and an unknown from-release: exit 2"
expect_last "update: usage error: the starter has no release or commit 'v0.9'" \
  "a copy with no release record and an unknown from-release: the result line"

# --- The release record and the from-release ----------------------------------------------------

# set_record <copy> <text>: the copy commits a release record with this text (printf form).
set_record() { put "$1/STARTER_RELEASE" "$2" && commit "$1" "The record $2"; }

COPY="$SANDBOX/copy-record"
make_copy "$COPY" v1.0
set_record "$COPY" 'v1.9\n'
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 2 "a release record that names a release the starter does not have: exit 2"
want="update: usage error: the starter has no release v1.9, the release of the record"
expect_last "$want STARTER_RELEASE of the copy" \
  "a release record that names a release the starter does not have: the result line"
expect_same "$before" "$(snapshot "$COPY")" "an unknown release in the record: no write"
for text in 'latest\n' 'v1.0' 'v1.0 \n' 'v1.0\nv1.1\n'; do
  set_record "$COPY" "$text"
  run_update --starter "$STARTER" --copy "$COPY" --to v1.1
  expect_rc 2 "a release record '$text': exit 2"
  want="update: usage error: the release record STARTER_RELEASE of the copy is not one line with"
  expect_last "$want one tag v<H>.<N> and one newline at the end" \
    "a release record '$text': the result line"
done

COPY="$SANDBOX/copy-from"
make_copy "$COPY" v1.0
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --from v1.1 --to v1.2
expect_rc 2 "a from-release that differs from the release record: exit 2"
want="update: usage error: --from names 'v1.1', and the release record STARTER_RELEASE of the copy"
expect_last "$want names v1.0: give --from only for a copy with no record" \
  "a from-release that differs from the release record: the result line"
run_update --starter "$STARTER" --copy "$COPY" --from "$PRE" --to v1.2
expect_rc 2 "a commit as the from-release of a copy with a record: exit 2"
expect_same "$before" "$(snapshot "$COPY")" "a from-release that differs from the record: no write"
run_update --starter "$STARTER" --copy "$COPY" --from "$(git -C "$STARTER" rev-parse v1.0)" \
  --to v1.1
expect_rc 0 "a from-release that names the commit of the release of the record: exit 0"
expect_last \
  "update: from v1.0 to v1.1: added 8, taken 17, removed 3, merged 0, conflict 0, skipped 0" \
  "a from-release that names the commit of the record: the last line names the record's release"

# --- The copy equals the target -----------------------------------------------------------------

# A copy of v1.1 whose release record names v1.0: each path but the record equals the target.
COPY="$SANDBOX/copy-target"
make_copy "$COPY" v1.1
set_record "$COPY" 'v1.0\n'
run_update --starter "$STARTER" --copy "$COPY" --to v1.1
expect_rc 0 "a copy equal to the target: exit 0"
expect_lines 2 \
  "a copy equal to the target: the line of the release, and one path line for the record"
expect_line "taken STARTER_RELEASE" \
  "a copy equal to the target: the record that names the base is taken"
expect_last \
  "update: from v1.0 to v1.1: added 0, taken 1, removed 0, merged 0, conflict 0, skipped 0" \
  "a copy equal to the target: the last line"
expect_same "$(snapshot "$REF")" "$(snapshot "$COPY")" "a copy equal to the target: no other change"

# --- Each side changed: merges, conflicts and removed folders -------------------------------------

COPY="$SANDBOX/copy-owner"
make_owner_copy "$COPY"
outside_before="$(snapshot "$OUTSIDE")"
own_before="$(cat "$COPY/projects/billing/AGENTS.md" "$COPY/own-notes.md")"
image_before="$(cksum < "$COPY/image.bin")"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1
owner_report="$out"
expect_rc 1 "a conflict remains: exit 1"
for line in "taken STARTER_RELEASE" "taken taken.txt" "taken tool.sh" "taken exec-off.sh" \
  "taken link-taken" "added new/dir/file.md" "added new/dir/run.sh" "added newlink" \
  "added file-to-dir/inner.md" "removed old/removed.txt" "removed file-to-dir" "merged merge.md" \
  "merged mode-a.sh" "merged mode-b.sh" "conflict clash.md content" \
  "conflict target-removes.md removed-in-target" "conflict copy-removes.md removed-in-copy" \
  "conflict both-added.md both-added" "conflict image.bin binary" "conflict typed.txt type" \
  "conflict link symlink" "conflict starter-typed.txt type" "conflict docs type" \
  "skipped stack-x/"; do
  expect_line "$line" "the update of an owner's copy: the line '$line'"
done
expect_lines 25 \
  "the update of an owner's copy: one line for the release, and one for each path in the report"
expect_last \
  "update: from v1.0 to v1.1: added 4, taken 5, removed 2, merged 3, conflict 9, skipped 1" \
  "the update of an owner's copy: the last line"
expect_no_line "same.md" "a path that both sides changed in the same way has no line"
expect_no_line "owner.md" "a path that only the copy changed has no line"

want='line 1\nline 2 owner\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8 starter\n'
expect_text "$COPY/merge.md" "${want}line 9\nline 10\n" \
  "changes of both sides in different lines are merged"
want='alpha\nbeta\n<<<<<<< copy\ngamma owner\n||||||| starter v1.0\ngamma\n=======\n'
expect_text "$COPY/clash.md" "${want}gamma starter\n>>>>>>> starter v1.1\ndelta\nepsilon\n" \
  "changes of both sides in the same line give the markers in diff3 form, with the labels"
expect_text "$COPY/target-removes.md" 'target removes this, the owner changed it\n' \
  "a file that the target removed and the copy changed stays as it is"
expect_no_path "$COPY/copy-removes.md" \
  "a file that the copy removed and the target changed stays removed"
expect_text "$COPY/both-added.md" 'owner text\n' "a file that both added stays as the copy has it"
expect_text "$COPY/both-added-same.md" 'added by both\n' \
  "a file that both added in the same way stays"
expect_same "$image_before" "$(cksum < "$COPY/image.bin")" "a file that is not text stays as it is"
expect_link "$COPY/typed.txt" "$OUTSIDE/typed-target.txt" \
  "a path that the copy made a symlink stays as it is"
expect_text "$COPY/starter-typed.txt" 'the owner changed this\n' \
  "a file that the target made a symlink and the copy changed stays as it is"
expect_link "$COPY/link" merge.md "a symlink that both sides changed stays as it is"
expect_link "$COPY/docs" "$OUTSIDE/docs" "a folder that the copy made a symlink stays a symlink"
expect_same "$outside_before" "$(snapshot "$OUTSIDE")" "the script follows no symlink of the copy"
expect_no_path "$COPY/stack-x" "a folder that the copy removed stays removed"
expect_text "$COPY/same.md" 'same 2\n' "a file that both changed in the same way keeps its content"
expect_text "$COPY/owner.md" 'owner 2\n' "a file that only the copy changed keeps its content"
expect_text "$COPY/mode-a.sh" '#!/bin/sh\necho a owner\n' \
  "the content that only the copy changed stays, also when the target changed the mode"
expect_exec "$COPY/mode-a.sh" "the executable bit that only the target changed is taken"
expect_text "$COPY/mode-b.sh" '#!/bin/sh\necho b two\n' \
  "the content that only the target changed is taken, also when the copy changed the mode"
expect_exec "$COPY/mode-b.sh" "the executable bit that only the copy changed stays"
expect_text "$COPY/taken.txt" 'starter text 2\n' "a file that only the starter changed is taken"
expect_exec "$COPY/tool.sh" \
  "a file that only the starter changed gets the executable bit of the target"
expect_link "$COPY/newlink" new/dir/file.md "a new symlink is added as a symlink"
expect_no_path "$COPY/old/removed.txt" \
  "a file that the starter removed and the copy did not change is removed"
expect_text "$COPY/STARTER_RELEASE" 'v1.1\n' \
  "the release record that the copy did not edit takes the target"
expect_same "$own_before" "$(cat "$COPY/projects/billing/AGENTS.md" "$COPY/own-notes.md")" \
  "a project folder and a file that only the copy has do not change"
if git -C "$COPY" status --porcelain | grep -q 'projects/\|own-notes'; then
  report fail "git sees no change of the project folder and of the notes" \
    "$(git -C "$COPY" status --porcelain)"
else
  report ok "git sees no change of the project folder and of the notes"
fi

# --- A folder that the target makes a file, and a file that it makes a folder -------------------

# The release v1.4 of a clone of the starter changes the type of paths that v1.3 adds: each
# folder fold* becomes a file or a symlink, the file file-dir.txt becomes a folder, and the
# symlink link-dir to the folder linked/ becomes a folder with the file that linked/ holds.
TYPED="$SANDBOX/starter-typed"
git_q clone -q "$STARTER" "$TYPED"
git_q -C "$TYPED" checkout -q v1.2
put "$TYPED/fold/a.md" 'a\n'
put "$TYPED/fold/sub/b.md" 'b\n'
put "$TYPED/fold-draft/a.md" 'a\n'
put "$TYPED/fold-extra/a.md" 'a\n'
put "$TYPED/fold-link/a.md" 'a\n'
put "$TYPED/fold-owned/a.md" 'a\n'
put "$TYPED/fold-owned/b.md" 'b\n'
put "$TYPED/file-dir.txt" 'a file\n'
put "$TYPED/linked/inner.md" 'inner\n'
ln -s linked "$TYPED/link-dir"
put "$TYPED/STARTER_RELEASE" 'v1.3\n'
notes "$TYPED" v1.3 accepted
commit "$TYPED" "v1.3: paths that v1.4 gives another type" && git_q -C "$TYPED" tag v1.3
for f in fold fold-draft fold-extra fold-owned; do
  rm -r "${TYPED:?}/$f" && put "$TYPED/$f" 'now a file\n'
done
rm -r "$TYPED/fold-link" && ln -s README.md "$TYPED/fold-link"
rm "$TYPED/file-dir.txt" && put "$TYPED/file-dir.txt/inner.md" 'inner\n'
rm "$TYPED/link-dir" && put "$TYPED/link-dir/inner.md" 'inner\n'
put "$TYPED/STARTER_RELEASE" 'v1.4\n'
notes "$TYPED" v1.4 accepted
commit "$TYPED" "v1.4: each path of v1.3 gets another type" && git_q -C "$TYPED" tag v1.4

# A copy that changed nothing below a folder takes the target: the file or the symlink in the
# place of the folder, and each path below the folder goes. A symlink of the copy that the
# target makes a folder is removed, and is not followed.
COPY="$SANDBOX/copy-typed"
make_copy "$COPY" v1.3 "$TYPED"
linked_before="$(snapshot "$COPY/linked")"
run_update --starter "$TYPED" --copy "$COPY" --to v1.4
expect_rc 0 "a copy that did not change the paths of another type: exit 0"
expect_same "release v1.4 accepted
taken STARTER_RELEASE
added docs/releases/v1.4.md
removed file-dir.txt
added file-dir.txt/inner.md
added fold
added fold-draft
removed fold-draft/a.md
added fold-extra
removed fold-extra/a.md
added fold-link
removed fold-link/a.md
added fold-owned
removed fold-owned/a.md
removed fold-owned/b.md
removed fold/a.md
removed fold/sub/b.md
removed link-dir
added link-dir/inner.md
update: from v1.3 to v1.4: added 8, taken 1, removed 9, merged 0, conflict 0, skipped 0" "$out" \
  "a copy that did not change the paths of another type: one line for each path"
make_copy "$SANDBOX/ref-v1.4" v1.4 "$TYPED"
expect_same "$(snapshot "$SANDBOX/ref-v1.4")" "$(snapshot "$COPY")" \
  "a copy that did not change the paths of another type: the tree equals the target"
expect_text "$COPY/fold" 'now a file\n' \
  "a folder that the target made a file is the file of the target"
expect_link "$COPY/fold-link" README.md "a folder that the target made a symlink is the symlink"
expect_text "$COPY/link-dir/inner.md" 'inner\n' \
  "a symlink to a folder that the target made a folder is a folder with the file of the target"
expect_same "$linked_before" "$(snapshot "$COPY/linked")" \
  "the folder that the removed symlink pointed to does not change"

# A copy that changed a path below the folder, added a file below it, or has an untracked file
# below it keeps its folder as it is: one conflict line for the folder, and nothing below it
# changes. A file that the copy changed and that the target makes a folder has one line too.
COPY="$SANDBOX/copy-typed-owner"
make_copy "$COPY" v1.3 "$TYPED"
put "$COPY/file-dir.txt" 'a file, changed by the owner\n'
put "$COPY/fold-owned/a.md" 'a, changed by the owner\n'
put "$COPY/fold-extra/mine.md" 'a file of the owner\n'
commit "$COPY" "The changes of the owner"
put "$COPY/fold-draft/draft.md" 'a draft of the owner\n'
# owner_folders: the snapshot of each folder that the owner changed below.
owner_folders() { for f in fold-draft fold-extra fold-owned; do snapshot "$COPY/$f"; done; }
folders_before="$(owner_folders)"
run_update --starter "$TYPED" --copy "$COPY" --to v1.4
expect_rc 1 "a folder that the target made a file, and the copy changed below it: exit 1"
expect_same "release v1.4 accepted
taken STARTER_RELEASE
added docs/releases/v1.4.md
conflict file-dir.txt type
added fold
conflict fold-draft type
conflict fold-extra type
added fold-link
removed fold-link/a.md
conflict fold-owned type
removed fold/a.md
removed fold/sub/b.md
removed link-dir
added link-dir/inner.md
update: from v1.3 to v1.4: added 4, taken 1, removed 4, merged 0, conflict 4, skipped 0" "$out" \
  "a path of another type in the target, and a change of the copy: one conflict line for it"
expect_same "$folders_before" "$(owner_folders)" \
  "a folder that the copy changed below stays as it is"
expect_text "$COPY/file-dir.txt" 'a file, changed by the owner\n' \
  "a file that the copy changed and that the target made a folder stays as it is"

# --- A submodule ---------------------------------------------------------------------------------

# The release v1.3 of a clone of the starter adds a submodule (mode 160000, the commit of v1.0).
# A submodule is a conflict of the kind "type", also in a copy that equals the base, and the copy
# does not change.
SUBMOD="$SANDBOX/starter-submodule"
git_q clone -q "$STARTER" "$SUBMOD"
git_q -C "$SUBMOD" checkout -q v1.2
put "$SUBMOD/STARTER_RELEASE" 'v1.3\n'
notes "$SUBMOD" v1.3 accepted
git_q -C "$SUBMOD" add -A
git_q -C "$SUBMOD" update-index --add \
  --cacheinfo "160000,$(git -C "$SUBMOD" rev-parse v1.0),vendor/lib"
git_q -C "$SUBMOD" commit -q -m "v1.3: a submodule" && git_q -C "$SUBMOD" tag v1.3
COPY="$SANDBOX/copy-submodule"
make_copy "$COPY" v1.2
run_update --starter "$SUBMOD" --copy "$COPY" --to v1.3
expect_rc 1 "a submodule in the target: exit 1"
expect_same "release v1.3 accepted
taken STARTER_RELEASE
added docs/releases/v1.3.md
conflict vendor/lib type
update: from v1.2 to v1.3: added 1, taken 1, removed 0, merged 0, conflict 1, skipped 0" "$out" \
  "a submodule in the target: a conflict of the kind type"
expect_no_path "$COPY/vendor" "a submodule in the target: the copy does not get it"

# --- The content as git compares it -------------------------------------------------------------

# A checkout with core.autocrlf writes CRLF line ends, and git sees the file as equal to its blob.
# The script compares as git does, so the file is taken, and is no merge or conflict.
COPY="$SANDBOX/copy-crlf"
make_copy "$COPY" v1.0
git -C "$COPY" config core.autocrlf true
put "$COPY/taken.txt" 'starter text 1\r\n'
if git -C "$COPY" diff --quiet; then
  report ok "git sees the copy file with CRLF as equal to its blob"
else
  report fail "git sees the copy file with CRLF as equal to its blob" "$(git -C "$COPY" diff)"
fi
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1
expect_rc 0 "a file that git sees as equal to the base: exit 0"
expect_line "taken taken.txt" "a file that git sees as equal to the base is taken"
expect_last \
  "update: from v1.0 to v1.1: added 8, taken 17, removed 3, merged 0, conflict 0, skipped 0" \
  "a file that git sees as equal to the base: the last line, with no warning of git before it"

# --- The plan mode ------------------------------------------------------------------------------

COPY="$SANDBOX/copy-plan"
make_owner_copy "$COPY"
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1 --plan
expect_rc 1 "the plan mode with a conflict in the plan: exit 1"
expect_same "$owner_report" "$out" \
  "the plan mode prints the report that the update of the same copy gives"
expect_same "$before" "$(snapshot "$COPY")" "the plan mode changes no file"
plan_report="$out"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1
expect_same "$plan_report" "$out" "the update after the plan prints the report of the plan"

COPY="$SANDBOX/copy-plan-clean"
make_copy "$COPY" v1.0
before="$(snapshot "$COPY")"
run_update --starter "$STARTER" --copy "$COPY" --from v1.0 --to v1.1 --plan
expect_rc 0 "the plan mode with no conflict in the plan: exit 0"
expect_last \
  "update: from v1.0 to v1.1: added 8, taken 17, removed 3, merged 0, conflict 0, skipped 0" \
  "the plan mode with no conflict: the last line"
expect_same "$before" "$(snapshot "$COPY")" "the plan mode with no conflict changes no file"

# --- Could not run ------------------------------------------------------------------------------

COPY="$SANDBOX/copy-stop"
make_copy "$COPY" v1.0
before="$(snapshot "$COPY")"

mkdir -p "$SANDBOX/no-git"
out="$(PATH="$SANDBOX/no-git" "$BASH" "$update" --starter "$STARTER" --copy "$COPY" --from v1.0 \
  --to v1.1 2>&1)"
rc=$?
expect_rc 3 "no git on PATH: exit 3"
expect_last "update: could not run: git is not on PATH" "no git on PATH: the result line"

# A starter that lacks the blob of a path that the update takes: git cat-file fails.
BROKEN="$SANDBOX/starter-broken"
cp -R "$STARTER" "$BROKEN"
oid="$(git -C "$BROKEN" rev-parse v1.1:taken.txt)"
rm -f "$BROKEN/.git/objects/${oid:0:2}/${oid:2}"
run_update --starter "$BROKEN" --copy "$COPY" --from v1.0 --to v1.1
expect_rc 3 "a failed call of git: exit 3"
expect_last "update: could not run: git cat-file failed for the blob $oid of 'taken.txt'" \
  "a failed call of git: the result line names the call and the path"

# A changed path with whitespace: a line of the report cannot name it. The release v1.3 of a clone
# of the starter adds the path, on top of v1.2.
SPACED="$SANDBOX/starter-spaced"
git_q clone -q "$STARTER" "$SPACED"
git_q -C "$SPACED" checkout -q v1.2
put "$SPACED/a name.md" 'a path with a space\n'
put "$SPACED/STARTER_RELEASE" 'v1.3\n'
notes "$SPACED" v1.3 accepted
commit "$SPACED" "v1.3: a path with a space" && git_q -C "$SPACED" tag v1.3
run_update --starter "$SPACED" --copy "$COPY" --from v1.0 --to v1.3
expect_rc 3 "a changed path with whitespace: exit 3"
want="update: could not run: the starter path 'a name.md' has whitespace, and a report line"
expect_last "$want cannot name it" \
  "a changed path with whitespace: the result line names the path"
run_update --starter "$SPACED" --copy "$COPY" --from v1.0 --to v1.3 --plan
expect_rc 3 "a changed path with whitespace in the plan mode: exit 3"

# A release in the range with no release notes in the target, and with release notes whose line
# 3 is not the line for the spec folders: a fault of the starter. Each is the release v1.3 of a
# clone of the starter, on top of v1.2.
NONOTES="$SANDBOX/starter-no-notes"
git_q clone -q "$STARTER" "$NONOTES"
git_q -C "$NONOTES" checkout -q v1.2
put "$NONOTES/STARTER_RELEASE" 'v1.3\n'
commit "$NONOTES" "v1.3: no release notes" && git_q -C "$NONOTES" tag v1.3
run_update --starter "$NONOTES" --copy "$COPY" --to v1.3
expect_rc 3 "a release with no release notes in the target: exit 3"
want="update: could not run: the target v1.3 has no release notes for v1.3"
expect_last "$want (docs/releases/v1.3.md)" \
  "a release with no release notes in the target: the result line names the release and the file"
BADLINE="$SANDBOX/starter-bad-line"
git_q clone -q "$STARTER" "$BADLINE"
git_q -C "$BADLINE" checkout -q v1.2
put "$BADLINE/STARTER_RELEASE" 'v1.3\n'
notes "$BADLINE" v1.3 yes
commit "$BADLINE" "v1.3: another line 3" && git_q -C "$BADLINE" tag v1.3
run_update --starter "$BADLINE" --copy "$COPY" --to v1.3 --plan
expect_rc 3 "release notes with another line 3: exit 3"
want="update: could not run: line 3 of the release notes of v1.3 in the target v1.3 is not the"
expect_last "$want line for the spec folders" \
  "release notes with another line 3: the result line names the release and the target"
expect_same "$before" "$(snapshot "$COPY")" "an update that could not run writes nothing"

# ------------------------------------------------------------------------------------------------

echo
echo "update-from-starter: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
