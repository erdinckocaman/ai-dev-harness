#!/usr/bin/env bash
# The release check: checks that the release record, the version file, the release notes and the
# table of the Harness versions of the tree are in step.
#
# Usage: scripts/check-release.sh [--tags] [harness root]
#        (the default root: the repository of this script)
#
# A tag has the form v<H>.<N>: H is the Harness version of the release, and N counts the releases
# of that Harness version from 0. H and N are decimal digits with no leading zero, and H is 1 or
# more. The release notes of a release are the file docs/releases/<tag>.md. It fails (exit 1) when:
#   - STARTER_RELEASE (the release record) is missing, or is not one line with one tag and one
#     newline at the end;
#   - HARNESS_VERSION does not hold a Harness version, or H of the record differs from it;
#   - docs/releases has no release notes file for the release of the record;
#   - an entry of docs/releases is not a file, or has a name that is not <tag>.md (a name that
#     starts with a dot is not read);
#   - a release notes file does not have the fixed form: the title line "# Starter release <tag>",
#     with the tag of its name; a blank line; the line for the spec folders, "Spec folders of the
#     version before: accepted" or "Spec folders of the version before: not accepted"; a blank
#     line; the section "## What changed", with text; then the section "## Update steps by hand",
#     with a numbered list of the steps or the one line "This release has no update step by
#     hand." alone; and no other heading of level 2 outside a fenced block;
#   - the numbers N of one Harness version have a gap, or do not start at 0;
#   - the record does not name the newest release of docs/releases, in the order of H, then of N,
#     as numbers;
#   - a release that does not raise the Harness version states "not accepted". A release raises
#     the Harness version when its H is greater than the H of the release before it; the first
#     release does not;
#   - the line of a raise differs from the value of its Harness version in the column "Accepts
#     the spec folders of the version before" of the table of the Harness versions in
#     docs/harness-interface.md ("yes" is "accepted", and "no" is "not accepted"), or the check
#     cannot read that value: no document, no table, no column, or no row for the version.
# The check reads the table only for a raise, through lib/harness-versions.sh: it holds no copy of
# a version or of a value.
#
# With --tags (the mode for the tags), the check also reads the tags of the git repository of the
# tree, and fails (exit 1) when:
#   - a tag v<H>.<N> is newer than the release of the record, in the order of H, then of N, as
#     numbers;
#   - a tag v<H>.<N> that is not newer has no release notes file in docs/releases;
#   - the tag of the record exists on a commit other than the checked-out commit (HEAD): the
#     default branch changed with no new release.
# Each tag gives one finding at most. The check reads no tag of another form (v1.0.0, V1.0, v01.0,
# v1.0-rc), and a tree with no tag of the record gives no finding for it. The release job of
# .github/workflows/test.yml runs this mode before it creates the tag of the record. With no
# option, the check reads no tag and needs no git repository.
#
# Exit 0 prints "check-release: OK"; exit 2 is a usage error, or --tags on a root that is not in a
# git work tree. Runs on bash 3.2, with the BSD tools and the GNU tools.
set -u

usage() { echo "usage: $0 [--tags] [harness root]" >&2; exit 2; }
tags=""
if [ "${1:-}" = "--tags" ]; then tags=1; shift; fi
[ $# -le 1 ] || usage
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$root" ] || usage
. "$(dirname "$0")/lib/harness-versions.sh" || exit 2
cd "$root" || exit 2
LC_ALL=C
export LC_ALL
if [ -n "$tags" ] && ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  echo "check-release: the mode for the tags reads the tags of the git repository of the tree," \
    "and '$root' is not in a git work tree" >&2
  usage
fi

record=STARTER_RELEASE
notes_dir=docs/releases
doc=docs/harness-interface.md
title='# Starter release'
spec_line='Spec folders of the version before:'
none='This release has no update step by hand.'
record_form='one line with one tag v<H>.<N> (H and N in decimal digits, with no leading zero, and H'
record_form="$record_form is 1 or more), and one newline at the end"

status=0
bad() { printf 'FAIL: %s\n' "$*"; status=1; }

# one_line <file>: prints the line of the file when the file holds one line, one newline at the
# end, and no other byte; else fails. read succeeds only when a newline ends the first line, and
# the byte count finds each other byte (a NUL byte, which read drops, too).
one_line() {
  local line=""
  IFS= read -r line < "$1" || return 1
  [ "$(($(wc -c < "$1")))" -eq "$((${#line} + 1))" ] || return 1
  printf '%s' "$line"
}

# is_tag <text>: true when the text is a tag v<H>.<N>: H and N in decimal digits with no leading
# zero, and H 1 or more (a Harness version). Sets tag_h and tag_n.
is_tag() {
  local rest
  case "$1" in v*.*) ;; *) return 1 ;; esac
  rest="${1#v}"
  tag_h="${rest%%.*}" tag_n="${rest#*.}"
  case "$tag_h" in '' | 0* | *[!0123456789]*) return 1 ;; esac
  case "$tag_n" in '' | 0?* | *[!0123456789]*) return 1 ;; esac
}

