#!/usr/bin/env bash
# update-from-starter.sh - the three-way update of a copy of the starter. It takes the changes of
# the starter from one starter release to a newer one into the working tree of a copy, and keeps
# the changes of the owner of the copy.
#
# Usage: update-from-starter.sh --starter <clone> --copy <root> [--from <release or commit>]
#          [--to <release>] [--plan]
#
#   --starter <clone>    a local clone of the starter, with its tags; the script only reads it
#   --copy <root>        the root of the copy, a git work tree: the tree that the update writes
#   --from <release or commit>
#                        the from-release, for a copy with no release record: a release tag or a
#                        commit of the starter. A copy with a record updates from the release of
#                        its record; a --from that names another commit is a stop (exit 2)
#   --to <release>       the target: a release tag that is newer than the from-release. Default:
#                        the newest release that the range rule permits
#   --plan               decide each path and print the report, and write nothing
#
# A release tag is a tag v<H>.<N> of the starter: H is the Harness version of the release, N
# counts the releases of that Harness version from 0, each in decimal digits with no leading zero,
# and H is 1 or more (the rule of the release check). A tag of another form is not read. A release
# tag is newer than a release tag when it comes later in the order of H, then of N, as numbers; it
# is newer than a commit when the commit does not have it in its history. The releases in the
# range are the releases that are newer than the from-release and not newer than the target.
#
# The range rule: an update crosses at most one raise of the Harness version. A release raises it
# when its H is greater than the H of the release before it; the release before the first release
# of the range is the from-release. A release tag has its H; a commit has the Harness version of
# its version file, HARNESS_VERSION at that commit in the clone, and with no version file (or a
# file of another form) the first release of the range does not raise.
#
# The stops before any write, also in the plan mode, in this order:
#   - the from-release is unknown: no record and no --from; a record of another form than one tag
#     and one newline; a record or a --from that the clone does not have; a --from that names
#     another commit than the record (exit 2);
#   - the target is not a release tag, is not newer, or is past the range rule; with no target, no
#     release is newer (exit 2);
#   - the copy has uncommitted changes or untracked files in a path that git tracks in the base or
#     in the target: a change that git diff sees in the working tree or in the index, or a file
#     that git ls-files lists as other, with the ignore rules of the copy (exit 2);
#   - the release notes of a release in the range are missing in the target, or their line 3 is
#     not the line for the spec folders (exit 3: a fault of the starter);
#   - a release in the range states "not accepted" for the spec folders of the version before, and
#     the copy has an open spec folder: a spec folder (.scratch/<slug>/, and
#     projects/<name>/.scratch/<slug>/) with a ticket that has no terminal state, by the rule and
#     the command of docs/agents/issue-tracker.md (exit 1). The person completes or cancels each.
#
# The three trees are the starter at the base (the from-release), the starter at the target, and
# the working tree of the copy. The script compares only the paths that git tracks in the base or
# in the target, and of these only the paths that differ between the base and the target. A path
# that only the copy has is never written: a project folder, a ticket, a file of the owner. Of
# such paths the script reads only the tickets, for the last stop, when a release in the range
# states "not accepted". The rule for each path:
#   - the base and the target are equal: no change;
#   - the copy equals the target: no change;
#   - the copy equals the base: the copy takes the target (added, taken or removed);
#   - each side changed a text file: a three-way merge with git merge-file (merged, or a
#     conflict with the markers in diff3 form, labels "copy", "starter <from>", "starter <to>");
#   - each other change of both sides is a conflict, and the copy keeps its file as it is;
#   - a folder of the base that the target makes a file or a symlink: the copy takes the target
#     when it holds the folder of the base as a whole (each path below it equal to the base, and
#     no other file or folder below it, also none that git ignores), and each path below the
#     folder is removed; else it is a conflict, and nothing below the folder changes;
#   - a folder that the copy removed as a whole, and that is a folder in the base, stays removed:
#     nothing is written below it, and the report names the highest such folder once.
# The executable bit follows the same three-way rule as the content. A symlink is compared by
# its target, is written as a symlink, and is never followed, also as a folder of a path. The
# content of a copy file is compared with the blobs as git compares it: git hash-object in the
# copy, with the filters and the line ends of the copy, as git diff sees the file. The release
# record is one more path, so a copy that did not edit it takes the target.
#
# The report: one line for each release in the range, in the order of the releases, with the line
# for the spec folders of the version before from line 3 of its release notes in the target tree;
# then one line for each path that the script changed or could not change, in the order of the
# paths; then the last line. A path is from the root of the copy; a folder ends with "/".
#   release <tag> accepted    release <tag> not accepted
#   added <path>              taken <path>              removed <path>
#   merged <path>             skipped <folder>/         conflict <path> <kind>
#   update: from <from> to <to>: added <n>, taken <n>, removed <n>, merged <n>, conflict <n>,
#     skipped <n>       (the last line, one line in the output)
# <from> is the release of the record, or the --from of a copy with no record, as given; <to> is
# the target release. The kind of a conflict, from a closed set:
#   content            each side changed the same lines of a text file; the file has the markers
#   binary             each side changed a file that is not text (a NUL byte in its first 8000)
#   symlink            each side changed the target of a symlink
#   type               the path is not of one kind on the three sides (a file, a symlink, a
#                      folder), the copy has a file or a symlink in the place of a folder of the
#                      path (the line names that path), the copy changed below a folder that
#                      the target makes a file or a symlink (the line names the folder), or the
#                      path is a submodule
#   both-added         the base does not have the path, and each side added it with another
#                      content
#   removed-in-target  the target removed a path that the copy changed
#   removed-in-copy    the copy removed a path that the target changed
# The stop for the open spec folders prints the lines of the releases, one line for each open spec
# folder, and the result line:
#   open <spec folder>/
#   update: stopped: a release in the range does not accept the spec folders of the version
#     before (<releases>), and the copy has <n> open spec folders: ...   (one line)
# The plan mode writes nothing, and prints the same report.
#
# Exit status: 0 the update wrote each change, with no conflict (in the plan mode: the plan has
# no conflict); 1 a conflict remains for the person, or the open spec folders stopped the update
# before any write; 2 a usage error, or a stop that the person fixes in the call or in the copy,
# with the result line "update: usage error: <reason>"; 3 could not run, for example no git, a
# failed call of git, or a fault of the starter, with the result line "update: could not run:
# <reason>". On exit 2 and 3 there is no report. The script reads each blob that it needs before
# its first write, so a failed call of git writes nothing; a failed write of the file system is
# exit 3 too, and can leave the writes before it. A path of the base or the target that
# differs between them and holds whitespace is could not run, before any write: the starter has
# no such path, and a line of the report could not name it.
#
# The script makes no network call and asks no question. It needs git and the BSD or GNU tools,
# and runs on bash 3.2.
set -u
LC_ALL=C
export LC_ALL

