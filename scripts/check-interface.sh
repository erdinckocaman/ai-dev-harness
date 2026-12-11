#!/usr/bin/env bash
# Checks that the version file, the interface document and the callable skills of the tree are
# in step (docs/harness-interface.md, "The interface check").
#
# Usage: scripts/check-interface.sh [harness root]   (default: the repository of this script)
#
# It fails (exit 1) when:
#   - HARNESS_VERSION is missing, or is not one line with one positive whole number in decimal
#     digits, with no leading zero, and one newline at the end;
#   - docs/harness-interface.md is missing, has no line of the pair
#     ("This tree: Harness version <n>, contract version <n>."), has more than one, or states a
#     pair that differs from HARNESS_VERSION or from MS_KIT_CONTRACT_VERSION of the harness core
#     (kit/scripts/lib/service-env.sh);
#   - a skill of the table of the callable skills in the document is not in the catalog
#     (.agents/skills/<name>/SKILL.md), has no section "## Arguments", has no section
#     "## Result", or has a Result section that does not name a common field or a field of its
#     row;
#   - the document has no list of the common fields of a result block;
#   - a skill of the catalog has a Result section and is not in the table;
#   - the document has no table of the Harness versions, or the table has no column "Accepts the
#     spec folders of the version before", has a row with a Harness version that is not a
#     positive whole number, or has a value of that column outside the value set: "yes" or "no"
#     for a version after 1, and "—" (the em dash, U+2014) for version 1.
# The check reads the two tables and the common fields from the document, and the contract
# version from the core: it holds no copy of a table, of a field name or of a version. Of the
# column of the spec folders, it holds only the value set. lib/harness-versions.sh reads the
# table of the Harness versions. Exit 0 prints "check-interface: OK"; exit 2 is a usage error.
set -u

usage() { echo "usage: $0 [harness root]" >&2; exit 2; }
[ $# -le 1 ] || usage
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$root" ] || usage
. "$(dirname "$0")/lib/harness-versions.sh" || exit 2
cd "$root" || exit 2
# The bracket expressions below list their characters; C makes the tools read bytes.
LC_ALL=C
export LC_ALL

doc=docs/harness-interface.md
core=kit/scripts/lib/service-env.sh
pair_form='This tree: Harness version <n>, contract version <n>.'
pair_re='^This tree: Harness version ([0123456789]+), contract version ([0123456789]+)\.$'

status=0
bad() { printf 'FAIL: %s\n' "$*"; status=1; }

# The version file. read succeeds only when a newline ends the first line, and the byte count
# finds each other byte (a NUL byte, which read drops, too).
version=""
if [ ! -f HARNESS_VERSION ]; then
  bad "HARNESS_VERSION is missing: the tree states no Harness version"
else
  number=""
  IFS= read -r number < HARNESS_VERSION || number=""
  case "$number" in
    '' | 0* | *[!0123456789]*) number="" ;;
  esac
  if [ -n "$number" ] && [ "$(($(wc -c < HARNESS_VERSION)))" -eq "$((${#number} + 1))" ]; then
    version="$number"
  else
    bad "HARNESS_VERSION does not have the form of the version file: one line with one" \
      "positive whole number in decimal digits, with no leading zero, and one newline at the end"
  fi
fi

# The contract version of the harness core, as the core sets it.
contract="$("${BASH:-bash}" -c 'unset MS_KIT_CONTRACT_VERSION; . "$1" >/dev/null 2>&1
  printf "%s" "${MS_KIT_CONTRACT_VERSION-}"' _ "$core" 2>/dev/null)"
[ -n "$contract" ] ||
  bad "the harness core states no contract version: MS_KIT_CONTRACT_VERSION in $core"

# The pair that the interface document states, in its one line of fixed form.
if [ ! -f "$doc" ]; then
  bad "$doc is missing: the tree has no interface document"
else
  pairs="$(sed -n -E "s/$pair_re/\1 \2/p" "$doc")"
  count="$(($(printf '%s\n' "$pairs" | wc -l)))"
  if [ -z "$pairs" ]; then
    bad "$doc has no line of the form '$pair_form'"
  elif [ "$count" -gt 1 ]; then
    bad "$doc has $count lines of the form '$pair_form'; it must have one"
  else
    doc_version="${pairs% *}"
    doc_contract="${pairs#* }"
    [ -z "$version" ] || [ "$doc_version" = "$version" ] ||
      bad "$doc states Harness version $doc_version, and HARNESS_VERSION holds $version"
    [ -z "$contract" ] || [ "$doc_contract" = "$contract" ] ||
      bad "$doc states contract version $doc_contract, and the harness core implements contract" \
        "version $contract (MS_KIT_CONTRACT_VERSION in $core)"
  fi
fi

