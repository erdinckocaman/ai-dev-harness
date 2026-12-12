#!/usr/bin/env bash
#
# new-project.sh — create the project folder projects/<name>/ of one service from the kit's
# example project, kit/examples/projects/sample-service/. The new-project skill drives it; its
# SKILL.md says what the agent does around it. It is the entry point of the operation detect
# (stacks/CONTRACT.md, "detect"), and it names no Stack and no build tool.
#
# The script:
#   1. stops when the repository is not in the work tree of a git repository: a path in no git
#      repository, or in its .git folder. A folder below the top folder of a git repository is a
#      repository too: one service of a repository that holds more than one;
#   2. selects the Stack of the service (stacks/CONTRACT.md, "How a Stack is selected"): the
#      Stack of --stack, else the one Stack whose detect accepts the repository. It stops
#      before any write when no Stack accepts, when more than one accepts, and when a Stack
#      cannot answer;
#   3. takes the service.env values: the common values that it discovers itself (SOURCE_REPO,
#      and DEFAULT_BRANCH from origin/HEAD), STACK, and the value lines of detect. The findings
#      of detect, and its own, go into "Known limits" of AGENTS.md;
#   4. creates each file of the example that is absent in projects/<name>/, and service.env:
#      the example's identity (name, source repository, mainline, port) is replaced, and the
#      sample service's own suites, gates, remote targets and glossary terms are left out.
#      GLOSSARY.md, docs/adr/ and .scratch/ start empty. The acceptance test folder, and the
#      lines of AGENTS.md about it, apply only when the Stack supplies start and stop
#      (OPTIONAL_OPERATIONS of its manifest; kit/WORKFLOW.md, the close-out). It never
#      overwrites or deletes a file, and it never runs git.
#
# Usage:
#   new-project.sh [--dry-run] [--name <project>] [--stack <stack>] <repository path>
#
#   <repository path>   The service's source repository (a leading ~/ is expanded): the top
#                       folder of a git repository, or a folder below it.
#   --dry-run           Select the Stack, discover and report; write nothing.
#   --name <project>    The project folder name. Default: the project whose service.env names
#                       this repository and this Stack, else the repository folder name.
#   --stack <stack>     The Stack of the service, a folder in stacks/. Default: the one Stack
#                       whose detect accepts the repository. Name it when more than one Stack
#                       accepts, or to register one repository as two services of two Stacks.
#
# The projects folder is projects/ of the harness that holds this script.
# Exit status: 0 done, 1 stopped before any write, 2 usage error, 3 a write failed (a second
# run creates what is still absent).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
HARNESS_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd -P)"
EXAMPLE="$HARNESS_ROOT/kit/examples/projects/sample-service"
# The one service.env and manifest parser (service_env_get, service_env_var, stack_manifest_load,
# stack_contract_check, stack_folders), and the projects and Stack folders of the harness.
# shellcheck source=../../../../kit/scripts/lib/service-env.sh
source "$HARNESS_ROOT/kit/scripts/lib/service-env.sh"
PROJECTS_DIR="$MS_KIT_PROJECTS_DIR"

usage() {
  sed -n '/^# Usage:/,/^# Exit status/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

usage_error() {
  echo "error: $*" >&2
  echo >&2
  usage >&2
  exit 2
}

stop() {
  echo "stopped: $*" >&2
  echo "Nothing was written." >&2
  exit 1
}

# stop_answers <message>: stop, with the answer of each Stack that was asked.
stop_answers() {
  echo "stopped: $*" >&2
  answer_lines >&2
  echo "Nothing was written." >&2
  exit 1
}

write_failed() {
  echo "error: $*" >&2
  echo "A second run creates what is still absent." >&2
  exit 3
}

# --- Arguments --------------------------------------------------------------------------------

dry_run=0
name=""
stack_arg=""
repo_arg=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=1; shift ;;
    --name)
      [ $# -ge 2 ] || usage_error "--name requires a project name"
      name="$2"; shift 2 ;;
    --stack)
      [ $# -ge 2 ] || usage_error "--stack requires a Stack name"
      stack_arg="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) usage_error "unknown option: $1" ;;
    *)
      [ -z "$repo_arg" ] || usage_error "more than one repository: $repo_arg, $1"
      repo_arg="$1"; shift ;;
  esac
