#!/usr/bin/env bash
# Tests for check-release.sh: builds small harness trees in a temp folder and asserts the exit
# status and the finding of the check for each. The trees of the mode for the tags are throwaway
# git repositories, with no network; the other trees are not git repositories.
# Usage: scripts/test-check-release.sh
# Needs git and the BSD or GNU tools; runs on bash 3.2.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
check="$here/check-release.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0

# The test reads no git setting of the person who runs it, and no git variable of the session. Git
# looks for no repository above the temp folder.
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CEILING_DIRECTORIES="$tmp"
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
mkdir -p "$HOME"

notes_dir=docs/releases
doc=docs/harness-interface.md

# notes <tree> <tag> [<line for the spec folders>]: the release notes file of the release <tag>, in
# the fixed form, with the line "accepted" by default.
notes() {
  mkdir -p "$1/$notes_dir"
  printf '# Starter release %s\n\nSpec folders of the version before: %s\n\n## What changed\n\n%s\n\n## Update steps by hand\n\n%s\n' \
    "$2" "${3:-accepted}" "The changes of $2." "This release has no update step by hand." \
    > "$1/$notes_dir/$2.md"
}

# release <tree> <tag> [<line for the spec folders>]: makes <tag> the release of the tree: its
# notes file, the release record, and the Harness version of the tag in the version file.
release() {
  local h="${2#v}"
  notes "$@"
  printf '%s\n' "$2" > "$1/STARTER_RELEASE"
  printf '%s\n' "${h%%.*}" > "$1/HARNESS_VERSION"
}

# A tree in step: Harness version 1, the release record v1.0, the notes of v1.0, and the interface
# document with the table of the Harness versions and the row of version 1.
new_tree() {
  local t="$tmp/$1"
  mkdir -p "$t/docs"
  cat > "$t/$doc" <<'DOC'
# The interface

## The Harness versions

| Harness version | Contract version | Accepts the spec folders of the version before | What changed |
|---|---|---|---|
| 1 | 1 | — | The first version |

The next section.
DOC
  release "$t" v1.0
  echo "$t"
}

# replace <file> <sed script>: edits a file in place, with the BSD sed and the GNU sed.
replace() { sed "$2" "$1" > "$1.new" && mv "$1.new" "$1"; }

# version_row <tree> <row>: adds a row after the row of version 1 of the table of the Harness
# versions.
version_row() {
  local f="$1/$doc"
  awk -v row="$2" '{ print } /^\| 1 \|/ { print row }' "$f" > "$f.new" && mv "$f.new" "$f"
}

