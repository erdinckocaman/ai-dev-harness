#!/usr/bin/env bash
# Tests for check-interface.sh: builds small harness trees in a temp folder and asserts the exit
# status and the finding of the check for each.
# Usage: scripts/test-check-interface.sh
set -u
here="$(cd "$(dirname "$0")" && pwd)"
check="$here/check-interface.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0

# skill <tree> <name>: a skill of the catalog with no "Arguments" and no "Result" section.
skill() {
  mkdir -p "$1/.agents/skills/$2"
  printf -- '---\nname: %s\ndescription: The skill %s.\n---\n\nDo the work.\n' "$2" "$2" \
    > "$1/.agents/skills/$2/SKILL.md"
}

# callable <tree> <name> [<field>...]: a skill with an "Arguments" section, and a "Result"
# section that names the three common fields and each field, in the form of the interface
# document: a fenced template of the result block.
callable() {
  local t="$1" name="$2" field; shift 2
  skill "$t" "$name"
  {
    printf '\n## Arguments\n\nThe spec file.\n\n## Result\n\nEnd with this block.\n\n'
    printf '```text\nresult: %s\noutcome: done | stopped\nreason: <one line>\n' "$name"
    for field in "$@"; do printf '%s: <value>\n' "$field"; done
    printf '```\n'
  } >> "$t/.agents/skills/$name/SKILL.md"
}

# A tree in step: Harness version 1 with contract version 1, the table of the Harness versions
# with the row of version 1, two callable skills (alpha, beta) and one other skill (gamma). The
# callable skills are not the ones of the starter: the check reads the table of the document.
new_tree() {
  local t="$tmp/$1"
  mkdir -p "$t/docs" "$t/kit/scripts/lib"
  printf '1\n' > "$t/HARNESS_VERSION"
  printf 'MS_KIT_CONTRACT_VERSION=1\n' > "$t/kit/scripts/lib/service-env.sh"
  cat > "$t/docs/harness-interface.md" <<'DOC'
# The interface

This tree: Harness version 1, contract version 1.

## The Harness versions

| Harness version | Contract version | Accepts the spec folders of the version before | What changed |
|---|---|---|---|
| 1 | 1 | — | The first version |

## The callable skills

| Skill | Arguments | Fields after the three common fields |
|---|---|---|
| `alpha` | None | `spec` |
| `beta` | The spec file, `--fast` | `spec`, `tickets-done` |

## The result block

- **The three common fields:**
  - `result` is the name of the skill.
  - `outcome` is `done` or `stopped`.
  - `reason` is one line. It is empty when the outcome is
    `done`.
- **The values.** A path starts at the root of the harness.

The next section.
DOC
  callable "$t" alpha spec
  callable "$t" beta spec tickets-done
  skill "$t" gamma
  echo "$t"
}

# replace <file> <sed script>: edits a file in place, with the BSD sed and the GNU sed.
replace() { sed "$2" "$1" > "$1.new" && mv "$1.new" "$1"; }

# version_row <tree> <row>: adds a row after the row of version 1 of the table of the Harness
# versions.
version_row() {
  local f="$1/docs/harness-interface.md"
  awk -v row="$2" '{ print } /^\| 1 \|/ { print row }' "$f" > "$f.new" && mv "$f.new" "$f"
}

# expect <exit> <name> <tree or argument> [<text that the output must hold>]
expect() {
  local want="$1" name="$2" tree="$3" text="${4:-}" out got
  out="$("$check" "$tree" 2>&1)"; got=$?
  if [ "$got" -ne "$want" ]; then
    fail=$((fail + 1)); printf 'FAIL %s: want exit %s, got %s\n%s\n' "$name" "$want" "$got" "$out"
  elif [ -n "$text" ] && ! printf '%s\n' "$out" | grep -qF -- "$text"; then
    fail=$((fail + 1)); printf 'FAIL %s: the output does not hold: %s\n%s\n' "$name" "$text" "$out"
  else
    pass=$((pass + 1))
  fi
}