done
[ -n "$repo_arg" ] || usage_error "no repository path"
if [ -n "$name" ]; then
  case "$name" in
    */*|.*|*[[:space:]]*) usage_error "invalid project name: '$name' (expected a folder name)" ;;
  esac
fi
if [ -n "$stack_arg" ]; then
  # Only lowercase letters, digits and hyphens, as in load_stack of lib/service-env.sh: no path.
  case "$stack_arg" in
    *[!"$MS_KIT_LOWER$MS_KIT_DIGITS"-]*) stack_ok=0 ;;
    *) stack_ok=1; [ -d "$MS_KIT_STACKS_DIR/$stack_arg" ] || stack_ok=0 ;;
  esac
  [ "$stack_ok" -eq 1 ] ||
    usage_error "--stack $stack_arg names no Stack folder. The Stack folders in $MS_KIT_STACKS_DIR: $(stack_folders)"
fi
[ -f "$EXAMPLE/AGENTS.md" ] || stop "no example project at $EXAMPLE"

# --- The repository ---------------------------------------------------------------------------

case "$repo_arg" in
  "~/"*) repo="$HOME/${repo_arg#"~/"}" ;;
  *) repo="$repo_arg" ;;
esac
[ -d "$repo" ] || stop "no repository at $repo_arg."
repo="$(cd "$repo" && pwd -P)"
# A folder below the top folder is the repository of one service: detect reads that folder only,
# and DEFAULT_BRANCH comes from origin/HEAD of the git repository that holds it.
git -C "$repo" rev-parse --show-toplevel >/dev/null 2>&1 ||
  stop "$repo is not in the work tree of a git repository."

# --- The Stack --------------------------------------------------------------------------------
# Each Stack answers for itself through its detect (stacks/CONTRACT.md, "detect"). Exactly one
# acceptance selects the Stack. There is no order of preference and no default Stack.

# ask_stack <stack dir>: runs the detect of the Stack on the repository. Sets answer to
# "accepts", "refuses" or "cannot answer", and answer_reason. When the Stack accepts, sets
# answer_values (the value lines, one KEY=value for each line) and answer_findings (the text of
# each finding line, one for each line).
ask_stack() {
  local dir="$1" script="$1/scripts/detect.sh" output status=0 line
  answer="cannot answer" answer_reason="" answer_values="" answer_findings=""
  if ! stack_manifest_load "$dir" 2>/dev/null; then
    answer_reason="$( (stack_manifest_load "$dir" 2>&1 || true) | sed 's/^error: //' | tail -n 1)"
    return
  fi
  if ! stack_contract_check "${dir##*/}" 2>/dev/null; then
    answer_reason="$( (stack_contract_check "${dir##*/}" 2>&1 || true) | sed 's/^error: //' | tr '\n' ' ')"
    answer_reason="${answer_reason% }"
    return
  fi
  if [ ! -f "$script" ] || [ ! -x "$script" ]; then
    answer_reason="the Stack has no executable detect script: $script"
    return
  fi
  output="$(MS_KIT_STACK="${dir##*/}" MS_KIT_STACK_DIR="$dir" MS_KIT_LIB_DIR="$MS_KIT_SCRIPTS_DIR/lib" \
    MS_KIT_TOOLCHAIN="$stack_toolchain" "$script" "$repo" </dev/null 2>&1)" || status=$?
  line="$(printf '%s\n' "$output" | sed '/^[[:space:]]*$/d' | tail -n 1)"
  case "$status" in
    0) parse_detect "$output" ;;
    1)
      answer="refuses"
      answer_reason="${line#detect: failed: }"
      answer_reason="${answer_reason:-its detect gives no reason}"
      ;;
    *) answer_reason="its detect exited $status: ${line:-no output}" ;;
  esac
}

