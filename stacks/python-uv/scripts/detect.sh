#!/usr/bin/env bash
#
# detect.sh — the operation detect of this Stack (../../CONTRACT.md, "detect"): tell if a
# repository is a service of this Stack, and give the service.env values of the Stack for it.
# The entry point is the script of the new-project skill
# (.agents/skills/new-project/scripts/new-project.sh); no other caller runs it directly.
#
# Usage: detect.sh <repository path>
#
# A repository is a service of this Stack when it has a pyproject.toml at its root: a Python
# project. PACKAGE_NAME is the name in the table [project] of pyproject.toml. The fit check then
# finds where the repository does not fit the Service shape of this Stack (../README.md): one
# project with a uv.lock, a static version in strict MAJOR.MINOR.PATCH form, pytest in a default
# dependency group, and .venv/ ignored by git.
#
# detect needs no tool of TOOLCHAIN: new-project runs the detect of each Stack, also on a machine
# that has only the toolchain of another Stack. It reads pyproject.toml with awk, and git tells
# if .venv/ is ignored. The awk reader knows the part of TOML that pyproject.toml uses for these
# keys: the tables [a.b] and [[a.b]], the dotted keys, the strings in "..." or '...', the arrays
# over more than one line, the inline tables and the comments. A multi-line string ("""...""")
# is not read.
#
# Output on exit 0: the line PACKAGE_NAME=<name>, with an empty value when the name is not
# found, then one "finding: <text>" line for each finding.
#
# Exit status: 0 a service of this Stack; 1 not a service of this Stack (the last line gives the
# reason); 2 a wrong argument. It writes no file. Runs on bash 3.2, with the BSD or GNU tools.

set -euo pipefail

# shellcheck source=/dev/null
source "$MS_KIT_LIB_DIR/stack.sh"

[ $# -eq 1 ] || stack_result detect 2 "one argument, the path of the repository; got $#"
repo="$1"
[ -d "$repo" ] || stack_result detect 2 "no folder at $repo"
repo="$(cd "$repo" && pwd -P)"
[ -f "$repo/pyproject.toml" ] ||
  stack_result detect 1 "the repository has no pyproject.toml at its root: it is not a Python project"

# --- pyproject.toml: the facts that the fit check needs ---------------------------------------
# One KEY=value line for each fact:
#   name           the name in [project], empty when there is none
#   version        the version in [project], empty when there is none
#   has_version    1 when [project] has a version
#   dynamic        1 when project.dynamic lists "version"
#   workspace      1 when the file declares tool.uv.workspace
#   pytest         1 when a default dependency group holds pytest: the groups of
#                  tool.uv.default-groups ("all" is each group), else the group dev, with each
#                  group that they include ({include-group = "..."}); tool.uv.dev-dependencies
#                  is a part of the group dev.

read_pyproject() {
  awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }

    # The line without its comment: a # outside a string.
    function strip_comment(s,   i, c, q, out) {
      q = ""; out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (q == "\"" && c == "\\") { out = out c substr(s, i + 1, 1); i++; continue }
          if (c == q) q = ""
        } else if (c == "\"" || c == "\047") {
          q = c
        } else if (c == "#") {
          break
        }
        out = out c
      }
      return out
    }

    # The open brackets of a value, outside strings: [ and { count 1, ] and } count -1.
    function depth(s,   i, c, q, d) {
      q = ""; d = 0
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (q == "\"" && c == "\\") { i++; continue }
          if (c == q) q = ""
        } else if (c == "\"" || c == "\047") q = c
        else if (c == "[" || c == "{") d++
        else if (c == "]" || c == "}") d--
      }
      return d
    }

    # A key or a table name, with no quotes and no spaces around the dots.
    function key_norm(k) {
      k = trim(k)
      gsub(/[ \t]*\.[ \t]*/, ".", k)
      gsub(/["\047]/, "", k)
      return k
    }

    # A group name, normalized as PEP 735 says: lower case, each run of - _ . is one -.
    function group_norm(g) {
      g = tolower(g)
      gsub(/[-_.]+/, "-", g)
      return g
    }

    # The text of a string value, with no quotes; else the value as it is.
    function unquote(v) {
      v = trim(v)
      if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) return substr(v, 2, length(v) - 2)
      return v
    }

    # items(v): the items of an array value, one for each line of the result: "s:<text>" for a
    # string, "g:<group>" for an inline table with include-group, "t:" for another inline table.
    function items(v,   i, c, q, cur, d, out, tbl, g) {
      out = ""; q = ""; cur = ""; d = 0; tbl = ""
      v = trim(v)
      if (substr(v, 1, 1) != "[") return ""
      for (i = 2; i <= length(v); i++) {
        c = substr(v, i, 1)
        if (d > 0) {
          tbl = tbl c
          if (q != "") { if (c == q) q = "" }
          else if (c == "\"" || c == "\047") q = c
          else if (c == "{") d++
          else if (c == "}") {
            d--
            if (d == 0) {
              if (match(tbl, /include-group[ \t]*=[ \t]*["\047][^"\047]*["\047]/)) {
                g = substr(tbl, RSTART, RLENGTH)
                sub(/^include-group[ \t]*=[ \t]*/, "", g)
                out = out "g:" group_norm(unquote(g)) "\n"
              } else out = out "t:\n"
              tbl = ""
            }
          }
          continue
        }
        if (q != "") {
          if (q == "\"" && c == "\\") { cur = cur substr(v, i + 1, 1); i++; continue }
          if (c == q) { out = out "s:" cur "\n"; cur = ""; q = ""; continue }
          cur = cur c
          continue
        }
        if (c == "\"" || c == "\047") q = c
        else if (c == "{") { d = 1; tbl = "{" }
      }
      return out
    }

    function header(t) {
      table = t
      if (t == "tool.uv.workspace" || index(t, "tool.uv.workspace.") == 1) workspace = 1
    }

    function emit(k, v,   n, i, list) {
      if (k == "tool.uv.workspace" || index(k, "tool.uv.workspace.") == 1) workspace = 1
      if (k == "project.name") name = unquote(v)
      else if (k == "project.version") { version = unquote(v); has_version = 1 }
      else if (k == "project.dynamic") {
        n = split(items(v), list, "\n")
        for (i = 1; i <= n; i++) if (list[i] == "s:version") dynamic = 1
      }
      else if (index(k, "dependency-groups.") == 1)
        groups[group_norm(substr(k, 19))] = groups[group_norm(substr(k, 19))] items(v)
      else if (k == "tool.uv.dev-dependencies") groups["dev"] = groups["dev"] items(v)
      else if (k == "tool.uv.default-groups") { defaults = v; has_defaults = 1 }
    }

    {
      line = $0
      sub(/\r$/, "", line)
      line = strip_comment(line)
      if (pending != "") {
        pending = pending " " line
        if (depth(pending) > 0) next
        emit(pending_key, pending)
        pending = ""
        next
      }
      t = trim(line)
      if (t == "") next
      if (substr(t, 1, 2) == "[[") { header(key_norm(substr(t, 3, index(t, "]]") - 3))); next }
      if (substr(t, 1, 1) == "[") { header(key_norm(substr(t, 2, index(t, "]") - 2))); next }
      eq = index(t, "=")
      if (eq == 0) next
      k = key_norm(substr(t, 1, eq - 1))
      if (table != "") k = table "." k
      v = trim(substr(t, eq + 1))
      if (depth(v) > 0) { pending = v; pending_key = k; next }
      emit(k, v)
    }

    END {
      # The default groups, then each group that they include.
      queue = ""
      if (!has_defaults) queue = "dev\n"
      else if (unquote(defaults) == "all") { for (g in groups) queue = queue g "\n" }
      else {
        n = split(items(defaults), list, "\n")
        for (i = 1; i <= n; i++) if (substr(list[i], 1, 2) == "s:") queue = queue group_norm(substr(list[i], 3)) "\n"
      }
      pytest = 0
      while (queue != "") {
        g = substr(queue, 1, index(queue, "\n") - 1)
        queue = substr(queue, index(queue, "\n") + 1)
        if (g in seen) continue
        seen[g] = 1
        n = split(groups[g], list, "\n")
        for (i = 1; i <= n; i++) {
          if (substr(list[i], 1, 2) == "g:") queue = queue substr(list[i], 3) "\n"
          # The requirement names pytest: the name ends at a character that is not a part of
          # a name (a version, an extra, a marker), or at the end.
          else if (substr(list[i], 1, 2) == "s:" && tolower(trim(substr(list[i], 3))) ~ /^pytest([^a-z0-9._-]|$)/) pytest = 1
        }
      }
      printf "name=%s\nversion=%s\nhas_version=%d\ndynamic=%d\nworkspace=%d\npytest=%d\n",
        name, version, has_version, dynamic, workspace, pytest
    }
  ' "$repo/pyproject.toml"
}

name="" version="" has_version=0 dynamic=0 workspace=0 pytest=0
while IFS= read -r line; do
  case "$line" in
    name=*) name="${line#name=}" ;;
    version=*) version="${line#version=}" ;;
    has_version=*) has_version="${line#has_version=}" ;;
    dynamic=*) dynamic="${line#dynamic=}" ;;
    workspace=*) workspace="${line#workspace=}" ;;
    pytest=*) pytest="${line#pytest=}" ;;
  esac