# The version file: its form is the one of the interface check (docs/harness-interface.md, "The
# version file").
version="$(one_line HARNESS_VERSION 2>/dev/null)" || version=""
case "$version" in '' | 0* | *[!0123456789]*) version="" ;; esac
[ -n "$version" ] || bad "HARNESS_VERSION does not hold a Harness version (see the interface" \
  "check): the check cannot compare the release record with it"

# The release record: one tag, and H of the tag is the Harness version.
release=""
if [ ! -f "$record" ]; then
  bad "$record is missing: the tree states no starter release"
elif release="$(one_line "$record")" && is_tag "$release"; then
  rel_h="$tag_h" rel_n="$tag_n"
  [ -z "$version" ] || [ "$tag_h" = "$version" ] ||
    bad "$record names $release, and HARNESS_VERSION holds $version: H of the record is the" \
      "Harness version"
else
  release=""
  bad "$record does not have the form of the release record: $record_form"
fi

# notes_form <file>: the first fault of the sections of a release notes file, from its line 5:
# "sections" when the headings of level 2 are not "## What changed", then "## Update steps by
# hand"; "changed" when the section "What changed" holds no text; "steps" when the section "Update
# steps by hand" holds neither a numbered list (a line that starts with "1. ") nor the line of none
# alone. A section ends at the next heading of level 2. A line of a fenced block is text, and is no
# heading, no item of the list and no line of none.
notes_form() {
  awk -v none="$none" '
    NR < 5 { next }
    /^```/ { fence = !fence; code = 1 }
    !/^```/ { code = fence }
    !code && /^## / {
      heads = heads "|" $0
      section = ($0 == "## What changed") ? "changed" : ($0 == "## Update steps by hand") ? "steps" : "other"
      next
    }
    section == "changed" && NF { changed++ }
    section == "steps" && NF {
      steps++
      if (!code && $0 == none) nones++
      if (!code && /^1\. /) list++
    }
    END {
      if (heads != "|## What changed|## Update steps by hand") print "sections"
      else if (!changed) print "changed"
      else if (!((nones == 1 && steps == 1) || (list && !nones))) print "steps"
    }
  ' "$1"
}

# The release notes of the record.
[ -z "$release" ] || [ -f "$notes_dir/$release.md" ] ||
  bad "$notes_dir has no release notes for $release ($notes_dir/$release.md), the release of $record"

