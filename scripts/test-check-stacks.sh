#!/usr/bin/env bash
# Tests for check-stacks.sh: builds small harness trees (git repositories) in a temp folder and
# asserts the exit status and the findings of the check for each.
# Usage: scripts/test-check-stacks.sh
set -u
here="$(cd "$(dirname "$0")" && pwd)"
check="$here/check-stacks.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0

# track <tree>: adds each file of the tree to the index, so that the check sees it.
track() { git -C "$1" add -A; }

# A harness with two Stacks, stack-one and stack-two, that name only themselves.
new_tree() {
  local t="$tmp/$1"
  mkdir -p "$t/stacks/stack-one/scripts" "$t/stacks/stack-two/guidelines" "$t/kit" "$t/docs/adr"
  printf '# The Stack contract\n\nEach Stack is a folder in stacks/.\n' > "$t/stacks/CONTRACT.md"
  printf '#!/bin/sh\necho "stack-one builds"\n' > "$t/stacks/stack-one/scripts/build.sh"
  printf 'STACK=stack-one\nSOURCE_REPO=repo\n' > "$t/stacks/stack-one/service.env"
  printf -- '- **TWO-1** \x60review\x60 -- the rule of stack-two.\n' > "$t/stacks/stack-two/guidelines/two.md"
  printf 'The kit reads STACK in service.env and calls stacks/<stack>/scripts/.\n' > "$t/kit/README.md"
  git -C "$t" init -q
  track "$t"
  echo "$t"
}

# expect <exit> <name> <tree> [<text that the output must hold>]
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
expect 0 "Stacks that name only themselves pass" "$t" "check-stacks: OK"

# A file outside a Stack folder that holds the name of the Stack fails.
t=$(new_tree outside)
printf 'Run the build of stack-one first.\n' >> "$t/kit/README.md"; track "$t"
expect 1 "a kit file that names a Stack fails" "$t" "kit/README.md:2: names the Stack 'stack-one'"

t=$(new_tree root-file)
printf 'The Stacks: stack-two.\n' > "$t/README.md"; track "$t"
expect 1 "a file at the root that names a Stack fails" "$t" "README.md:1: names the Stack 'stack-two'"

t=$(new_tree path)
printf 'Read stacks/stack-one/GUIDELINES.md.\n' > "$t/AGENTS.md"; track "$t"
expect 1 "a path into a Stack folder fails" "$t" "AGENTS.md:1: names the Stack 'stack-one'"

t=$(new_tree contract)
printf 'For example, stack-two has no start.\n' >> "$t/stacks/CONTRACT.md"; track "$t"
expect 1 "a file of stacks/ that is not in a Stack folder fails" "$t" "stacks/CONTRACT.md:4: names the Stack 'stack-two'"

t=$(new_tree workflow)
mkdir -p "$t/.github/workflows"; printf 'run: bash stacks/stack-one/tests/test-build.sh\n' > "$t/.github/workflows/test.yml"
track "$t"
expect 1 "a hidden folder is checked too" "$t" ".github/workflows/test.yml:1: names the Stack 'stack-one'"

t=$(new_tree each-line)
printf 'stack-one\nnothing\nstack-two and stack-one\n' > "$t/kit/list.txt"; track "$t"
out="$("$check" "$t" 2>&1)"
if [ "$(printf '%s\n' "$out" | grep -c '^kit/list.txt:')" -eq 3 ]; then pass=$((pass + 1))
else fail=$((fail + 1)); printf 'FAIL each finding is one line:\n%s\n' "$out"; fi

# A file of one Stack that names the folder of another Stack fails.
t=$(new_tree cross)
printf '. "$MS_KIT_STACK_DIR/../stack-two/scripts/lib/helper.sh"\n' >> "$t/stacks/stack-one/scripts/build.sh"
track "$t"
expect 1 "a Stack that names another Stack fails" "$t" \
  "stacks/stack-one/scripts/build.sh:3: names the folder of the Stack 'stack-two'"

t=$(new_tree cross-text)
printf 'Read stacks/stack-one/GUIDELINES.md first.\n' >> "$t/stacks/stack-two/guidelines/two.md"; track "$t"
expect 1 "a guideline of a Stack that names another Stack fails" "$t" \
  "stacks/stack-two/guidelines/two.md:2: names the folder of the Stack 'stack-one'"

# Only a whole name counts: a longer name, or a name inside a word, is not the Stack.
t=$(new_tree whole)
printf 'stack-ones, my-stack-one, stack-one-b, stack_one, astack-one, stack-one2.\n' > "$t/kit/names.txt"
track "$t"
expect 0 "a name inside a longer name passes" "$t"