t=$(new_tree ok)
expect 0 "a tree in step passes" "$t" "check-interface: OK"

expect 2 "a root that is not a folder is a usage error" "$tmp/none" "usage:"

# The version file: one positive whole number in decimal digits, no leading zero, one newline.
form="HARNESS_VERSION does not have the form of the version file"
t=$(new_tree no-file); rm "$t/HARNESS_VERSION"
expect 1 "no version file fails" "$t" "HARNESS_VERSION is missing"
t=$(new_tree empty); : > "$t/HARNESS_VERSION"
expect 1 "an empty version file fails" "$t" "$form"
t=$(new_tree two-lines); printf '1\n1\n' > "$t/HARNESS_VERSION"
expect 1 "a version file with two lines fails" "$t" "$form"
t=$(new_tree blank-line); printf '1\n\n' > "$t/HARNESS_VERSION"
expect 1 "a version file with a blank line fails" "$t" "$form"
t=$(new_tree word); printf 'one\n' > "$t/HARNESS_VERSION"
expect 1 "a word fails" "$t" "$form"
t=$(new_tree key); printf 'HARNESS_VERSION=1\n' > "$t/HARNESS_VERSION"
expect 1 "a key fails" "$t" "$form"
t=$(new_tree leading-zero); printf '01\n' > "$t/HARNESS_VERSION"
expect 1 "a leading zero fails" "$t" "$form"
t=$(new_tree zero); printf '0\n' > "$t/HARNESS_VERSION"
expect 1 "zero fails" "$t" "$form"
t=$(new_tree no-newline); printf '1' > "$t/HARNESS_VERSION"
expect 1 "a version file with no newline at the end fails" "$t" "$form"
t=$(new_tree crlf); printf '1\r\n' > "$t/HARNESS_VERSION"
expect 1 "a carriage return fails" "$t" "$form"
t=$(new_tree spaces); printf ' 1\n' > "$t/HARNESS_VERSION"
expect 1 "a space fails" "$t" "$form"
t=$(new_tree nul); printf '1\000\n' > "$t/HARNESS_VERSION"
expect 1 "a NUL byte fails" "$t" "$form"

# The pair that the interface document states, in its one line of fixed form.
doc=docs/harness-interface.md
t=$(new_tree doc-harness); replace "$t/$doc" 's/Harness version 1,/Harness version 2,/'
expect 1 "a document with another Harness version fails" "$t" \
  "$doc states Harness version 2, and HARNESS_VERSION holds 1"
t=$(new_tree doc-contract); replace "$t/$doc" 's/contract version 1\./contract version 2./'
expect 1 "a document with another contract version fails" "$t" \
  "$doc states contract version 2, and the harness core implements contract version 1"
t=$(new_tree other-pair); printf '3\n' > "$t/HARNESS_VERSION"
printf 'MS_KIT_CONTRACT_VERSION=2\n' > "$t/kit/scripts/lib/service-env.sh"
replace "$t/$doc" 's/version 1, contract version 1\./version 3, contract version 2./'
expect 0 "the versions come from the version file and the core" "$t" "check-interface: OK"
t=$(new_tree no-core); rm "$t/kit/scripts/lib/service-env.sh"
expect 1 "a core with no contract version fails" "$t" "the harness core states no contract version"
t=$(new_tree no-pair); replace "$t/$doc" '/^This tree:/d'
expect 1 "a document with no line of the pair fails" "$t" "$doc has no line of the form"
t=$(new_tree pair-in-text); replace "$t/$doc" 's/^This tree:/The tree:/'
expect 1 "a line of another form is no pair" "$t" "$doc has no line of the form"
t=$(new_tree two-pairs); printf '\nThis tree: Harness version 1, contract version 1.\n' >> "$t/$doc"
expect 1 "a document with two lines of the pair fails" "$t" "$doc has 2 lines of the form"
t=$(new_tree no-doc); rm "$t/$doc"
expect 1 "a tree with no interface document fails" "$t" "$doc is missing"