# parse_detect <output>: checks the output of a detect that exited 0 against the contract: one
# value line for each key of SERVICE_ENV_KEYS (stack_keys) and finding lines, nothing else.
parse_detect() {
  local line key seen="" rc
  while IFS= read -r line; do
    case "$line" in
      '') continue ;;
      "finding: "*)
        answer_findings="$answer_findings${line#finding: }"$'\n'
        continue
        ;;
    esac
    rc=0
    service_env_split "$line" || rc=$?
    key="$service_env_key"
    if [ "$rc" -ne 0 ] || ! in_list "$key" "$stack_keys"; then
      answer_reason="its detect exited 0 with a line that is not a value line of a key of SERVICE_ENV_KEYS nor a finding line: $line"
      return
    fi
    if in_list "$key" "$seen"; then
      answer_reason="its detect gives two value lines for $key"
      return
    fi
    seen="$seen $key"
    answer_values="$answer_values$key=$service_env_value"$'\n'
  done <<EOF
$1
EOF
  for key in $stack_keys; do
    if ! in_list "$key" "$seen"; then
      answer_reason="its detect exited 0 with no value line for $key"
      return
    fi
  done
  answer="accepts"
}

# The answer of each Stack that was asked, in the order of the folders.
asked=() answers=() reasons=() values=() stack_findings=()
accepted=()
if [ -n "$stack_arg" ]; then
  dirs=("$MS_KIT_STACKS_DIR/$stack_arg")
else
  dirs=()
  for dir in "$MS_KIT_STACKS_DIR"/*/; do
    if [ -d "$dir" ]; then dirs+=("${dir%/}"); fi
  done
  [ ${#dirs[@]} -gt 0 ] || stop "no Stack folder in $MS_KIT_STACKS_DIR."
fi
# unsure: 1 when a Stack cannot answer.
unsure=0
for dir in "${dirs[@]}"; do
  ask_stack "$dir"
  asked+=("${dir##*/}")
  answers+=("$answer")
  reasons+=("$answer_reason")
  values+=("$answer_values")
  stack_findings+=("$answer_findings")
  case "$answer" in
    accepts) accepted+=("${dir##*/}") ;;
    refuses) ;;
    *) unsure=1 ;;
  esac
done

# The answer of each Stack, one line for each.
answer_lines() {
  local i
  for i in "${!asked[@]}"; do
    if [ "${answers[$i]}" = accepts ]; then
      printf '  %s: accepts\n' "${asked[$i]}"
    else
      printf '  %s: %s: %s\n' "${asked[$i]}" "${answers[$i]}" "${reasons[$i]}"
    fi
  done
}

if [ -n "$stack_arg" ]; then
  [ "${answers[0]}" = accepts ] ||
    stop_answers "the Stack $stack_arg, given with --stack, does not accept $repo:"
  stack_source="given with --stack"
elif [ "$unsure" -eq 1 ]; then
  stop_answers "a Stack cannot answer for $repo, so the selection is not certain. Repair the Stack, or name the Stack of the service with --stack <stack>. The answer of each Stack:"