t=$(new_tree punctuation)
printf '(stack-one). "stack-two", \x60stack-one\x60/x\n' > "$t/kit/names.txt"; track "$t"
expect 1 "a name between punctuation fails" "$t" "kit/names.txt:1: names the Stack 'stack-one'"

# Only tracked files count.
t=$(new_tree untracked)
printf 'stack-one\n' > "$t/kit/notes.txt"
expect 0 "an untracked file passes" "$t"
mkdir -p "$t/projects/svc"; printf 'STACK=stack-one\nThe service of stack-two.\n' > "$t/projects/svc/AGENTS.md"
expect 0 "an untracked project folder passes" "$t"

# The exemptions: the decision records, the tracker folders, the STACK value of a Service.
t=$(new_tree adr)
printf 'The first Stack is stack-one.\n' > "$t/docs/adr/0007-the-stack-contract.md"; track "$t"
expect 0 "a decision record of the harness passes" "$t"

t=$(new_tree project-adr)
mkdir -p "$t/projects/svc/docs/adr"; printf 'We chose stack-two.\n' > "$t/projects/svc/docs/adr/0001-stack.md"
track "$t"
expect 0 "a decision record of a project passes" "$t"

t=$(new_tree scratch)
mkdir -p "$t/.scratch/feature/issues"; printf 'Move the build into stack-one.\n' > "$t/.scratch/feature/issues/01-build.md"
track "$t"
expect 0 "a ticket of the harness passes" "$t"

t=$(new_tree project-scratch)
mkdir -p "$t/projects/svc/.scratch/x"; printf 'stack-two\n' > "$t/projects/svc/.scratch/x/spec.md"; track "$t"
expect 0 "a ticket of a project passes" "$t"

t=$(new_tree adr-elsewhere)
mkdir -p "$t/kit/adr"; printf 'stack-one\n' > "$t/kit/adr/notes.md"; track "$t"
expect 1 "an adr folder outside docs/ is not exempt" "$t" "kit/adr/notes.md:1: names the Stack 'stack-one'"

t=$(new_tree stack-value)
mkdir -p "$t/projects/svc"
printf '# The service.\nSTACK=stack-one\n  STACK = stack-two  \nSOURCE_REPO=~/src/svc\n' > "$t/projects/svc/service.env"
printf 'Add the line \x60STACK=stack-one\x60 to each service.env.\n' > "$t/docs/steps.md"
track "$t"
expect 0 "the STACK value of a Service passes" "$t"

t=$(new_tree two-values)
printf 'STACK=stack-one STACK=stack-one,STACK=stack-two\n' > "$t/docs/values.md"; track "$t"
expect 0 "STACK values side by side pass" "$t"

t=$(new_tree stack-value-and-more)
printf 'Add \x60STACK=stack-one\x60: then read stacks/stack-one/GUIDELINES.md.\n' > "$t/docs/steps.md"
track "$t"
expect 1 "a name beside a STACK value on the same line fails" "$t" "docs/steps.md:1: names the Stack 'stack-one'"

t=$(new_tree other-key)
printf 'SERVICE_NAME=stack-one\n' > "$t/kit/service.env"; track "$t"
expect 1 "the name as the value of another key fails" "$t" "kit/service.env:1: names the Stack 'stack-one'"

t=$(new_tree cross-stack-value)
printf 'STACK=stack-two\n' >> "$t/stacks/stack-one/service.env"; track "$t"
expect 0 "a STACK value in a Stack folder passes" "$t"

# A folder in stacks/ with a name that is not a Stack name is a finding.
t=$(new_tree bad-name); mkdir -p "$t/stacks/Stack_Three"; printf 'x\n' > "$t/stacks/Stack_Three/x"; track "$t"
expect 1 "a folder name that is not a Stack name fails" "$t" "stacks/Stack_Three/: the folder name is not a Stack name"

# The usage and the trees that are not a harness.
expect 2 "a folder that does not exist is a usage error" "$tmp/none"
mkdir -p "$tmp/no-git/stacks/stack-one"
expect 2 "a tree that is not a git repository is a usage error" "$tmp/no-git"
t=$(new_tree no-stacks); rm -rf "$t/stacks"; git -C "$t" add -A
expect 2 "a tree with no Stack folder is a usage error" "$t"

# The check passes on the harness itself.
expect 0 "the harness passes" "$here/.."

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