usage_line="usage: update-from-starter.sh --starter <clone> --copy <root>"
usage_line="$usage_line [--from <release or commit>] [--to <release>] [--plan]"
usage() { echo "$usage_line" >&2; echo "update: usage error: $*"; exit 2; }
# refuse <reason>: exits 2 for a stop that the person fixes in the call or in the copy, with no
# usage line.
refuse() { echo "update: usage error: $*"; exit 2; }
could_not_run() { echo "update: could not run: $*"; exit 3; }

# The forms of the release tags and of the version file are in lib/release-forms.sh, beside this
# script: one_line, is_version and is_tag.
case "$0" in */*) here="${0%/*}" ;; *) here=. ;; esac
. "$here/lib/release-forms.sh" || could_not_run "cannot read $here/lib/release-forms.sh"

starter="" copy="" from="" to="" plan=0
while [ $# -gt 0 ]; do
  case "$1" in
    --starter | --copy | --from | --to)
      [ $# -ge 2 ] && [ -n "$2" ] || usage "$1 needs a value"
      case "$1" in
        --starter) starter="$2" ;;
        --copy) copy="$2" ;;
        --from) from="$2" ;;
        --to) to="$2" ;;
      esac
      shift 2
      ;;
    --plan) plan=1; shift ;;
    *) usage "unknown argument '$1'" ;;
  esac
done
[ -n "$starter" ] || usage "--starter is missing"
[ -n "$copy" ] || usage "--copy is missing"

command -v git > /dev/null 2>&1 || could_not_run "git is not on PATH"
# The git variables of the session name another repository; the script names its own.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
tmp="$(mktemp -d "${TMPDIR:-/tmp}/update-from-starter.XXXXXX")" ||
  could_not_run "cannot make a temporary folder"
trap 'rm -rf "$tmp"' EXIT
[ -d "$copy" ] || usage "the copy '$copy' is not a folder"
copy="$(cd "$copy" && pwd -P)" || usage "the copy '$copy' cannot be entered"
git -C "$starter" rev-parse --git-dir > /dev/null 2>&1 ||
  usage "the starter '$starter' is not a git repository"
# The copy is the root of a git work tree: git states its uncommitted changes.
[ "$(git -C "$copy" rev-parse --is-inside-work-tree 2> /dev/null)" = true ] &&
  [ -z "$(git -C "$copy" rev-parse --show-cdup 2> /dev/null)" ] ||
  usage "the copy '$copy' is not the root of a git work tree"

# --- The from-release ---------------------------------------------------------------------------

# tag_commit <tag>: prints the commit of the tag of the starter; fails when the tag is missing.
tag_commit() { git -C "$starter" rev-parse --verify --quiet "refs/tags/$1^{commit}"; }

# The release record of the copy names its release. A copy with no record names its from-release
# in the call: a release tag, or a commit of the starter. A copy with a record and a --from that
# names another commit stops: the record is the one base, and a second base would make the
# three-way comparison wrong with no sign. A commit has the Harness version of its version file;
# with no version file, or a file of another form, it has none.
record="$copy/STARTER_RELEASE"
release=""      # the release of the record
if [ -e "$record" ] || [ -L "$record" ]; then
  release="$(one_line "$record")" && is_tag "$release" ||
    refuse "the release record STARTER_RELEASE of the copy is not one line with one tag v<H>.<N>" \
      "and one newline at the end"
  release_base="$(tag_commit "$release")" ||
    refuse "the starter has no release $release, the release of the record STARTER_RELEASE of the" \
      "copy"
fi
from_tag=""     # the from-release when it is a release tag; empty for a commit
if [ -n "$from" ]; then
  if is_tag "$from" && base="$(tag_commit "$from")"; then
    from_tag="$from"
  else
    base="$(git -C "$starter" rev-parse --verify --quiet "$from^{commit}")" ||
      usage "the starter has no release or commit '$from'"
  fi
  [ -z "$release" ] || [ "$base" = "$release_base" ] ||
    refuse "--from names '$from', and the release record STARTER_RELEASE of the copy names" \
      "$release: give --from only for a copy with no record"
elif [ -z "$release" ]; then
  refuse "the copy has no release record STARTER_RELEASE: name the release or the commit of the" \
    "starter that the copy came from with --from"
fi
[ -z "$release" ] || from="$release" from_tag="$release" base="$release_base"
if [ -n "$from_tag" ]; then
  is_tag "$from_tag"
  from_h="$tag_h" from_n="$tag_n"
else
  from_h=""
  if git -C "$starter" cat-file blob "$base:HARNESS_VERSION" > "$tmp/version" 2> /dev/null; then
    from_h="$(one_line "$tmp/version")" && is_version "$from_h" || from_h=""
  fi
fi

# --- The target ---------------------------------------------------------------------------------

# The target is a release tag of the starter, newer than the from-release, and within the range
# rule (see "The releases in the range"). With no target, the target is the newest release that
# the range rule permits.
if [ -n "$to" ]; then
  is_tag "$to" && target="$(tag_commit "$to")" ||
    refuse "the target '$to' is not a release tag of the starter: a tag v<H>.<N>"
fi

mkdir "$tmp/blob" || could_not_run "cannot make a temporary folder"

nl='
'
tab="$(printf '\t')"

# --- The releases in the range ------------------------------------------------------------------

# The releases in the range are the release tags of the starter that are newer than the
# from-release and not newer than the target, in the order of H, then of N, as numbers. A release
# tag is newer than a release tag when it comes later in that order, and newer than a commit when
# the commit does not have it in its history. Each one has its line for the spec folders of the
# version before on line 3 of its release notes in the target tree: no release notes file is ever
# deleted.
git -C "$starter" for-each-ref --format='%(refname)' refs/tags > "$tmp/tags" ||
  could_not_run "git for-each-ref failed for the tags of the starter"
merged="$nl"    # for a commit: the tags in its history, one on each line
if [ -z "$from_tag" ]; then
  git -C "$starter" for-each-ref --format='%(refname)' --merged "$base" refs/tags > "$tmp/merged" ||
    could_not_run "git for-each-ref failed for the tags in the history of '$from'"
  merged="$nl$(cat "$tmp/merged")$nl"
fi
newer=""        # the release tags that are newer than the from-release: "<H> <N> <tag>" lines
while IFS= read -r ref; do
  is_tag "${ref#refs/tags/}" || continue
  if [ -n "$from_tag" ]; then
    [ "$tag_h" -gt "$from_h" ] || { [ "$tag_h" -eq "$from_h" ] && [ "$tag_n" -gt "$from_n" ]; } ||
      continue
  else
    case "$merged" in *"$nl$ref$nl"*) continue ;; esac
  fi
  newer="$newer$tag_h $tag_n ${ref#refs/tags/}$nl"
done < "$tmp/tags"

# The range rule: an update crosses at most one raise of the Harness version. A release raises it
# when its H is greater than the H of the release before it, and the release before the first
# release of the range is the from-release. The walk finds the range of the target, and the
# newest release that the rule permits.
prev_h="$from_h" raises=0 raised="" range="" found=0 permitted="" permitted_range=""
while read -r h n t; do
  [ -n "$t" ] || continue
  if [ -n "$prev_h" ] && [ "$h" -gt "$prev_h" ]; then
    raises=$((raises + 1)) raised="$raised${raised:+, }$t"
  fi
  prev_h="$h" range="$range$t$nl"
  [ "$raises" -gt 1 ] || permitted="$t" permitted_range="$range"
  if [ "$t" = "$to" ]; then found=1; break; fi
done <<NEWER
$(printf '%s' "$newer" | sort -k1,1n -k2,2n)
NEWER
if [ -z "$to" ]; then
  [ -n "$permitted" ] || refuse "no release of the starter is newer than $from"
  to="$permitted" range="$permitted_range"
  target="$(tag_commit "$to")" || could_not_run "git rev-parse failed for the release $to"
else
  [ "$found" -eq 1 ] || refuse "the target $to is not newer than the from-release $from"
  [ "$raises" -le 1 ] ||
    refuse "the range from $from to $to crosses more than one raise of the Harness version" \
      "($raised): an update crosses at most one; the newest target that the range rule permits is" \
      "$permitted"
fi

# --- The stops before any write -----------------------------------------------------------------

# The copy has uncommitted changes or untracked files in a path that the update compares: a path
# that git tracks in the base or in the target. The work of the owner in progress never mixes with
# the update. A path that only the copy has does not count. A change is what git diff sees, in the
# working tree and in the index, as the rest of the script compares content: git status also lists
# a file whose content git sees as equal (for example other line ends with core.autocrlf). An
# untracked file is one that git ls-files lists as other, with the ignore rules of the copy.
{ git -C "$starter" ls-tree --full-tree -r -z --name-only "$base" &&
  git -C "$starter" ls-tree --full-tree -r -z --name-only "$target"; } > "$tmp/paths" ||
  could_not_run "git ls-tree failed for '$from' and '$to'"
tr '\000' '\n' < "$tmp/paths" | sort -u > "$tmp/compared"
copy_git() { git --no-optional-locks -C "$copy" "$@"; }
{ copy_git diff --name-only -z --no-renames --no-ext-diff --no-color &&
  copy_git diff --cached --name-only -z --no-renames --no-ext-diff --no-color &&
  copy_git ls-files --others --exclude-standard -z; } \
  > "$tmp/changed.z" 2> "$tmp/changed.err" ||
  could_not_run "git diff or git ls-files failed in the copy: $(head -n 1 "$tmp/changed.err")"
tr '\000' '\n' < "$tmp/changed.z" | sort -u > "$tmp/changed"
dirty="$(comm -12 "$tmp/compared" "$tmp/changed")"
if [ -n "$dirty" ]; then
  count="$(($(printf '%s\n' "$dirty" | wc -l)))" paths=paths
  [ "$count" -ne 1 ] || paths=path
  refuse "the copy has uncommitted changes or untracked files in $count $paths that the update" \
    "compares (first: $(printf '%s\n' "$dirty" | head -n 1)): commit or remove them before the" \
    "update"
fi

# The line for the spec folders of each release in the range.
spec_line='Spec folders of the version before:'
releases=""     # the report lines of the releases in the range
not_accepted="" # the releases in the range that state "not accepted"
for r in $range; do
  git -C "$starter" cat-file blob "$target:docs/releases/$r.md" > "$tmp/notes" 2> /dev/null ||
    could_not_run "the target $to has no release notes for $r (docs/releases/$r.md)"
  case "$(sed -n 3p "$tmp/notes")" in
    "$spec_line accepted") releases="${releases}release $r accepted$nl" ;;
    "$spec_line not accepted") releases="${releases}release $r not accepted$nl"
      not_accepted="$not_accepted${not_accepted:+, }$r" ;;
    *) could_not_run "line 3 of the release notes of $r in the target $to is not the line for" \
      "the spec folders" ;;
  esac
done

# A release in the range states "not accepted", and the copy has an open spec folder: a spec
# folder, at the root or in a project folder, with a ticket that has no terminal state. The rule
# and the command are those of docs/agents/issue-tracker.md: a ticket is a .md file below the
# issues folder of the spec folder, and it has a terminal state when a line matches the pattern
# of the Status line with done or wontfix. The script reads the tickets only in this case, and
# writes nothing. The person completes or cancels each open spec folder first (exit 1).
if [ -n "$not_accepted" ]; then
  terminal='^\*{0,2}Status:\*{0,2} *`?(done|wontfix)\b'
  open="" n_open=0
  for dir in "$copy"/.scratch/*/issues "$copy"/projects/*/.scratch/*/issues; do
    [ -d "$dir" ] || continue
    folder="${dir#"$copy"/}"
    tickets="$(grep -rLE --include='*.md' "$terminal" "$dir" 2> "$tmp/grep.err")"
    [ "$?" -le 1 ] ||
      could_not_run "grep failed for the tickets of '$folder': $(head -n 1 "$tmp/grep.err")"
    [ -n "$tickets" ] || continue
    open="${open}open ${folder%/issues}/$nl" n_open=$((n_open + 1))
  done
  if [ "$n_open" -gt 0 ]; then
    folders="open spec folders"
    [ "$n_open" -ne 1 ] || folders="open spec folder"
    printf '%s' "$releases$open"
    echo "update: stopped: a release in the range does not accept the spec folders of the" \
      "version before ($not_accepted), and the copy has $n_open $folders: complete or cancel" \
      "each one before the update"
    exit 1
  fi