# The table of the Harness versions: the Harness version of each row, and its value in the column
# of the spec folders of the version before. The tools compare bytes, so a hyphen and an en dash
# are not the em dash.
if [ -f "$doc" ]; then
  versions="$(harness_versions "$doc")"
  case $? in
    3) bad "$doc has no table of the Harness versions (a header row with the first cell" \
      "'Harness version')" ;;
    4) bad "the table of the Harness versions in $doc has no column '$HARNESS_VERSIONS_COLUMN'" ;;
  esac
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    row_version="${row%%|*}"
    row_value="${row#*|}"
    case "$row_version" in
      '' | 0* | *[!0123456789]*)
        bad "the table of the Harness versions in $doc has a row with the Harness version" \
          "'$row_version': a Harness version is a positive whole number in decimal digits, with" \
          "no leading zero"
        continue ;;
    esac
    states="the table of the Harness versions in $doc states '$row_value' for Harness version"
    states="$states $row_version in the column '$HARNESS_VERSIONS_COLUMN'"
    if [ "$row_version" = 1 ]; then
      [ "$row_value" = '—' ] || bad "$states: the value for version 1 is '—' (the em dash)," \
        "because version 1 has no version before"
    else
      case "$row_value" in
        yes | no) ;;
        *) bad "$states: the value for a version after 1 is 'yes' or 'no'" ;;
      esac
    fi
  done <<ROWS
$versions
ROWS
fi

# table_rows: one line "<skill> <field>..." for each row of the table of the callable skills in
# the interface document: the table under the header row below. A skill and a field are names
# in backticks; the fields are those of the third column.
table_rows() {
  awk '
    /^\| *Skill *\| *Arguments *\| *Fields after the three common fields *\| *$/ { table = 1; next }
    table && /^\|[-|: ]*$/ { next }
    table && /^\|/ {
      split($0, cell, "|")
      line = cell[2]
      gsub(/[` ]/, "", line)
      rest = cell[4]
      while (match(rest, /`[^`]+`/)) {
        line = line " " substr(rest, RSTART + 1, RLENGTH - 2)
        rest = substr(rest, RSTART + RLENGTH)
      }
      print line
      next
    }
    table { exit }
  ' "$doc"
}

# skill_facts <SKILL.md>: the line "arguments" for a section "## Arguments", "result" for a
# section "## Result", and "field <name>" for each field that the Result section names: a line
# "<name>: <value>" in a fenced block of the section. A section ends at the next heading of
# level 1 or 2. A heading or a fence starts at the left margin; a heading in a fenced block is
# no heading.
skill_facts() {
  awk '
    /^```/ { fence = !fence; next }
    !fence && /^##? / {
      section = $0
      if ($0 == "## Arguments") print "arguments"
      if ($0 == "## Result") print "result"
      next
    }
    fence && section == "## Result" && match($0, /^[A-Za-z0-9_-]+:/) {
      rest = substr($0, RLENGTH + 1)
      if (rest == "" || substr(rest, 1, 1) == " ") print "field " substr($0, 1, RLENGTH - 1)
    }
  ' "$1"
}
has() { printf '%s\n' "$facts" | grep -qxF -- "$1"; }

# common_fields: the name of each common field of a result block, from the list of the interface
# document under the line "- **The three common fields:**": the name in backticks at the start
# of each item. A line in a fenced block is no part of the list.
common_fields() {
  awk '
    /^```/ { fence = !fence; next }
    fence { next }
    $0 == "- **The three common fields:**" { list = 1; next }
    list && /^  +- `[^`]+`/ { name = $0; sub(/^ +- `/, "", name); sub(/`.*/, "", name); print name; next }
    list && /^   / { next }
    list { exit }
  ' "$doc"
}

# The callable skills: each skill of the table, and each skill with a Result section.
if [ -f "$doc" ]; then
  rows="$(table_rows)"
  [ -n "$rows" ] || bad "$doc has no table of the callable skills (the header row" \
    "'| Skill | Arguments | Fields after the three common fields |')"
  common="$(common_fields)"
  [ -n "$common" ] || bad "$doc has no list of the three common fields (the line" \
    "'- **The three common fields:**', then one item for each field)"
  listed=" "
  while read -r name fields; do
    [ -n "$name" ] || continue
    listed+="$name "
    file=".agents/skills/$name/SKILL.md"
    if [ ! -f "$file" ]; then
      bad "the table of the callable skills lists '$name', and the catalog has no $file"
      continue
    fi
    facts="$(skill_facts "$file")"
    has arguments || bad "$file has no \"Arguments\" section (a line '## Arguments')"
    if ! has result; then
      bad "$file has no \"Result\" section (a line '## Result')"
      continue
    fi
    for field in $common $fields; do
      has "field $field" || bad "the \"Result\" section of $file does not name the field '$field'"
    done
  done <<ROWS
$rows
ROWS

  for file in .agents/skills/*/SKILL.md; do
    [ -f "$file" ] || continue
    name="${file#.agents/skills/}"
    name="${name%/SKILL.md}"
    case "$listed" in *" $name "*) continue ;; esac
    facts="$(skill_facts "$file")"
    has result && bad "$file has a \"Result\" section, and the table of the callable skills" \
      "does not list '$name'"
  done
fi

[ "$status" -eq 0 ] && echo "check-interface: OK"
exit "$status"
