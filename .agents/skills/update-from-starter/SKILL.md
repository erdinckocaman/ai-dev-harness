---
name: update-from-starter
description: Update this copy to a newer starter release, on a new branch, with no commit.
argument-hint: "[--starter <url or path>] [--to <release>] [--from <release or commit>]"
disable-model-invocation: true
---

# Update from the starter

This skill takes the changes of the starter, from the starter release of this copy to a newer
starter release, into the copy. The owner of the copy starts it at a terminal and decides each
conflict. The run ends on a new branch with no commit, for the person to review.

- **The copy** is this repository, made from the starter. Its release record `STARTER_RELEASE`,
  at the root, names the starter release that the copy is at: one tag `v<H>.<N>`.
- **A starter release** is a tag `v<H>.<N>` of the starter, with its release notes
  `docs/releases/<tag>.md` in the tree of the starter. H is the Harness version.
- **The clone** is a temporary clone of the starter: `<clone>` below.
- **The update script** is `<clone>/scripts/update-from-starter.sh`, from the clone at the
  target release. It compares three trees (the starter at the from-release, the starter at the
  target, and the copy), writes each change, and prints one report line for each path that it
  changes or cannot change. Its header comment states each rule, line and stop in full.

Paths in this file start at the root of the copy. Run each command from there. These rules hold
for the whole run:

- **Commit nothing, and push nothing.** The person reviews, commits and opens a pull request.
- **Write files of the copy only on the update branch,** from step 6 on.
- **Run the update script of the clone, never a script of the copy.** The copy's own script can
  be older, or missing.
- **The person decides each conflict.** You show both sides and propose a resolution.
- **The release record names the target at the end.** The update script writes it. When it is a
  conflict, write the target's record: one line with the target tag, and a newline.
- **At each end of the run, also at a stop, delete the temporary folder of step 2.**

## Arguments

`/update-from-starter [--starter <url or path>] [--to <release>] [--from <release or commit>]`.
The arguments are the text after the name of the skill, in any order, each option with its value
as the next word:

- **`--starter <url or path>`:** the starter repository: a git URL, or the path of a local clone
  or mirror. A relative path starts at the root of the copy. Default: the public starter,
  `https://github.com/erdinckocaman/ai-dev-harness.git`.
- **`--to <release>`:** the target release, a tag `v<H>.<N>` of the starter. Default: the newest
  release that the range rule permits (an update crosses at most one raise of the Harness
  version). The update script finds it.
- **`--from <release or commit>`:** the starter release or commit that the copy came from, only
  for a copy with no release record. A copy with a record updates from the release of its record:
  tell the person so, and drop the option.

An unknown argument, or an option with no value, stops the skill at step 1: give the person the
form above.

## The exit statuses of the update script

Each run of the update script, in the plan mode (step 4) and in the update (step 6), ends on one
exit status and one last line. Act on them the same way in each step:

| Exit | Last line | Action |
|---|---|---|
| 0 | `update: from <from> to <to>: ...` | No conflict. Go on to the next step. |
| 1 | `update: from <from> to <to>: ...` | Each `conflict` line is for the person. After the plan, show them in step 5; after the update, resolve each one in step 6. |
| 1 | `update: stopped: ...` | Nothing is written. A release in the range does not accept the spec folders of the version before, and each `open` line names an open spec folder of the copy. Show these lines and the release notes of each `not accepted` release. The person completes or cancels each open spec folder (`docs/agents/issue-tracker.md`), then starts the skill again. End the run. |
| 2 | `update: usage error: <reason>` | Nothing is written. Act on the reason (below). |
| 3 | `update: could not run: <reason>` | Give the person the line, and end the run. After the update, a failed write can leave the writes before it: show `git status --short`, and let the person decide whether to undo them (the tree was clean at step 1, so `git reset --hard` and `git clean -fd` on the update branch undo them). |

The reasons of exit 2:

- **Uncommitted changes or untracked files:** the person commits or removes them, then starts the
  skill again. End the run.
- **`no release of the starter is newer than <from>`:** the copy is at the newest release. Tell
  the person, and end the run.
- **The range crosses more than one raise:** the line names the newest target that the range rule
  permits. Propose it, and with the person's approval run step 4 again with `--to`.
- **The target is not a release tag, or is not newer:** show the release tags of the clone
  (`git -C <clone> tag --list 'v*'`), ask the person for a target, and run step 4 again.
- **The release record or `--from`:** a record of another form, a release or commit that the
  clone does not have, or a `--from` beside a record. Show the line. A record of another form is
  restored from the history of the copy (`git log -p -- STARTER_RELEASE`), never edited by hand;
  the person does that, then starts the skill again. For a copy with no record, go back to step 3.