# expect <exit> <name> <tree or argument>... [-- <text that the output must hold>]
expect() {
  local want="$1" name="$2" text="" out got
  shift 2
  local args=()
  while [ $# -gt 0 ] && [ "$1" != "--" ]; do args+=("$1"); shift; done
  [ $# -gt 0 ] && { shift; text="$*"; }
  out="$("$check" ${args[@]+"${args[@]}"} 2>&1)"; got=$?
  if [ "$got" -ne "$want" ]; then
    fail=$((fail + 1)); printf 'FAIL %s: want exit %s, got %s\n%s\n' "$name" "$want" "$got" "$out"
  elif [ -n "$text" ] && ! printf '%s\n' "$out" | grep -qF -- "$text"; then
    fail=$((fail + 1)); printf 'FAIL %s: the output does not hold: %s\n%s\n' "$name" "$text" "$out"
  else
    pass=$((pass + 1))
  fi
}

t=$(new_tree ok)
expect 0 "a tree in step passes" "$t" -- "check-release: OK"

expect 2 "a root that is not a folder is a usage error" "$tmp/none" -- "usage:"
expect 2 "two arguments are a usage error" "$t" "$t" -- "usage:"

# The release record: one tag v<H>.<N> and one newline. H and N are decimal digits with no leading
# zero, and H is 1 or more.
form="STARTER_RELEASE does not have the form of the release record"
t=$(new_tree no-record); rm "$t/STARTER_RELEASE"
expect 1 "no release record fails" "$t" -- "STARTER_RELEASE is missing"
t=$(new_tree record-empty); : > "$t/STARTER_RELEASE"
expect 1 "an empty record fails" "$t" -- "$form"
t=$(new_tree record-no-newline); printf 'v1.0' > "$t/STARTER_RELEASE"
expect 1 "a record with no newline at the end fails" "$t" -- "$form"
t=$(new_tree record-two-lines); printf 'v1.0\nv1.0\n' > "$t/STARTER_RELEASE"
expect 1 "a record with two lines fails" "$t" -- "$form"
t=$(new_tree record-blank-line); printf 'v1.0\n\n' > "$t/STARTER_RELEASE"
expect 1 "a record with a blank line fails" "$t" -- "$form"
t=$(new_tree record-crlf); printf 'v1.0\r\n' > "$t/STARTER_RELEASE"
expect 1 "a carriage return fails" "$t" -- "$form"
t=$(new_tree record-space); printf ' v1.0\n' > "$t/STARTER_RELEASE"
expect 1 "a space before the tag fails" "$t" -- "$form"
t=$(new_tree record-trailing-space); printf 'v1.0 \n' > "$t/STARTER_RELEASE"
expect 1 "a space after the tag fails" "$t" -- "$form"
t=$(new_tree record-nul); printf 'v1.0\000\n' > "$t/STARTER_RELEASE"
expect 1 "a NUL byte fails" "$t" -- "$form"
t=$(new_tree record-no-v); printf '1.0\n' > "$t/STARTER_RELEASE"
expect 1 "a tag with no v fails" "$t" -- "$form"
t=$(new_tree record-capital-v); printf 'V1.0\n' > "$t/STARTER_RELEASE"
expect 1 "a tag with a capital V fails" "$t" -- "$form"
t=$(new_tree record-no-n); printf 'v1\n' > "$t/STARTER_RELEASE"
expect 1 "a tag with no N fails" "$t" -- "$form"
t=$(new_tree record-three-numbers); printf 'v1.0.0\n' > "$t/STARTER_RELEASE"
expect 1 "a tag with three numbers fails" "$t" -- "$form"
t=$(new_tree record-empty-n); printf 'v1.\n' > "$t/STARTER_RELEASE"
expect 1 "a tag with an empty N fails" "$t" -- "$form"
t=$(new_tree record-leading-zero-h); printf 'v01.0\n' > "$t/STARTER_RELEASE"
expect 1 "a leading zero in H fails" "$t" -- "$form"
t=$(new_tree record-leading-zero-n); printf 'v1.00\n' > "$t/STARTER_RELEASE"
expect 1 "a leading zero in N fails" "$t" -- "$form"
t=$(new_tree record-zero-h); printf 'v0.0\n' > "$t/STARTER_RELEASE"
expect 1 "H zero fails" "$t" -- "$form"
t=$(new_tree record-word); printf 'one\n' > "$t/STARTER_RELEASE"
expect 1 "a word fails" "$t" -- "$form"
t=$(new_tree record-key); printf 'STARTER_RELEASE=v1.0\n' > "$t/STARTER_RELEASE"
expect 1 "a key fails" "$t" -- "$form"

# H of the record is the Harness version of the version file.
t=$(new_tree record-other-h); notes "$t" v1.1; notes "$t" v2.0; printf 'v2.0\n' > "$t/STARTER_RELEASE"
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 1 "a record with another H than the version file fails" "$t" -- \
  "STARTER_RELEASE names v2.0, and HARNESS_VERSION holds 1"
t=$(new_tree no-version-file); rm "$t/HARNESS_VERSION"
expect 1 "a tree with no version file fails" "$t" -- \
  "HARNESS_VERSION does not hold a Harness version"
t=$(new_tree version-file-form); printf '1 \n' > "$t/HARNESS_VERSION"
expect 1 "a version file of another form fails" "$t" -- \
  "HARNESS_VERSION does not hold a Harness version"

# The folder of the release notes: one file <tag>.md for each release, and a file for the release
# of the record.
t=$(new_tree no-notes-file); rm "$t/$notes_dir/v1.0.md"
expect 1 "a record with no notes file fails" "$t" -- \
  "$notes_dir has no release notes for v1.0 ($notes_dir/v1.0.md), the release of STARTER_RELEASE"
t=$(new_tree no-notes-folder); rm -r "$t/$notes_dir"
expect 1 "a tree with no folder of the release notes fails" "$t" -- \
  "$notes_dir has no release notes for v1.0"
t=$(new_tree record-newer); notes "$t" v1.1; rm "$t/$notes_dir/v1.0.md"; release "$t" v1.1
rm "$t/$notes_dir/v1.1.md"; notes "$t" v1.0
expect 1 "a record of a release with no notes file fails" "$t" -- \
  "$notes_dir has no release notes for v1.1 ($notes_dir/v1.1.md), the release of STARTER_RELEASE"

name="is not the name of a release notes file: the tag of the release with the extension .md"
t=$(new_tree name-no-extension); cp "$t/$notes_dir/v1.0.md" "$t/$notes_dir/v1.1"
expect 1 "a notes file with no extension fails" "$t" -- "$notes_dir/v1.1 $name"
t=$(new_tree name-txt); cp "$t/$notes_dir/v1.0.md" "$t/$notes_dir/v1.1.txt"
expect 1 "a notes file with another extension fails" "$t" -- "$notes_dir/v1.1.txt $name"
t=$(new_tree name-word); cp "$t/$notes_dir/v1.0.md" "$t/$notes_dir/README.md"
expect 1 "a file of another name fails" "$t" -- "$notes_dir/README.md $name"
t=$(new_tree name-leading-zero); cp "$t/$notes_dir/v1.0.md" "$t/$notes_dir/v1.01.md"
expect 1 "a notes file with a leading zero fails" "$t" -- "$notes_dir/v1.01.md $name"
t=$(new_tree name-no-v); cp "$t/$notes_dir/v1.0.md" "$t/$notes_dir/1.1.md"
expect 1 "a notes file with no v fails" "$t" -- "$notes_dir/1.1.md $name"
t=$(new_tree name-folder); mkdir "$t/$notes_dir/v1.1.md"
expect 1 "a folder in the folder of the release notes fails" "$t" -- \
  "$notes_dir/v1.1.md is not a file"

# The fixed form of a release notes file: the title line, a blank line, the line for the spec
# folders, a blank line, the section "What changed" with text, and the section "Update steps by
# hand" with a numbered list of the steps or the one line that there is none.
f="$notes_dir/v1.0.md"
t=$(new_tree title-other); replace "$t/$f" '1s/v1\.0/v1.1/'
expect 1 "a notes file that names another release in its title fails" "$t" -- \
  "the first line of $f is '# Starter release v1.1'; the title line is '# Starter release v1.0'"
t=$(new_tree title-word); replace "$t/$f" '1s/.*/# Release v1.0/'
expect 1 "a notes file with a title of another form fails" "$t" -- \
  "the first line of $f is '# Release v1.0'; the title line is '# Starter release v1.0'"
t=$(new_tree title-none); replace "$t/$f" '1d'
expect 1 "a notes file with no title line fails" "$t" -- \
  "the first line of $f is ''; the title line is '# Starter release v1.0'"

line="the line for the spec folders is 'Spec folders of the version before: accepted' or"
t=$(new_tree line-short); replace "$t/$f" '3s/.*/Spec folders: accepted/'
expect 1 "a line for the spec folders of another form fails" "$t" -- \
  "the third line of $f is 'Spec folders: accepted'; $line"
t=$(new_tree line-word); replace "$t/$f" '3s/accepted/maybe/'
expect 1 "another value of the line fails" "$t" -- \
  "the third line of $f is 'Spec folders of the version before: maybe'"
t=$(new_tree line-capital); replace "$t/$f" '3s/accepted/Accepted/'
expect 1 "a value with a capital letter fails" "$t" -- \
  "the third line of $f is 'Spec folders of the version before: Accepted'"
t=$(new_tree line-code); replace "$t/$f" '3s/accepted/`accepted`/'
expect 1 "a value in backticks fails" "$t" -- \
  'the third line of '"$f"' is '\''Spec folders of the version before: `accepted`'\'
t=$(new_tree line-none); replace "$t/$f" '3,4d'
expect 1 "a notes file with no line for the spec folders fails" "$t" -- \
  "the third line of $f is '## What changed'"

form="$f does not have the fixed form"
t=$(new_tree start-no-blank); replace "$t/$f" '2d'
expect 1 "a notes file with no blank line after the title fails" "$t" -- \
  "$form: line 2 and line 4 are empty, and line 5 is '## What changed'"
t=$(new_tree start-text-after-title); replace "$t/$f" '2s/^$/The release./'
expect 1 "a notes file with text after the title line fails" "$t" -- \
  "$form: line 2 and line 4 are empty, and line 5 is '## What changed'"
t=$(new_tree start-text); replace "$t/$f" '4s/^$/The release./'
expect 1 "a notes file with text before the first section fails" "$t" -- \
  "$form: line 2 and line 4 are empty, and line 5 is '## What changed'"
t=$(new_tree start-other-section); replace "$t/$f" '5s/.*/## Changes/'
expect 1 "a notes file with another first section fails" "$t" -- \
  "$form: line 2 and line 4 are empty, and line 5 is '## What changed'"
sections="$form: the headings of level 2 are '## What changed', then '## Update steps by hand'"
t=$(new_tree no-steps-section); replace "$t/$f" '/^## Update steps by hand$/d'
expect 1 "a notes file with no section of the update steps fails" "$t" -- "$sections"
t=$(new_tree other-section); printf '\n## Notes\n\nMore text.\n' >> "$t/$f"
expect 1 "a notes file with another section fails" "$t" -- "$sections"
t=$(new_tree two-steps-sections); printf '\n## Update steps by hand\n\n1. A step.\n' >> "$t/$f"
expect 1 "a notes file with two sections of the update steps fails" "$t" -- "$sections"
t=$(new_tree changed-empty); replace "$t/$f" '/^The changes of/d'
expect 1 "a section 'What changed' with no text fails" "$t" -- \
  "$form: the section 'What changed' holds no text"
none="This release has no update step by hand."
steps="$form: the section 'Update steps by hand' holds a numbered list of the steps, or the one"
t=$(new_tree steps-empty); replace "$t/$f" '/^This release has no update/d'
expect 1 "a section of the update steps with no text fails" "$t" -- "$steps line '$none' alone"
t=$(new_tree steps-text); replace "$t/$f" 's/^This release has no update.*/Add the key./'
expect 1 "a section of the update steps with no list and no line of none fails" "$t" -- "$steps"
t=$(new_tree steps-none-and-list); printf '\n1. Add the key.\n' >> "$t/$f"
expect 1 "the line of none with a step fails" "$t" -- "$steps"
t=$(new_tree steps-none-twice); printf '\n%s\n' "$none" >> "$t/$f"
expect 1 "the line of none two times fails" "$t" -- "$steps"

t=$(new_tree steps-list); replace "$t/$f" 's/^This release has no update.*/Do these steps:\
\
1. Add the key KEY to each service.env.\
2. Run the checks./'
expect 0 "a numbered list of the update steps passes" "$t" -- "check-release: OK"
t=$(new_tree changed-subsections); replace "$t/$f" 's/^The changes of v1\.0\./### The kit\
\
The kit changed./'
expect 0 "a subsection in a section passes" "$t" -- "check-release: OK"
t=$(new_tree changed-fenced-heading); replace "$t/$f" 's/^The changes of v1\.0\./The example:\
\
```markdown\
## Example\
```/'
expect 0 "a heading in a fenced block is no section" "$t" -- "check-release: OK"
t=$(new_tree steps-fenced-list); replace "$t/$f" 's/^This release has no update.*/```text\
1. no step\
```/'
expect 1 "a numbered list in a fenced block is no list of steps" "$t" -- "$steps"

# The numbers N of each Harness version count from 0 with no gap, and the record names the newest
# release of the folder, in the order of H, then of N, as numbers.
count="count from 0, with no gap"
t=$(new_tree gap); notes "$t" v1.1; release "$t" v1.2; rm "$t/$notes_dir/v1.1.md"
expect 1 "a gap in N fails" "$t" -- \
  "$notes_dir has no release notes for v1.1: the releases of Harness version 1 $count"
t=$(new_tree no-zero); release "$t" v1.1; rm "$t/$notes_dir/v1.0.md"
expect 1 "N that does not start at 0 fails" "$t" -- \
  "$notes_dir has no release notes for v1.0: the releases of Harness version 1 $count"
t=$(new_tree gap-older); notes "$t" v1.2; release "$t" v2.0 accepted
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 1 "a gap in N of an older Harness version fails" "$t" -- \
  "$notes_dir has no release notes for v1.1: the releases of Harness version 1 $count"
t=$(new_tree gap-two); release "$t" v1.3; rm "$t/$notes_dir/v1.0.md"
expect 1 "a gap of more than one number is one finding" "$t" -- \
  "$notes_dir has no release notes for v1.0 to v1.2: the releases of Harness version 1 $count"

t=$(new_tree many); n=1; while [ "$n" -le 10 ]; do notes "$t" "v1.$n"; n=$((n + 1)); done
release "$t" v1.10
expect 0 "N is a number: v1.10 is newer than v1.9" "$t" -- "check-release: OK"
t=$(new_tree two-versions); notes "$t" v1.1; notes "$t" v2.0; release "$t" v2.1
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 0 "the releases of two Harness versions pass" "$t" -- "check-release: OK"

newest="the newest release of $notes_dir is"
t=$(new_tree not-newest); notes "$t" v1.1
expect 1 "a record that is not the newest release fails" "$t" -- \
  "STARTER_RELEASE names v1.0, and $newest v1.1: the record names the newest release"
t=$(new_tree not-newest-h); notes "$t" v2.0
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 1 "a record older than a release of the next Harness version fails" "$t" -- \
  "STARTER_RELEASE names v1.0, and $newest v2.0"
t=$(new_tree not-newest-n); n=1; while [ "$n" -le 10 ]; do notes "$t" "v1.$n"; n=$((n + 1)); done
release "$t" v1.9
expect 1 "a record of v1.9 next to v1.10 fails" "$t" -- "STARTER_RELEASE names v1.9, and $newest v1.10"

# The line for the spec folders: a release that does not raise the Harness version states
# "accepted"; the line of a raise follows the table of the Harness versions: "yes" is "accepted",
# "no" is "not accepted".
raise_rule="a release that does not raise it states 'accepted'"
t=$(new_tree first-not-accepted); release "$t" v1.0 'not accepted'
expect 1 "not accepted on the first release fails" "$t" -- \
  "$notes_dir/v1.0.md states 'not accepted' for the spec folders, and v1.0 does not raise the" \
  "Harness version: $raise_rule"
t=$(new_tree next-not-accepted); release "$t" v1.1 'not accepted'
expect 1 "not accepted on a release that does not raise fails" "$t" -- \
  "$notes_dir/v1.1.md states 'not accepted' for the spec folders, and v1.1 does not raise"
t=$(new_tree after-raise-not-accepted); notes "$t" v2.0 'not accepted'; release "$t" v2.1 'not accepted'
version_row "$t" '| 2 | 1 | no | The second version |'
expect 1 "not accepted on a release after a raise fails" "$t" -- \
  "$notes_dir/v2.1.md states 'not accepted' for the spec folders, and v2.1 does not raise"

table="the table of the Harness versions in $doc"
t=$(new_tree raise-no); release "$t" v2.0 'not accepted'
version_row "$t" '| 2 | 1 | no | The second version |'
expect 0 "not accepted on a raise with no in the table passes" "$t" -- "check-release: OK"
t=$(new_tree raise-yes); release "$t" v2.0 accepted
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 0 "accepted on a raise with yes in the table passes" "$t" -- "check-release: OK"
t=$(new_tree raise-accepted-no); release "$t" v2.0 accepted
version_row "$t" '| 2 | 1 | no | The second version |'
expect 1 "accepted on a raise with no in the table fails" "$t" -- \
  "$notes_dir/v2.0.md states 'accepted' for the spec folders, and $table states 'no' for" \
  "Harness version 2: the line of a raise is 'accepted' for 'yes' and 'not accepted' for 'no'"
t=$(new_tree raise-not-accepted-yes); release "$t" v2.0 'not accepted'
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 1 "not accepted on a raise with yes in the table fails" "$t" -- \
  "$notes_dir/v2.0.md states 'not accepted' for the spec folders, and $table states 'yes' for" \
  "Harness version 2"
t=$(new_tree raise-other-value); release "$t" v2.0 accepted
version_row "$t" '| 2 | 1 | maybe | The second version |'
expect 1 "a raise with another value in the table fails" "$t" -- \
  "$notes_dir/v2.0.md states 'accepted' for the spec folders, and $table states 'maybe' for"
t=$(new_tree raise-skips-version); notes "$t" v2.0; release "$t" v3.0 'not accepted'
version_row "$t" '| 3 | 1 | no | The third version |'
version_row "$t" '| 2 | 1 | yes | The second version |'
expect 0 "the line of each raise follows its own row" "$t" -- "check-release: OK"
t=$(new_tree raise-no-row); release "$t" v2.0 accepted
expect 1 "a raise to a Harness version with no row in the table fails" "$t" -- \
  "$table has no row for Harness version 2: the check cannot compare the line of v2.0 with it"
t=$(new_tree raise-no-table); release "$t" v2.0 accepted
replace "$t/$doc" '/^| /d'
expect 1 "a raise with no table of the Harness versions fails" "$t" -- \
  "$doc has no table of the Harness versions (a header row with the first cell 'Harness version')"
t=$(new_tree raise-no-column); release "$t" v2.0 accepted
version_row "$t" '| 2 | 1 | yes | The second version |'
replace "$t/$doc" 's/ Accepts the spec folders of the version before |//'
expect 1 "a raise with no column of the spec folders fails" "$t" -- \
  "$table has no column 'Accepts the spec folders of the version before'"
t=$(new_tree raise-no-doc); release "$t" v2.0 accepted; rm "$t/$doc"
expect 1 "a raise with no interface document fails" "$t" -- \
  "$doc is missing: the check cannot read the table of the Harness versions"
t=$(new_tree no-raise-no-doc); rm "$t/$doc"
expect 0 "a tree with no raise does not read the table" "$t" -- "check-release: OK"

# The mode for the tags: with the option --tags, the check also reads the tags v<H>.<N> of the git
# repository of the tree. These trees are throwaway git repositories, with no network.
git_q() {
  git -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false \
    -c tag.gpgSign=false -c core.hooksPath=/dev/null "$@" > /dev/null 2>&1
}
# commit <tree> <message>: commits each file of the tree.
commit() { git_q -C "$1" add -A && git_q -C "$1" commit -q --allow-empty -m "$2"; }
# repo <name>: a tree in step, as new_tree makes it, as a git repository with one commit.
repo() { local t; t=$(new_tree "$1") && git_q -C "$t" init -q && commit "$t" "v1.0" && echo "$t"; }
# change <tree>: a new commit that changes a file of the tree, and makes no new release.
change() { printf 'A change.\n' >> "$1/notes.txt" && commit "$1" "A change"; }
# short <tree> <revision>: the short name of the commit of the revision.
short() { git -C "$1" rev-parse --short "$2^{commit}"; }

t=$(repo tags-usage)
expect 2 "--tags with two roots is a usage error" --tags "$t" "$t" -- "usage:"
expect 2 "another option is a usage error" --tag "$t" -- "usage:"
t=$(new_tree tags-no-git)
expect 2 "--tags on a tree that is not in a git work tree is a usage error" --tags "$t" -- \
  "check-release: the mode for the tags reads the tags of the git repository of the tree, and" \
  "'$t' is not in a git work tree"

t=$(repo tags-none)
expect 0 "--tags: a repository with no tag of the record passes" --tags "$t" -- "check-release: OK"
t=$(repo tags-head); git_q -C "$t" tag v1.0
expect 0 "--tags: the tag of the record on the checked-out commit passes" --tags "$t" -- \
  "check-release: OK"
t=$(repo tags-annotated); git_q -C "$t" tag -a -m "Starter release v1.0" v1.0
expect 0 "--tags: an annotated tag of the record on the checked-out commit passes" --tags "$t" -- \
  "check-release: OK"
t=$(repo tags-moved); git_q -C "$t" tag v1.0; change "$t"
expect 1 "--tags: the tag of the record on another commit fails" --tags "$t" -- \
  "the tag v1.0 of STARTER_RELEASE is on the commit $(short "$t" v1.0), and the checked-out" \
  "commit is $(short "$t" HEAD): the default branch changed with no new release"
t=$(repo tags-moved-annotated); git_q -C "$t" tag -a -m "Starter release v1.0" v1.0; change "$t"
expect 1 "--tags: an annotated tag of the record on another commit fails" --tags "$t" -- \
  "the tag v1.0 of STARTER_RELEASE is on the commit $(short "$t" v1.0), and the checked-out" \
  "commit is $(short "$t" HEAD): the default branch changed with no new release"

# expect_no <name> <text> <argument>...: the output of the check does not hold the text.
expect_no() {
  local name="$1" text="$2" out
  shift 2
  out="$("$check" "$@" 2>&1)"
  if printf '%s\n' "$out" | grep -qF -- "$text"; then
    fail=$((fail + 1)); printf 'FAIL %s: the output holds: %s\n%s\n' "$name" "$text" "$out"
  else
    pass=$((pass + 1))
  fi
}

# The other tags v<H>.<N>: a tag newer than the record, in the order of H, then of N, as numbers,
# is a finding; a tag that is not newer and has no release notes file is a finding.
newer="newer than v1.0, the release of STARTER_RELEASE: the record names the newest release"
t=$(repo tags-older); git_q -C "$t" tag v1.0; release "$t" v1.1; commit "$t" "v1.1"
expect 0 "--tags: an older tag on another commit, with no tag of the record, passes" \
  --tags "$t" -- "check-release: OK"
git_q -C "$t" tag v1.1
expect 0 "--tags: an older tag on another commit, with the tag of the record, passes" \
  --tags "$t" -- "check-release: OK"
t=$(repo tags-newer); git_q -C "$t" tag v1.0; release "$t" v1.1; commit "$t" "v1.1"
git_q -C "$t" tag v1.1; git_q -C "$t" checkout -q v1.0
expect 1 "--tags: a tag newer than the record fails" --tags "$t" -- \
  "the repository has the tag v1.1, and it is $newer"
expect_no "--tags: a tag newer than the record is one finding" \
  "has no release notes for it" --tags "$t"
t=$(repo tags-newer-h); git_q -C "$t" tag v1.0; git_q -C "$t" tag v2.0
expect 1 "--tags: a tag of the next Harness version is newer" --tags "$t" -- \
  "the repository has the tag v2.0, and it is $newer"
t=$(repo tags-numbers); n=1; while [ "$n" -le 10 ]; do notes "$t" "v1.$n"; n=$((n + 1)); done
release "$t" v1.10; commit "$t" "v1.10"; git_q -C "$t" tag v1.9 HEAD~1
expect 0 "--tags: N is a number: the tag v1.9 is older than the record v1.10" --tags "$t" -- \
  "check-release: OK"
t=$(repo tags-no-notes); git_q -C "$t" tag v1.0
rm "$t/$notes_dir/v1.0.md"; release "$t" v2.0; commit "$t" "v2.0"; git_q -C "$t" tag v2.0
expect 1 "--tags: a tag with no release notes file fails" --tags "$t" -- \
  "the repository has the tag v1.0, and $notes_dir has no release notes for it" \
  "($notes_dir/v1.0.md)"
t=$(repo tags-other-form); change "$t"; git_q -C "$t" tag v1.0
for tag in v1.1.0 v1.01 v01.1 v0.1 V1.1 v2 v1. v1.1-rc release-1.1 1.1; do
  git_q -C "$t" tag "$tag" HEAD~1
done
expect 0 "--tags: a tag of another form is not read" --tags "$t" -- "check-release: OK"
t=$(repo tags-no-record); git_q -C "$t" tag v1.0; git_q -C "$t" tag v1.1; rm "$t/STARTER_RELEASE"
expect 1 "--tags: a tree with no record still gives the finding of a tag with no notes" \
  --tags "$t" -- "the repository has the tag v1.1, and $notes_dir has no release notes for it"

# With no option, the check reads no tag.
t=$(repo tags-no-option); git_q -C "$t" tag v1.0; change "$t"; git_q -C "$t" tag v1.1
git_q -C "$t" tag v2.0
expect 0 "with no option, the check reads no tag" "$t" -- "check-release: OK"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