fi

git -C "$starter" diff-tree -r -z --no-renames "$base" "$target" > "$tmp/diff" ||
  could_not_run "git diff-tree failed for '$from' and '$to'"
git -C "$starter" ls-tree -r -d -z --name-only "$base" > "$tmp/folders" ||
  could_not_run "git ls-tree failed for '$from'"
base_folders="$nl$(tr '\000' '\n' < "$tmp/folders")$nl"
git -C "$starter" ls-tree -r -d -z --name-only "$target" > "$tmp/folders" ||
  could_not_run "git ls-tree failed for '$to'"
target_folders="$nl$(tr '\000' '\n' < "$tmp/folders")$nl"

# --- Decide each path, and write nothing --------------------------------------------------------

added=0 taken=0 removed=0 merged=0 conflict=0 skipped=0
lines=""        # the report lines of the paths, in the order of the paths
removing="$nl"  # each path that this update removes, one on each line
n_rm=0          # the paths to remove: rm_path[i]
n_wr=0          # the paths to write: wr_path[i], wr_mode[i], wr_src[i]

line() { lines="$lines$1$nl"; }

# fetch <oid>: the blob of the starter in $tmp/blob/<oid>.
fetch() {
  [ -f "$tmp/blob/$1" ] && return 0
  git -C "$starter" cat-file blob "$1" > "$tmp/blob/$1.part" &&
    mv "$tmp/blob/$1.part" "$tmp/blob/$1" ||
    could_not_run "git cat-file failed for the blob $1 of '$path'"
}