## 1. Check the copy

Read the arguments. Then check each point, and change nothing. When a point fails, tell the
person what to fix, and end the run.

- **The session is at the root of the copy:** `git rev-parse --show-cdup` prints an empty line.
- **The default branch is checked out:** `git branch --show-current` prints it. The default
  branch is the branch that `git symbolic-ref --short refs/remotes/origin/HEAD` names, after
  `origin/`. With no such ref, it is the one local branch of the copy; with more than one, ask the
  person which branch is the default, and wait.
- **The tree is clean:** `git status --porcelain` prints nothing. The update script checks only
  the paths that it compares; this point covers the whole tree.

This step is complete when each point holds.

## 2. Clone the starter

```bash
tmp="$(mktemp -d)"
git clone --quiet <starter> "$tmp/starter"
git -C "$tmp/starter" tag --list 'v*'
```

`<clone>` is the full path of `$tmp/starter`: note it, and the temporary folder, because a later
command can run in a new shell. A clone holds the tags of the starter. The temporary folder is
outside the copy: when its path starts with the path of the root of the copy, delete it and make
one in another place.

When the clone fails (a wrong URL, no network, no access), give the person the error of git, and
end the run. When the clone lists no release tag, the starter has no release: tell the person,
and end the run.

This step is complete when the clone lists one or more release tags.

## 3. Find the from-release

A copy with no `stacks/CONTRACT.md` was made before the Stack contract. Its owner first takes
that change by hand, with the steps of `<clone>/docs/updating-to-the-stack-contract.md`: tell the
person, and end the run.

- **The copy has `STARTER_RELEASE`:** the update script reads it. Give no `--from`.
- **The copy has no record, and the person gave `--from`:** use it.
- **The copy has no record, and no `--from`:** propose the starter commit that the copy came from.
  1. Find the first commit of the copy and its date:
     `git log --max-parents=0 --format='%h %cI %s'`. "Use this template" makes one first commit;
     with more than one, take the oldest.
  2. Find the newest commit of the default branch of the starter before that date (the clone
     still has its default branch checked out):
     `git -C <clone> rev-list -n 1 --first-parent --before=<date> HEAD`.
  3. Find its release: `git -C <clone> tag --points-at <commit> --list 'v*'`. Propose that
     release. When the commit has no release tag (a copy made before the first release), propose
     the commit itself.

  Show the person the date of the first commit, and the proposal with its date and subject
  (`git -C <clone> log -1 --format='%h %cI %s' <commit>`). Ask the person to confirm it, or to
  name the starter commit that the copy came from, and wait. The answer is `--from`.

This step is complete when the copy has a record, or the person has confirmed `--from`.

## 4. Plan the update

The plan comes from the update script of the target release. Keep the whole output of each run,
and its exit status (`echo "exit $?"` after the command).

1. **With no `--to`, find the target.** Run the script of the default branch of the clone (still
   checked out) in the plan mode, with no `--to`. Its last line
   `update: from <from> to <to>: ...` names the target `<to>`.

   ```bash
   bash "<clone>/scripts/update-from-starter.sh" --starter "<clone>" --copy . [--from <from>] --plan
   ```

2. **Check out the target in the clone, and run the plan of its script.**

   ```bash
   git -C <clone> checkout --quiet <to>
   bash "<clone>/scripts/update-from-starter.sh" --starter "<clone>" --copy . \
     [--from <from>] --to <to> --plan
   ```

Give `--from` only for a copy with no record (step 3). A target with no
`<clone>/scripts/update-from-starter.sh` is older than the update script: tell the person, and end
the run.

The branch of the update is `update-to-<to>`. When `git branch --list update-to-<to>` prints it,
an earlier run left it: in step 5, ask the person to delete it, or end the run.

This step is complete when the plan of the script of the target exits 0, or exits 1 with the last
line `update: from <from> to <to>: ...`.

## 5. Show the plan, and wait for the approval

Show the person, in one message:

