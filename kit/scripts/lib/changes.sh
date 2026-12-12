# changes.sh — what a branch changes since the default branch: the commits and the files.
#
# The one place of the git logic of the checks. kit/scripts/check.sh sources it for the commit
# check of the harness core, and lib/stack.sh sources it for the check of a Stack, so a Stack
# holds no git logic of its own (stacks/CONTRACT.md, "The helpers of the kit").
#
# Each helper reads the source repository in MS_KIT_REPO and the default branch in
# MS_KIT_SVC_DEFAULT_BRANCH; the entry point exports both. The default branch is the
# remote-tracking ref origin/<DEFAULT_BRANCH>, and the branch is the commits after the merge
# base of that ref and HEAD.
#
# The source repository can be a folder below the top folder of its git repository: one service
# of a repository that holds more than one. The files are then the files of that folder only,
# with paths from the folder: a file that moves into the folder counts as added, and a file that
# moves out counts as deleted. The commits are the commits of the whole repository, because a
# commit belongs to the repository and reaches the default branch with the other commits.
#
#   changes_base               prints the merge base (a commit ID)
#   changes_commits            prints the commits origin/<DEFAULT_BRANCH>..HEAD, oldest first
#   changes_files <filter>     prints the files that differ from the merge base in the working
#                              tree (the commits and the changes that are not committed), one
#                              path for each line, sorted, relative to the source repository
#                              (MS_KIT_REPO). <filter>
#                              is the letters of git diff --diff-filter: A added, C copied,
#                              M modified, R renamed (the new path), D deleted, T type changed.
#                              When it holds A, the untracked files that git does not ignore
#                              count as added.
#   changes_old_files <filter> prints "<status>\t<path>" for each file of the merge base that
#                              the working tree changes: the path before the change, and the
#                              status letter M, D or R of <filter>. Renames are detected.
#
# When the changes cannot be found (no git, no git repository, no origin/<DEFAULT_BRANCH>, no
# common commit with it), a helper prints the reason as one line on stdout and returns 1:
#   if ! added="$(changes_files A)"; then echo "could not run: $added"; fi
# Runs on bash 3.2.

changes_base() {
  local repo="${MS_KIT_REPO:-}" branch="${MS_KIT_SVC_DEFAULT_BRANCH:-}" ref base
  [ -n "$repo" ] || { echo "no source repository (MS_KIT_REPO is empty)"; return 1; }
  [ -n "$branch" ] || { echo "no default branch: set DEFAULT_BRANCH in service.env"; return 1; }
  ref="origin/$branch"
  command -v git > /dev/null || { echo "git not found on PATH"; return 1; }
  git -C "$repo" rev-parse --git-dir > /dev/null 2>&1 \
    || { echo "$repo is not a git repository"; return 1; }
  if ! git -C "$repo" rev-parse --verify -q "refs/remotes/$ref^{commit}" > /dev/null; then
    echo "no $ref in $repo: run git fetch origin, or fix DEFAULT_BRANCH in service.env"
    return 1
  fi
  base="$(git -C "$repo" merge-base "$ref" HEAD 2> /dev/null)" \
    || { echo "HEAD has no common commit with $ref"; return 1; }
  printf '%s\n' "$base"
}

changes_commits() {
  local base
  base="$(changes_base)" || { printf '%s\n' "$base"; return 1; }
  git -C "$MS_KIT_REPO" rev-list --reverse "origin/$MS_KIT_SVC_DEFAULT_BRANCH..HEAD"
}

changes_files() {
  local filter="$1" base files untracked=""
  base="$(changes_base)" || { printf '%s\n' "$base"; return 1; }
  # --relative: only the files of the folder MS_KIT_REPO, with paths from it. At the top folder of
  # the repository it changes nothing. git ls-files below has this behavior with no option.
  files="$(git -C "$MS_KIT_REPO" diff --relative --name-only -M --diff-filter="$filter" \
    "$base" -- 2>&1)" \
    || { echo "git diff failed in $MS_KIT_REPO: $files"; return 1; }
  case "$filter" in
    *A*)
      untracked="$(git -C "$MS_KIT_REPO" ls-files --others --exclude-standard 2>&1)" \
        || { echo "git ls-files failed in $MS_KIT_REPO: $untracked"; return 1; }
      ;;
  esac
  printf '%s\n%s\n' "$files" "$untracked" | grep -v '^$' | sort -u
  return 0
}

changes_old_files() {
  local filter="$1" base lines
  base="$(changes_base)" || { printf '%s\n' "$base"; return 1; }
  lines="$(git -C "$MS_KIT_REPO" diff --relative --name-status -M --diff-filter="$filter" \
    "$base" -- 2>&1)" \
    || { echo "git diff failed in $MS_KIT_REPO: $lines"; return 1; }
  # "<status><score>\t<old>[\t<new>]" -> "<status>\t<old>"
  [ -z "$lines" ] || printf '%s\n' "$lines" | awk -F '\t' '{ print substr($1, 1, 1) "\t" $2 }'
}