# The table of the callable skills, and the sections of each skill.
skills=.agents/skills
t=$(new_tree no-result)
replace "$t/$skills/beta/SKILL.md" '/^## Result$/,$d'
expect 1 "a callable skill with no Result section fails" "$t" \
  "$skills/beta/SKILL.md has no \"Result\" section"
t=$(new_tree no-arguments)
replace "$t/$skills/beta/SKILL.md" '/^## Arguments$/d'
expect 1 "a callable skill with no Arguments section fails" "$t" \
  "$skills/beta/SKILL.md has no \"Arguments\" section"
t=$(new_tree missing-field)
replace "$t/$skills/beta/SKILL.md" '/^tickets-done:/d'
expect 1 "a Result section with a missing field fails" "$t" \
  "the \"Result\" section of $skills/beta/SKILL.md does not name the field 'tickets-done'"
t=$(new_tree not-in-catalog); rm -r "$t/$skills/alpha"
expect 1 "a callable skill that is not in the catalog fails" "$t" \
  "the table of the callable skills lists 'alpha', and the catalog has no $skills/alpha/SKILL.md"
t=$(new_tree not-in-table); callable "$t" gamma2 spec
expect 1 "a skill with a Result section that the table does not list fails" "$t" \
  "$skills/gamma2/SKILL.md has a \"Result\" section, and the table of the callable skills" \
  "does not list 'gamma2'"
t=$(new_tree no-table); replace "$t/$doc" '/^|/d'
expect 1 "a document with no table of the callable skills fails" "$t" \
  "$doc has no table of the callable skills"

# The three common fields: the check reads them from the list of the document.
t=$(new_tree missing-common-field)
replace "$t/$skills/beta/SKILL.md" '/^outcome:/d'
expect 1 "a Result section with no line for a common field fails" "$t" \
  "the \"Result\" section of $skills/beta/SKILL.md does not name the field 'outcome'"
t=$(new_tree other-common-field)
replace "$t/$doc" 's/^  - `reason` is one line/  - `trace` is one more field.\
  - `reason` is one line/'
expect 1 "a common field that the document adds is required" "$t" \
  "the \"Result\" section of $skills/alpha/SKILL.md does not name the field 'trace'"
t=$(new_tree renamed-common-field)
replace "$t/$doc" 's/^  - `reason`/  - `why`/'
replace "$t/$skills/alpha/SKILL.md" 's/^reason:/why:/'
replace "$t/$skills/beta/SKILL.md" 's/^reason:/why:/'
expect 0 "the common fields come from the document" "$t" "check-interface: OK"
t=$(new_tree no-common-fields); replace "$t/$doc" '/^- \*\*The three common fields:\*\*$/d'
expect 1 "a document with no list of the common fields fails" "$t" \
  "$doc has no list of the three common fields"

# The form in which a Result section names a field: a line of the fenced template.
t=$(new_tree field-in-text)
replace "$t/$skills/beta/SKILL.md" '/^tickets-done:/d'
printf '\ntickets-done: the done tickets.\n' >> "$t/$skills/beta/SKILL.md"
expect 1 "a field line outside the template names no field" "$t" \
  "does not name the field 'tickets-done'"
t=$(new_tree field-in-next-section)
replace "$t/$skills/beta/SKILL.md" '/^tickets-done:/d'
printf '\n## Notes\n\n```text\ntickets-done: <value>\n```\n' >> "$t/$skills/beta/SKILL.md"
expect 1 "a field line after the Result section names no field" "$t" \
  "does not name the field 'tickets-done'"
t=$(new_tree subsection)
replace "$t/$skills/beta/SKILL.md" '/^tickets-done:/d'
printf '\n### The values\n\n```text\ntickets-done: <value>\n```\n' >> "$t/$skills/beta/SKILL.md"
expect 0 "a subsection is part of the Result section" "$t" "check-interface: OK"
t=$(new_tree fenced-heading)
printf '\nAn example:\n\n```markdown\n## Result\n\nresult: example\n```\n' \
  >> "$t/$skills/gamma/SKILL.md"