# Each file of the folder of the release notes: its name is a tag with the extension .md. A name
# that starts with a dot is not read.
releases=""
for path in "$notes_dir"/*; do
  [ -e "$path" ] || [ -L "$path" ] || continue
  name="${path#"$notes_dir"/}"
  if [ ! -f "$path" ]; then
    bad "$path is not a file: the folder of the release notes holds only release notes files"
    continue
  fi
  case "$name" in
    *.md) is_tag "${name%.md}" ;;
    *) false ;;
  esac || {
    bad "$path is not the name of a release notes file: the tag of the release with the" \
      "extension .md, v<H>.<N>.md"
    continue
  }
  # The fixed form: the title line, a blank line, the line for the spec folders, a blank line,
  # "## What changed", and the sections.
  l1="" l2="" l3="" l4="" l5=""
  { IFS= read -r l1; IFS= read -r l2; IFS= read -r l3; IFS= read -r l4; IFS= read -r l5; } < "$path"
  tag="v$tag_h.$tag_n"
  [ "$l1" = "$title $tag" ] ||
    bad "the first line of $path is '$l1'; the title line is '$title $tag'"
  case "$l3" in
    "$spec_line accepted" | "$spec_line not accepted") line="${l3#"$spec_line "}" ;;
    *) line=""
      bad "the third line of $path is '$l3'; the line for the spec folders is '$spec_line" \
      "accepted' or '$spec_line not accepted'" ;;
  esac
  releases="$releases$tag_h $tag_n $line
"
  form="$path does not have the fixed form"
  if [ -n "$l2" ] || [ -n "$l4" ] || [ "$l5" != "## What changed" ]; then
    bad "$form: line 2 and line 4 are empty, and line 5 is '## What changed'"
  else
    case "$(notes_form "$path")" in
      sections) bad "$form: the headings of level 2 are '## What changed', then '## Update steps" \
        "by hand', and no other" ;;
      changed) bad "$form: the section 'What changed' holds no text" ;;
      steps) bad "$form: the section 'Update steps by hand' holds a numbered list of the steps, or" \
        "the one line '$none' alone" ;;
    esac
  fi
done

# table_value <version>: sets value to the value of the version in the column of the spec folders
# of the table of the Harness versions. It returns 1 when the check cannot read the table (the
# first call gives the finding), and 2 when the table has no row for the version.
table=""
table_value() {
  local row
  if [ -z "$table" ]; then
    if [ ! -f "$doc" ]; then
      table=none
      bad "$doc is missing: the check cannot read the table of the Harness versions"
    else
      table="$(harness_versions "$doc")"
      case $? in
        3) table=none
          bad "$doc has no table of the Harness versions (a header row with the first cell" \
            "'Harness version')" ;;
        4) table=none
          bad "the table of the Harness versions in $doc has no column '$HARNESS_VERSIONS_COLUMN'" ;;
        *) table="$table
" ;;
      esac
    fi
  fi
  [ "$table" != none ] || return 1
  while IFS= read -r row; do
    [ "${row%%|*}" = "$1" ] || continue
    value="${row#*|}"
    return 0
  done <<ROWS
$table
ROWS
  return 2
}

# The releases in their order: H, then N, as numbers. The numbers N of each Harness version count
# from 0 with no gap, and the record names the newest release. A release raises the Harness
# version when its H is greater than the H of the release before it; the first release does not.
# A release that does not raise states "accepted". The line of a raise follows the value of its
# Harness version in the table: "yes" is "accepted", and "no" is "not accepted".
releases="$(printf '%s' "$releases" | sort -k1,1n -k2,2n)"
prev_h="" next_n=0 newest=""
while read -r h n line; do
  [ -n "$h" ] || continue
  file="$notes_dir/v$h.$n.md"
  if [ -n "$prev_h" ] && [ "$h" != "$prev_h" ]; then
    if [ -n "$line" ]; then
      table_value "$h"
      case $? in
        0)
          case "$value:$line" in
            'yes:accepted' | 'no:not accepted') ;;
            *) bad "$file states '$line' for the spec folders, and the table of the Harness" \
              "versions in $doc states '$value' for Harness version $h: the line of a raise" \
              "is 'accepted' for 'yes' and 'not accepted' for 'no'" ;;
          esac ;;
        2) bad "the table of the Harness versions in $doc has no row for Harness version $h: the" \
          "check cannot compare the line of v$h.$n with it" ;;
      esac
    fi
  elif [ "$line" = "not accepted" ]; then
    bad "$file states 'not accepted' for the spec folders, and v$h.$n does not raise the Harness" \
      "version: a release that does not raise it states 'accepted'"
  fi
  [ "$h" = "$prev_h" ] || next_n=0
  if [ "$n" -gt "$next_n" ]; then
    missing="v$h.$next_n"
    [ "$((n - 1))" -eq "$next_n" ] || missing="$missing to v$h.$((n - 1))"
    bad "$notes_dir has no release notes for $missing: the releases of Harness version $h count" \
      "from 0, with no gap"
  fi
  prev_h="$h" next_n=$((n + 1)) newest="v$h.$n"
done <<RELEASES
$releases
RELEASES
[ -z "$release" ] || [ ! -f "$notes_dir/$release.md" ] || [ "$release" = "$newest" ] ||
  bad "$record names $release, and the newest release of $notes_dir is $newest: the record names" \
    "the newest release"

# The mode for the tags: each tag v<H>.<N> of the repository gives one finding at most. A tag newer
# than the record, in the order of H, then of N, as numbers, is a finding: its release notes are in
# a newer commit. A tag that is not newer and has no release notes file is a finding. A tag of
# another form is not read. Git allows no space, no newline and no glob character (*, ? and [) in
# the name of a tag, so the loop can split the list into words.
if [ -n "$tags" ]; then
  for tag in $(git tag --list); do
    is_tag "$tag" || continue
    if [ -n "$release" ] && { [ "$tag_h" -gt "$rel_h" ] ||
      { [ "$tag_h" -eq "$rel_h" ] && [ "$tag_n" -gt "$rel_n" ]; }; }; then
      bad "the repository has the tag $tag, and it is newer than $release, the release of" \
        "$record: the record names the newest release"
    elif [ ! -f "$notes_dir/$tag.md" ]; then
      bad "the repository has the tag $tag, and $notes_dir has no release notes for it" \
        "($notes_dir/$tag.md)"
    fi
  done
fi

# The tag of the record is absent, or on the checked-out commit. A tag on another commit means that
# the default branch changed with no new release.
if [ -n "$tags" ] && [ -n "$release" ] &&
  tagged="$(git rev-parse -q --verify "refs/tags/$release^{commit}")"; then
  head="$(git rev-parse -q --verify 'HEAD^{commit}')"
  [ "$tagged" = "$head" ] ||
    bad "the tag $release of $record is on the commit $(git rev-parse --short "$tagged"), and the" \
      "checked-out commit is $(git rev-parse --short "$head"): the default branch changed with no" \
      "new release (each change of the default branch is a new release: add its release notes," \
      "and name it in $record)"
fi

[ "$status" -eq 0 ] && echo "check-release: OK"
exit "$status"