- the from-release, the target, and the name of the branch `update-to-<to>`;
- the last line of the plan, and each line of the report, by class:
  - `added`, `taken`, `removed`: a path that the copy did not change takes the starter change;
  - `merged`: each side changed the path, and the update script combines both changes;
  - `skipped <folder>/`: a folder that the copy removed stays removed;
  - `conflict <path> <kind>`: for the person, in step 6;
  - a path that only the copy has (the project folders, the tickets, the owner's own files) has
    no line: the update never writes it;
- for each `release` line, in their order, the release notes `docs/releases/<tag>.md` of the
  clone: the line for the spec folders, "What changed" and "Update steps by hand". A release that
  raises the Harness version (a new H, with N at 0) affects each unattended caller of the copy:
  say so.

Ask for the approval, and wait. With no approval, end the run: nothing is written.

This step is complete when the person approves the plan.

## 6. Run the update, and resolve each conflict

Create the branch, then run the update with the approved target:

```bash
git switch -c update-to-<to>
bash "<clone>/scripts/update-from-starter.sh" --starter "<clone>" --copy . \
  [--from <from>] --to <to>
```

The report equals the plan of step 4. When it differs, show the difference to the person before
you go on. Then take each `conflict` line, in the order of the report:

1. **Show both sides.** The starter side: `git -C <clone> diff <from> <to> -- <path>`. The copy
   side: `git -C <clone> show <from>:<path> | diff -u - <path>`. `<from>` is the release of the
   record, or the `--from` of step 3.
2. **Propose a resolution, with its reason.** In a file of the standards, the routes or the check
   values, propose the owner's content, and name the starter change that it leaves out, so that
   the person can take a part of it. These files are `standards/GUIDELINES.md`,
   `standards/guidelines/`, `standards/gate-routes.txt`, `standards/checks/`, and the same in each
   Stack folder: `stacks/<stack>/GUIDELINES.md`, `stacks/<stack>/guidelines/`,
   `stacks/<stack>/gate-routes.txt`, `stacks/<stack>/checks/`. In each other file, propose the
   content that keeps the owner's change and takes the starter change; when the two cannot be
   combined, name the side that you propose, and why.
3. **Wait for the person's decision, and write it.**

The kind of the conflict tells what the copy holds:

- `content`: each side changed the same lines of a text file. The file holds the markers in
  diff3 form: the copy side after `<<<<<<< copy`, the base after `||||||| starter <from>`, the
  target after `=======`, up to `>>>>>>> starter <to>`. Replace each block with the decided text;
  then `grep -nF -e '<<<<<<< copy' -e '>>>>>>> starter ' <path>` prints nothing.
- `binary`, `symlink`, `both-added`, `type`: the copy file stays as it was before the update.
  The decision keeps it, or takes the target side.
- `removed-in-target`: the target removed a path that the copy changed. The decision keeps the
  copy file, or removes it.
- `removed-in-copy`: the copy removed a path that the target changed. The decision leaves it
  removed, or takes the target side.

To take the target side of a path, read its mode with `git -C <clone> ls-tree <to> -- <path>`.
For `100644` and `100755`, write the output of `git -C <clone> show <to>:<path>` to the path, and
for `100755` set the executable bit. For `120000`, make a symlink whose target is that output.
For a folder (`040000`), take each file below it the same way. To keep the copy side of a
`content` conflict as a whole, run `git checkout HEAD -- <path>`: the run makes no commit, so
`HEAD` holds the copy as it was before the update.

This step is complete when each `conflict` line has the person's decision written in the copy.

## 7. Do the update steps by hand

For each `release` line, in the order of the releases, read the section `## Update steps by hand`
of `docs/releases/<tag>.md` in the clone. The line `This release has no update step by hand.`
means none. Else do each numbered step, in its order, in the copy.

- A step that needs a value that only the person knows (for example a new key in each
  `service.env`): ask, and wait.
- A step for a path that the copy removed: tell the person, and skip it when they agree.

This step is complete when each step of each release is done, or skipped by the person's
decision.

## 8. Run the checks and the tests

The `README.md` of the clone (the target tree) names the tests and the data checks, in its
section that runs the tests. Take each one, and each other test or data check that the `README.md`
of the copy names. Run each from the root of the copy, in the order of the `README.md`. A test
ends with its pass and fail count; a data check ends with `OK`.

Report each result: the command, its exit status and its last line. A command whose file the
copy does not have, or that needs a tool that is not installed, does not run: report it with the
reason. When a command fails, show its output and propose a fix. Change a file only when the
person agrees, then run the command again.

This step is complete when each command has a result or a reason.

## 9. End the run

Delete the temporary folder of step 2, and only that folder. Check that nothing is committed:
`git rev-parse HEAD` prints the same commit as `git rev-parse <default branch>`.

Tell the person:

- the branch `update-to-<to>`, the from-release and the target;
- the counts of the report, each added and each removed path, and each skipped folder;
- each conflict, and its decision;
- each update step by hand, done or skipped;
- each check and each test, with its result;
- that `STARTER_RELEASE` names `<to>`;
- each path in a project folder that `git status --short` lists, with the update step that
  changed it;
- that nothing is committed: review the change (`git status`, `git diff`), commit it, and open
  a pull request by the rule of the copy.