# walk <path>: reads the folders of the path in the copy, from the root down. Sets gone to the
# highest folder that the copy does not have and that is a folder in the base, or blocked to the
# first folder that the copy has as a file or a symlink, and that this update does not remove,
# or replaced to the first folder that the copy has as a file or a symlink that this update
# removes: the copy then has no entry of the path.
walk() {
  local rest="$1" d=""
  gone="" blocked="" replaced=""
  while :; do
    case "$rest" in */*) ;; *) return 0 ;; esac
    d="${d:+$d/}${rest%%/*}"
    rest="${rest#*/}"
    if [ -d "$copy/$d" ] && [ ! -L "$copy/$d" ]; then
      continue
    elif [ -e "$copy/$d" ] || [ -L "$copy/$d" ]; then
      case "$removing" in *"$nl$d$nl"*) replaced="$d"; return 0 ;; esac
      blocked="$d"
      return 0
    else
      case "$base_folders" in *"$nl$d$nl"*) gone="$d" ;; esac
      return 0
    fi
  done
}

# read_copy_entry <path>: sets copy_entry to the entry of the path in the copy: "-" when the
# copy does not have it, "<mode> <oid>" for a file or a symlink as git would record it, "folder"
# for a folder, and "other" for another kind of file. A symlink is read with readlink, and never
# followed.
read_copy_entry() {
  local f="$copy/$1" perm mode oid
  if [ -L "$f" ]; then
    oid="$(printf '%s' "$(readlink "$f")" | git hash-object --stdin)" ||
      could_not_run "git hash-object failed for '$1'"
    copy_entry="120000 $oid"
  elif [ -f "$f" ]; then
    perm="$(ls -ld "$f")"
    case "${perm:3:1}" in x | s) mode=100755 ;; *) mode=100644 ;; esac
    oid="$(cd "$copy" && git hash-object -- "$1" 2> /dev/null)" ||
      could_not_run "git hash-object failed for '$1'"
    copy_entry="$mode $oid"
  elif [ -d "$f" ]; then
    copy_entry=folder
  elif [ -e "$f" ]; then
    copy_entry=other
  else
    copy_entry=-
  fi
}