elif [ ${#accepted[@]} -eq 0 ]; then
  stop_answers "no Stack accepts $repo. The answer of each Stack:"
elif [ ${#accepted[@]} -gt 1 ]; then
  list="$(printf '%s, ' "${accepted[@]}")"
  stop_answers "more than one Stack accepts $repo: ${list%, }. Name the Stack of the service with --stack <stack>. To register the repository as one service of each Stack, run once for each Stack, with --stack and --name. The answer of each Stack:"
else
  stack_source="the one Stack that accepts"
fi

# The selected Stack: its manifest, its value lines and its findings.
for i in "${!asked[@]}"; do
  [ "${answers[$i]}" = accepts ] || continue
  stack="${asked[$i]}"
  stack_values="${values[$i]}"
  findings_text="${stack_findings[$i]}"
done
stack_manifest_load "$MS_KIT_STACKS_DIR/$stack"

findings=()
while IFS= read -r text; do
  if [ -n "$text" ]; then findings+=("$text"); fi
done <<EOF
$findings_text
EOF
finding() { findings+=("$1"); }

# --- The common values ------------------------------------------------------------------------

default_branch="$(git -C "$repo" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
default_branch="${default_branch#origin/}"
[ -n "$default_branch" ] ||
  finding "\`DEFAULT_BRANCH\` is empty: the repository has no \`origin/HEAD\` (\`git remote set-head origin --auto\` sets it). The commit check of \`kit/WORKFLOW.md\` needs it."

home_physical="$(cd "$HOME" 2>/dev/null && pwd -P || echo "$HOME")"
case "$repo" in
  "$home_physical"/*) source_repo="~/${repo#"$home_physical"/}" ;;
  *) source_repo="$repo" ;;
esac

# The values, in the svc_ variables of lib/service-env.sh.
service_env_clear
svc_stack="$stack"
svc_repo="$source_repo"
svc_default_branch="$default_branch"
while IFS= read -r line; do
  [ -n "$line" ] || continue
  printf -v "$(service_env_var "${line%%=*}")" '%s' "${line#*=}"
done <<EOF
$stack_values
EOF

# --- The project name -------------------------------------------------------------------------
# An existing project whose service.env names this repository and this Stack wins, so a second
# run completes that project.

is_this_repo() {
  [ -n "$1" ] && [ -d "$1" ] && [ "$(cd "$1" && pwd -P)" = "$repo" ]
}

name_source="given"
if [ -z "$name" ]; then
  for env_file in "$PROJECTS_DIR"/*/service.env; do
    [ -f "$env_file" ] || continue
    if is_this_repo "$(service_env_get "$env_file" SOURCE_REPO)" &&
      [ "$(service_env_get "$env_file" STACK)" = "$stack" ]; then
      name="$(basename "$(dirname "$env_file")")"
      name_source="its service.env names this repository and this Stack"
      break
    fi
  done
fi
if [ -z "$name" ]; then
  name="$(basename "$repo")"
  name_source="the repository folder name"
fi
project_dir="$PROJECTS_DIR/$name"
case "$project_dir" in
  "$HARNESS_ROOT"/*) project_shown="${project_dir#"$HARNESS_ROOT"/}" ;;
  *) project_shown="$project_dir" ;;
esac

# An existing folder is completed only when it is the project of this repository and this
# Stack: service.env, written first, names both.
if [ -f "$project_dir/service.env" ]; then
  value="$(service_env_get "$project_dir/service.env" SOURCE_REPO)"
  is_this_repo "$value" ||
    stop "$project_shown/service.env names another repository (${value:-none}). Choose another project name with --name."
  value="$(service_env_get "$project_dir/service.env" STACK)"
  [ "$value" = "$stack" ] ||
    stop "$project_shown/service.env names this repository with the Stack ${value:-none}, not $stack: it is another service of the repository. Choose another project name with --name."
elif [ -d "$project_dir" ] && [ -n "$(ls -A "$project_dir")" ]; then
  stop "$project_shown/ exists and has no service.env: it is not a service project. Choose another project name with --name."
fi

# --- Rendering --------------------------------------------------------------------------------

# The example's identity, replaced in the files that are copied from it.
example_name="$(sed -n '1s/^# \(.*\) — AGENTS\.md$/\1/p' "$EXAMPLE/AGENTS.md")"
[ -n "$example_name" ] || stop "the title of $EXAMPLE/AGENTS.md is not '# <name> — AGENTS.md'"
example_repo="$(sed -n 's/^Source repository: `\([^`]*\)` (mainline `[^`]*`).*/\1/p' "$EXAMPLE/AGENTS.md" | head -n 1)"
example_branch="$(sed -n 's/^Source repository: `[^`]*` (mainline `\([^`]*\)`).*/\1/p' "$EXAMPLE/AGENTS.md" | head -n 1)"
[ -n "$example_repo" ] && [ -n "$example_branch" ] ||
  stop "$EXAMPLE/AGENTS.md has no line 'Source repository: \`<path>\` (mainline \`<branch>\`)'"
example_port="$(sed -n 's/.*localhost:\([0-9][0-9]*\).*/\1/p' \
  "$EXAMPLE/acceptance-tests/environments/local.env" 2>/dev/null | head -n 1)"

# The value of a service.env key; empty when not found, or when the Stack has no such key.
value_of() {
  local var
  var="$(service_env_var "$1")"
  printf '%s\n' "${!var-}"
}
shown_value() {
  local value
  value="$(value_of "$1")"
  printf '%s\n' "${value:-<$1 not found>}"
}

# service.env: the common keys, then the value lines of detect, in their order.
render_service_env() {
  local line
  echo "# Read by the kit scripts. One KEY=value per line, no quotes; never sourced."
  echo "# The common keys, then the keys of the Stack, as its detect found them; an empty value was not found."
  printf 'STACK=%s\n' "$svc_stack"
  printf 'SOURCE_REPO=%s\n' "$svc_repo"
  printf 'DEFAULT_BRANCH=%s\n' "$svc_default_branch"
  while IFS= read -r line; do
    if [ -n "$line" ]; then printf '%s\n' "$line"; fi
  done <<EOF
$stack_values
EOF
}

# Replaces each FROM_<n> with TO_<n> (literal text) in stdin.
replace() {
  awk '
    {
      for (n = 1; ("FROM_" n) in ENVIRON; n++) {
        from = ENVIRON["FROM_" n]; to = ENVIRON["TO_" n]
        if (from == "") continue
        out = ""; rest = $0
        while ((i = index(rest, from)) > 0) {
          out = out substr(rest, 1, i - 1) to
          rest = substr(rest, i + length(from))
        }
        $0 = out rest
      }
      print
    }
  '
}

identity() {
  FROM_1="$example_repo" TO_1="$source_repo" \
    FROM_2="mainline \`$example_branch\`" TO_2="mainline \`$(shown_value DEFAULT_BRANCH)\`" \
    FROM_3="$example_name" TO_3="$name" \
    replace
}

known_limits() {
  local text
  echo "Where this repository does not fit the kit, as the fit check of \`new-project\` found it:"
  echo
  for text in "${findings[@]}"; do
    printf '%s\n' "$text" | awk -v width=100 '{
      n = split($0, words, " "); line = "-"
      for (i = 1; i <= n; i++) {
        if (line != "-" && length(line) + 1 + length(words[i]) > width) { print line; line = " " }
        line = line " " words[i]
      }
      print line
    }'
  done
}

# can_start: 0 when the selected Stack supplies the optional pair start and stop. A service of
# a Stack with no start cannot run locally and has no acceptance suite (kit/WORKFLOW.md, the
# close-out).
can_start() {
  in_list start "$stack_optional_operations"
}

# applies <path>: 0 when the example file applies to a service of the selected Stack. This is
# the one place that decides it: the acceptance test folder applies only when can_start.
applies() {
  case "$1" in
    acceptance-tests/*) can_start ;;
    *) return 0 ;;
  esac
}

# The example's AGENTS.md, for the selected Stack: with no start, the row of the acceptance test
# folder is left out, and the row of the kit scripts does not name the acceptance suites.
# The coupling with the example (kit/examples/projects/sample-service/AGENTS.md): a table row
# that points into `acceptance-tests/` is dropped, and the first cell of a table row is a list of
# topics separated by ", ": each topic that names "acceptance" is dropped, the other topics and
# cells stay. test-new-project.sh asserts that no table row of the result names "acceptance".
agents_source() {
  if can_start; then
    identity <"$EXAMPLE/AGENTS.md"
    return
  fi
  identity <"$EXAMPLE/AGENTS.md" | awk '
    /^\|/ && /`acceptance-tests\// { next }
    /^\|/ && /acceptance/ {
      rest = substr($0, 2)
      bar = index(rest, "|")
      first = substr(rest, 1, bar - 1)
      rest = substr(rest, bar)
      gsub(/^ +| +$/, "", first)
      n = split(first, topic, ", ")
      kept = ""
      for (i = 1; i <= n; i++) if (topic[i] !~ /acceptance/) kept = kept (kept == "" ? "" : ", ") topic[i]
      if (kept == "") next
      $0 = "| " kept " " rest
    }
    { print }
  '
}

render_agents() {
  if [ ${#findings[@]} -eq 0 ]; then
    agents_source
    return
  fi
  agents_source | LIMITS="$(known_limits)" awk '
    skip && /^## / { skip = 0 }
    skip { next }
    { print }
    $0 == "## Known limits" { print ""; print ENVIRON["LIMITS"]; print ""; skip = 1 }
  ' | awk 'NR > 1 && prev == "" && $0 == "" { next } { print; prev = $0 }' |
    awk '{ lines[NR] = $0 } END { n = NR; while (n > 0 && lines[n] == "") n--; for (i = 1; i <= n; i++) print lines[i] }'
}

render_acceptance_readme() {
  awk '/^## Suites/ { exit } { print }' "$EXAMPLE/acceptance-tests/README.md" | identity
  cat <<'EOF'
## Suites

None yet. Add a suite under `suites/` when a change touches an HTTP endpoint (the close-out
table of `../../../kit/WORKFLOW.md`), and list it here.

| Suite | Covers |
|---|---|

## Gated blocks

None yet.

| Variable | Gate | Why |
|---|---|---|
EOF
}

# The example's glossary without its terms: a new service starts with an empty Language list.
render_glossary() {
  awk '/^## Language/ { exit } { print }' "$EXAMPLE/GLOSSARY.md" | identity
  cat <<'EOF'
## Language

None yet. Add a term when a discussion settles its meaning.
EOF
}

# render <path>: the content of projects/<name>/<path> on stdout; exit 1 when the example file
# belongs to the sample service and is not copied. local.env targets the SERVICE_PORT value of
# detect, when the Stack has that key.
render() {
  case "$1" in
    service.env) render_service_env ;;
    AGENTS.md) render_agents ;;
    GLOSSARY.md) render_glossary ;;
    acceptance-tests/README.md) render_acceptance_readme ;;
    acceptance-tests/suites/*) return 1 ;;
    acceptance-tests/environments/common.env) grep '^#' "$EXAMPLE/$1" || true ;;
    acceptance-tests/environments/local.env)
      FROM_1="localhost:$example_port" TO_1="localhost:$(shown_value SERVICE_PORT)" \
        replace <"$EXAMPLE/$1" ;;
    acceptance-tests/environments/*) return 1 ;;
    *) identity <"$EXAMPLE/$1" ;;
  esac
}

write_file() {
  local dest="$project_dir/$1" tmp
  mkdir -p "$(dirname "$dest")" || write_failed "cannot create $(dirname "$dest")"
  tmp="$(mktemp "$(dirname "$dest")/.new-project.XXXXXX")" || write_failed "cannot write in $(dirname "$dest")"
  if ! render "$1" >"$tmp"; then
    rm -f "$tmp"
    write_failed "cannot render $1"
  fi
  chmod 644 "$tmp"
  mv "$tmp" "$dest" || write_failed "cannot create $dest"
}

# service.env goes first: it marks the folder as this repository's project, so a run that fails
# half-way is completed by the next one. The example holds no service.env.
files=(service.env)
skipped=()
while IFS= read -r file; do
  [ "$file" = service.env ] && continue
  applies "$file" || continue
  if render "$file" >/dev/null 2>&1; then files+=("$file"); else skipped+=("$file"); fi
done < <(cd "$EXAMPLE" && find . -type f ! -name '.DS_Store' | sed 's|^\./||' | LC_ALL=C sort)

# --- Report and write -------------------------------------------------------------------------

echo "repository: $repo"
echo "stack: $stack ($stack_source)"
answer_lines
echo "project: $name ($name_source)"
echo
echo "service.env values:"
render_service_env | sed -n 's/^\([A-Z_][A-Z_0-9]*=\)/  \1/p'
echo
echo "findings:"
if [ ${#findings[@]} -eq 0 ]; then
  echo "  none"
else
  for text in "${findings[@]}"; do echo "  - $text"; done
fi
echo
if [ $dry_run -eq 1 ]; then
  echo "files in $project_shown/ (dry run: nothing is written):"
else
  echo "files in $project_shown/:"
fi
for file in "${files[@]}"; do
  if [ -e "$project_dir/$file" ]; then
    echo "  exists   $file"
  elif [ $dry_run -eq 1 ]; then
    echo "  absent   $file"
  else
    write_file "$file"
    echo "  created  $file"
  fi
done
if [ -e "$project_dir/CODEBASE.md" ]; then
  echo "  exists   CODEBASE.md"
else
  echo "  absent   CODEBASE.md (the codebase-map skill writes it)"
fi
for file in ${skipped[@]+"${skipped[@]}"}; do
  echo "  left out $file (the sample service's own)"
done
echo
echo "Nothing is committed."
