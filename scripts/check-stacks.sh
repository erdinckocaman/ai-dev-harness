#!/usr/bin/env bash
# Checks that each Stack folder is self-contained (stacks/CONTRACT.md, "The Stack folder").
#
# Usage: scripts/check-stacks.sh [harness root]   (default: the repository of this script)
#
# A Stack is a folder stacks/<stack>/; its name is the Stack name. For each Stack, the check
# reads each file that git tracks, and fails (exit 1) when:
#   - a file outside the folder of the Stack holds the name of the Stack;
#   - a file of another Stack names the folder of the Stack (the same test: the name of a Stack
#     is the name of its folder).
# A name counts only as a whole name: the characters before and after it are not a letter, a
# digit, '_' or '-'. Each finding is one line: <file>:<line>: <what it names>.
#
# Exempt, because they record the past and name what was true then:
#   - the decision records, docs/adr/ and projects/<name>/docs/adr/;
#   - the tracker folders, .scratch/ and projects/<name>/.scratch/.
# The STACK value of a Service is permitted anywhere: 'STACK=<stack>', with optional spaces
# around '=', for example in a service.env or in a text that tells you to write the line.
#
# A folder in stacks/ whose name has a character other than a-z, 0-9 and '-' is a finding: it
# is not a Stack name. Exit 0 prints "check-stacks: OK". Exit 2: the root is not a folder in a
# git work tree, it has no Stack folder, or git fails.
set -u
export LC_ALL=C

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
# cannot_check <reason> — the check cannot run on the root: print the reason, exit 2.
cannot_check() { echo "check-stacks: $*" >&2; echo "usage: $0 [harness root]" >&2; exit 2; }
[ -d "$root" ] || cannot_check "no folder '$root'"
cd "$root" || cannot_check "cannot enter '$root'"
git rev-parse --is-inside-work-tree > /dev/null 2>&1 || cannot_check "'$root' is not in a git work tree"

status=0
finding() { printf '%s\n' "$*"; status=1; }

stacks=""
for d in stacks/*/; do
  [ -d "$d" ] || continue
  name="$(basename "$d")"
  case "$name" in
    *[!a-z0-9-]*) finding "stacks/$name/: the folder name is not a Stack name (a-z, 0-9, -)" ;;
    *) stacks="$stacks $name" ;;
  esac
done
[ -n "$stacks" ] || [ "$status" -ne 0 ] || cannot_check "'$root' has no Stack folder in stacks/"

for stack in $stacks; do
  # git grep finds the lines that hold the text; awk keeps the whole names that are not the
  # STACK value of a Service. Paths are relative to the root, and hold no ':'.
  hits="$(git grep -n -I -F -e "$stack" -- . \
    ":(exclude)stacks/$stack/" \
    ':(exclude)docs/adr/' ':(exclude,glob)projects/*/docs/adr/**' \
    ':(exclude).scratch/' ':(exclude,glob)projects/*/.scratch/**')"
  case $? in 0|1) ;; *) cannot_check "git grep failed for the Stack '$stack'" ;; esac
  [ -n "$hits" ] || continue
  out="$(printf '%s\n' "$hits" | awk -v stack="$stack" '
    BEGIN {
      b = "[^A-Za-z0-9_-]"
      name = b stack b
      value = "[^A-Za-z0-9_]STACK[ \t]*=[ \t]*" stack b
    }
    {
      file = $0; sub(/:.*/, "", file)
      rest = substr($0, length(file) + 2)
      line = rest; sub(/:.*/, "", line)
      text = " " substr(rest, length(line) + 2) " "
      # Blank each STACK value, and keep the characters on both sides of it: they can be the
      # boundary of the next name.
      while (match(text, value))
        text = substr(text, 1, RSTART) " " substr(text, RSTART + RLENGTH - 1)
      if (text !~ name) next
      if (file ~ /^stacks\/[^\/]+\//)
        printf "%s:%s: names the folder of the Stack '"'"'%s'"'"'; a Stack never names another Stack\n", file, line, stack
      else
        printf "%s:%s: names the Stack '"'"'%s'"'"'; only its folder and the STACK value of a Service name it\n", file, line, stack
    }')"
  [ -z "$out" ] || finding "$out"
done

[ "$status" -eq 0 ] && echo "check-stacks: OK"
exit "$status"