# under <set> <path>: true when a folder of the path is a line of the set.
under() {
  local d="$2"
  while case "$d" in */*) true ;; *) false ;; esac; do
    d="${d%/*}"
    case "$1" in *"$nl$d$nl"*) return 0 ;; esac
  done
  return 1
}

# holds_base_folder <folder>: true when the copy holds the folder of the base as a whole: each
# file, symlink and folder that git tracks below it in the base, with the same entry, and no
# other path below it, also none that git ignores. The update can then replace the folder, and
# no file of the owner goes.
holds_base_folder() {
  local folder="$1" entry sub n=0 found
  git -C "$starter" ls-tree -r -t -z "$base:$folder" > "$tmp/held" ||
    could_not_run "git ls-tree failed for the folder '$folder' of '$from'"
  while IFS= read -r -d '' entry; do
    sub="$folder/${entry#*"$tab"}"
    n=$((n + 1))
    set -- ${entry%%"$tab"*}
    case "$2" in
      tree) [ -d "$copy/$sub" ] && [ ! -L "$copy/$sub" ] || return 1 ;;
      blob) read_copy_entry "$sub"; [ "$copy_entry" = "$1 $3" ] || return 1 ;;
      *) return 1 ;;
    esac
  done < "$tmp/held"
  find "$copy/$folder" -mindepth 1 -print0 > "$tmp/found" 2> /dev/null || return 1
  found="$(($(tr -cd '\000' < "$tmp/found" | wc -c)))"
  [ "$found" -eq "$n" ]
}

# clash <kind>: the path is a conflict of this kind, and the copy file stays as it is.
clash() { conflict=$((conflict + 1)); line "conflict $path $1"; }

# write_later <mode> <source>: writes the path in the copy with the mode and the content of the
# source file. The source $mode_only keeps the content of the copy, and sets only the executable
# bit of the mode.
mode_only=""
write_later() {
  wr_path[n_wr]="$path" wr_mode[n_wr]="$1" wr_src[n_wr]="$2"
  n_wr=$((n_wr + 1))
}

# is_binary <file>: git reads a file as not text when its first 8000 bytes hold a NUL byte.
is_binary() {
  local all text
  all="$(($(head -c 8000 "$1" | wc -c)))"
  text="$(($(head -c 8000 "$1" | tr -d '\000' | wc -c)))"
  [ "$all" -ne "$text" ]
}

# kind_of <mode>: file or symlink, as the mode of git says; another mode is other.
kind_of() {
  case "$1" in
    100644 | 100755) echo file ;;
    120000) echo symlink ;;
    *) echo other ;;
  esac
}

skipped_folders="$nl"
blocked_folders="$nl"
kept_folders="$nl"   # each folder of the base that the copy keeps in the place of a file
n_merge=0

while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
  # The starter has no path with whitespace, and a line of the report could not name one.
  case "$path" in
    *[[:space:]]*)
      could_not_run "the starter path '$path' has whitespace, and a report line cannot name it" ;;
  esac
  set -- $meta
  base_mode="${1#:}" target_mode="$2" base_oid="$3" target_oid="$4"
  base_entry=- target_entry=-
  [ "$base_mode" = 000000 ] || base_entry="$base_mode $base_oid"
  [ "$target_mode" = 000000 ] || target_entry="$target_mode $target_oid"

  # A folder that the copy keeps in the place of a file of the target: its line is given.
  under "$kept_folders" "$path" && continue
  walk "$path"
  if [ -n "$gone" ]; then
    # A folder that the copy removed as a whole stays removed: one line for the folder.
    [ "$target_entry" = - ] && continue
    case "$skipped_folders" in *"$nl$gone$nl"*) continue ;; esac
    skipped_folders="$skipped_folders$gone$nl"
    skipped=$((skipped + 1)); line "skipped $gone/"
    continue
  fi
  if [ -n "$blocked" ]; then
    # A folder that the copy made a file or a symlink: one conflict line for the folder.
    [ "$target_entry" = - ] && continue
    case "$blocked_folders" in *"$nl$blocked$nl"*) continue ;; esac
    blocked_folders="$blocked_folders$blocked$nl"
    conflict=$((conflict + 1)); line "conflict $blocked type"
    continue
  fi

  if [ -n "$replaced" ]; then copy_entry=-; else read_copy_entry "$path"; fi
  [ "$copy_entry" = "$target_entry" ] && continue
  # A folder in the place of a file that the target removed: the copy has no file there, as the
  # target. The files in the folder are paths of their own.
  [ "$copy_entry" = folder ] && [ "$target_entry" = - ] && continue
  case "$base_mode $target_mode" in *160000*) clash type; continue ;; esac
  # A folder of the base that the target makes a file or a symlink. A copy that holds the folder
  # of the base as a whole takes the target, and each path below the folder is removed as a path
  # of its own. Else the copy keeps its folder as it is, and nothing below it changes.
  if [ "$copy_entry" = folder ] && [ "$base_entry" = - ]; then
    case "$base_folders" in
      *"$nl$path$nl"*)
        if holds_base_folder "$path"; then
          fetch "$target_oid"
          write_later "$target_mode" "$tmp/blob/$target_oid"
          added=$((added + 1)); line "added $path"
        else
          kept_folders="$kept_folders$path$nl"
          clash type
        fi
        continue ;;
    esac
  fi
  if [ "$copy_entry" = "$base_entry" ]; then
    if [ "$target_entry" = - ]; then
      rm_path[n_rm]="$path"; n_rm=$((n_rm + 1))
      removing="$removing$path$nl"
      removed=$((removed + 1)); line "removed $path"
    else
      fetch "$target_oid"
      write_later "$target_mode" "$tmp/blob/$target_oid"
      if [ "$base_entry" = - ]; then added=$((added + 1)); line "added $path"
      else taken=$((taken + 1)); line "taken $path"; fi
    fi
    continue
  fi

  # Each side changed the path.
  case "$copy_entry" in folder | other) clash type; continue ;; esac
  if [ "$base_entry" = - ]; then clash both-added; continue; fi
  if [ "$target_entry" = - ]; then
    # A file that the target makes a folder: the type changed. Its one line is given here, so
    # the paths below it give none.
    case "$target_folders" in
      *"$nl$path$nl"*) blocked_folders="$blocked_folders$path$nl"; clash type; continue ;;
    esac
    clash removed-in-target
    continue
  fi
  if [ "$copy_entry" = - ]; then clash removed-in-copy; continue; fi
  copy_mode="${copy_entry%% *}" copy_oid="${copy_entry#* }"
  kind="$(kind_of "$base_mode")"
  if [ "$kind" != "$(kind_of "$target_mode")" ] || [ "$kind" != "$(kind_of "$copy_mode")" ]; then
    clash type
    continue
  fi
  if [ "$kind" = symlink ]; then clash symlink; continue; fi

  # Two text files: the executable bit and the content each follow the three-way rule. The
  # executable bit has two values, so it never conflicts.
  mode="$copy_mode"
  [ "$copy_mode" != "$base_mode" ] || mode="$target_mode"
  if [ "$copy_oid" = "$base_oid" ]; then
    fetch "$target_oid"
    write_later "$mode" "$tmp/blob/$target_oid"
  elif [ "$target_oid" = "$base_oid" ] || [ "$target_oid" = "$copy_oid" ]; then
    [ "$mode" != "$copy_mode" ] || continue
    write_later "$mode" "$mode_only"
  else
    fetch "$base_oid"
    fetch "$target_oid"
    if is_binary "$tmp/blob/$base_oid" || is_binary "$tmp/blob/$target_oid" ||
      is_binary "$copy/$path"; then
      clash binary
      continue
    fi
    n_merge=$((n_merge + 1))
    result="$tmp/merge.$n_merge"
    (cd "$tmp" && git merge-file -p -q --diff3 -L copy -L "starter $from" -L "starter $to" \
      "$copy/$path" "$tmp/blob/$base_oid" "$tmp/blob/$target_oid") > "$result" 2> "$tmp/merge.err"
    status=$?
    [ "$status" -le 127 ] ||
      could_not_run "git merge-file failed for '$path': $(head -n 1 "$tmp/merge.err")"
    write_later "$mode" "$result"
    if [ "$status" -gt 0 ]; then clash content; continue; fi
  fi
  merged=$((merged + 1)); line "merged $path"
done < "$tmp/diff"

# --- Write --------------------------------------------------------------------------------------

if [ "$plan" -eq 0 ]; then
  i=0
  while [ "$i" -lt "$n_rm" ]; do
    path="${rm_path[i]}"
    rm -f "$copy/$path" || could_not_run "cannot remove '$path'"
    # The folders that the removal left empty go, as in a checkout of git.
    d="$path"
    while case "$d" in */*) true ;; *) false ;; esac; do
      d="${d%/*}"
      rmdir "$copy/$d" 2> /dev/null || break
    done
    i=$((i + 1))
  done
  i=0
  while [ "$i" -lt "$n_wr" ]; do
    path="${wr_path[i]}" dest="$copy/${wr_path[i]}"
    if [ "${wr_src[i]}" = "$mode_only" ]; then
      case "${wr_mode[i]}" in 100755) chmod +x "$dest" ;; *) chmod a-x "$dest" ;; esac ||
        could_not_run "cannot set the mode of '$path'"
      i=$((i + 1))
      continue
    fi
    case "$path" in
      */*) mkdir -p "$copy/${path%/*}" || could_not_run "cannot make the folder of '$path'" ;;
    esac
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      rm -f "$dest" || could_not_run "cannot replace '$path'"
    fi
    case "${wr_mode[i]}" in
      120000) ln -s "$(cat "${wr_src[i]}")" "$dest" ;;
      100755) cat "${wr_src[i]}" > "$dest" && chmod +x "$dest" ;;
      *) cat "${wr_src[i]}" > "$dest" ;;
    esac || could_not_run "cannot write '$path'"
    i=$((i + 1))
  done
fi

printf '%s' "$releases$lines"
echo "update: from $from to $to: added $added, taken $taken, removed $removed, merged $merged," \
  "conflict $conflict, skipped $skipped"
[ "$conflict" -eq 0 ] || exit 1
exit 0