expect 0 "a heading in a fenced block is no Result section" "$t" "check-interface: OK"

# The table of the Harness versions, and its column of the spec folders of the version before.
col="Accepts the spec folders of the version before"
after1="the value for a version after 1 is 'yes' or 'no'"
first="the value for version 1 is '—' (the em dash)"
t=$(new_tree no-versions-table)
replace "$t/$doc" '/^| Harness version /,/^$/d'
expect 1 "a document with no table of the Harness versions fails" "$t" \
  "$doc has no table of the Harness versions"
t=$(new_tree no-column)
replace "$t/$doc" 's/ Accepts the spec folders of the version before |//'
expect 1 "a table of the Harness versions with no column of the spec folders fails" "$t" \
  "the table of the Harness versions in $doc has no column '$col'"

# The value set of the column: "yes" or "no" for a version after 1, and the em dash for version 1.
t=$(new_tree version-2-yes); version_row "$t" '| 2 | 1 | yes | The second version |'
expect 0 "yes on a version after 1 passes" "$t" "check-interface: OK"
t=$(new_tree version-2-word); version_row "$t" '| 2 | 1 | maybe | The second version |'
expect 1 "another word on a version after 1 fails" "$t" \
  "the table of the Harness versions in $doc states 'maybe' for Harness version 2"
t=$(new_tree version-2-no); version_row "$t" '| 2 | 1 | no | The second version |'
expect 0 "no on a version after 1 passes" "$t" "check-interface: OK"
t=$(new_tree version-2-empty); version_row "$t" '| 2 | 1 |  | The second version |'
expect 1 "an empty cell fails" "$t" \
  "states '' for Harness version 2 in the column '$col'"
t=$(new_tree version-2-short); version_row "$t" '| 2 | 1 |'
expect 1 "a row with no cell in the column fails" "$t" "states '' for Harness version 2"
t=$(new_tree version-2-dash); version_row "$t" '| 2 | 1 | — | The second version |'
expect 1 "the em dash on a version after 1 fails" "$t" \
  "states '—' for Harness version 2 in the column '$col': $after1"
t=$(new_tree version-2-code); version_row "$t" '| 2 | 1 | `yes` | The second version |'
expect 1 "a value in backticks fails" "$t" 'states '\''`yes`'\'' for Harness version 2'
t=$(new_tree version-2-case); version_row "$t" '| 2 | 1 | Yes | The second version |'
expect 1 "a value with a capital letter fails" "$t" "states 'Yes' for Harness version 2"
t=$(new_tree version-1-yes); replace "$t/$doc" 's/^| 1 | 1 | — |/| 1 | 1 | yes |/'
expect 1 "yes on version 1 fails" "$t" \
  "states 'yes' for Harness version 1 in the column '$col': $first"
t=$(new_tree version-1-hyphen); replace "$t/$doc" 's/^| 1 | 1 | — |/| 1 | 1 | - |/'
expect 1 "a hyphen on version 1 fails: the value is the em dash" "$t" \
  "states '-' for Harness version 1"
t=$(new_tree version-1-en-dash); replace "$t/$doc" 's/^| 1 | 1 | — |/| 1 | 1 | – |/'
expect 1 "an en dash on version 1 fails: the value is the em dash" "$t" \
  "states '–' for Harness version 1"
t=$(new_tree version-word); version_row "$t" '| two | 1 | yes | The second version |'
expect 1 "a row with a Harness version that is not a number fails" "$t" \
  "the table of the Harness versions in $doc has a row with the Harness version 'two'"
t=$(new_tree version-fenced)
replace "$t/$doc" '/^| Harness version /,/^$/d'
cat >> "$t/$doc" <<DOC

\`\`\`markdown
| Harness version | Contract version | $col | What changed |
|---|---|---|---|
| 1 | 1 | — | The first version |
\`\`\`
DOC
expect 1 "a table in a fenced block is no table of the Harness versions" "$t" \
  "$doc has no table of the Harness versions"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