done < <(read_pyproject)

# --- The fit check ----------------------------------------------------------------------------

findings=()
finding() { findings+=("$1"); }

[ -n "$name" ] ||
  finding "\`PACKAGE_NAME\` is empty: the table \`[project]\` of \`pyproject.toml\` has no \`name\`. \`set-version.sh\` needs it to find the entry of the project in \`uv.lock\`."

[ -f "$repo/uv.lock" ] ||
  finding "The repository has no \`uv.lock\`: \`build.sh\` makes the environment from the lock file only, and cannot run."

if [ "$dynamic" = 1 ]; then
  finding "The version is not static: \`project.dynamic\` of \`pyproject.toml\` lists \`version\`. \`set-version.sh\` cannot read or set it."
elif [ "$has_version" != 1 ]; then
  finding "The version is not static: the table \`[project]\` of \`pyproject.toml\` has no \`version\`. \`set-version.sh\` cannot read or set it."
elif ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  finding "The version \`$version\` is not strict \`MAJOR.MINOR.PATCH\`: \`set-version.sh\` rejects it."
fi

[ "$workspace" != 1 ] ||
  finding "\`pyproject.toml\` declares a uv workspace (\`tool.uv.workspace\`): the operations of this Stack serve the root project only, not the members of the workspace."

[ "$pytest" = 1 ] ||
  finding "No default dependency group of \`pyproject.toml\` holds \`pytest\`: \`build.sh\` installs no test tool, and \`test.sh\` cannot run the tests."

# The environment folder of uv is .venv/ at the root. uv writes a .gitignore into the folder
# when it makes it; git check-ignore sees that file too.
git -C "$repo" check-ignore -q .venv/ 2>/dev/null ||
  finding "git does not ignore \`.venv/\`, the environment folder: an environment that has no \`.gitignore\` of uv in it shows as untracked files, and the commit check reads them as added files."

# --- Output -----------------------------------------------------------------------------------

printf 'PACKAGE_NAME=%s\n' "$name"
for text in ${findings[@]+"${findings[@]}"}; do
  printf 'finding: %s\n' "$text"
done
