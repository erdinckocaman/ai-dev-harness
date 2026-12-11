# Updating your copy from the starter

The starter publishes releases, and you take a newer release into your copy when you want
(ADR-0009). Each copy still owns each of its files: the update proposes each change, and you
decide each conflict and make the commit.

- **A starter release** is a tag `v<H>.<N>` of the starter. H is the Harness version of the
  release, and N counts the releases of that Harness version from 0. Its release notes are the
  file `docs/releases/<tag>.md` of the starter: what changed, the update steps by hand, and the
  line for the spec folders of the version before.
- **The release record** of your copy, `STARTER_RELEASE` at the root, names the starter release
  that your copy is at. "Use this template" copies it, so a new copy starts with a true record.
  The update writes it. Never edit it by hand: it is the base of your next update.
- **The update script** is `scripts/update-from-starter.sh` of the starter at the target release.
  It compares three trees, writes each change, and prints one report line for each path that it
  changes or cannot change. Its header comment states each rule in full.

A copy made before the Stack contract has no `stacks/CONTRACT.md`. Its owner first takes that
change by hand with the steps of `docs/updating-to-the-stack-contract.md`, then updates with this
page.

## How to update

1. Commit or remove each change of your copy, and check out its default branch.
2. Start Claude Code at the root of your copy, and start the skill:

   ```text
   /update-from-starter [--starter <url or path>] [--to <release>] [--from <release or commit>]
   ```

   - `--starter <url or path>`: the starter repository. Default: the public starter,
     `https://github.com/erdinckocaman/ai-dev-harness.git`. See "Another starter repository".
   - `--to <release>`: the target release. Default: the newest release that the range rule
     permits (below).
   - `--from <release or commit>`: only for a copy with no release record. See "A copy with no
     release record".

3. The agent clones the starter into a temporary folder, and runs the update script of the target
   release in the plan mode. It shows you the plan and the release notes of each release in the
   range. Nothing is written yet. Approve the plan, or stop there.
4. The agent creates the branch `update-to-<to>` and runs the update. It brings you each conflict
   with both sides and a proposed resolution, and writes your decision.
5. The agent does the update steps by hand of each release in the range, in the order of the
   releases. It asks you for each value that only you know.
6. The agent runs the tests and the data checks that the `README.md` of the target release names,
   and reports each result.
7. Review the change on the branch (`git status`, `git diff`). Commit it, and open a pull request
   by the rule of your copy. The update commits nothing and pushes nothing.

**The range rule: an update crosses at most one raise of the Harness version.** To go further, run
the update again from the new release. A release that raises the Harness version (H is greater,
and N is 0) affects each unattended caller of your copy: its release notes say what changed.

## What the update changes, and what it never changes

The update compares three trees: the starter at the release of your record (the base), the starter
at the target release, and the working tree of your copy. It reads only the paths that git tracks
in the base or in the target, and of these only the paths that differ between the base and the
target. For each such path:

| The three trees | The update |
|---|---|
| Your copy equals the base | Your copy takes the target: the path is `added`, `taken` or `removed` |
| Your copy equals the target | No change |
| Each side changed a text file | A three-way merge: `merged`, or a `conflict` with the markers in the file |
| Each other change of both sides | A `conflict`. Your file stays as it is |
| A folder that your copy removed as a whole | Nothing below it. The report names the folder once, `skipped` |

- **The update never writes a path that only your copy has:** your project folders
  `projects/<name>/`, your tickets in `.scratch/`, and your own files and skills.
- **A folder that you removed stays removed,** for example a Stack that no service of your copy
  uses.
- **A folder that the starter makes a file** (or a symlink) becomes that file when your folder
  equals the folder of the starter as a whole. When you changed a file below it, or your folder
  holds a file that the starter's folder does not (also an ignored file), it is a `conflict` of
  the kind `type`, and your folder stays as it is.
- **A new file of the starter arrives,** for example a new skill with its link. A file that the
  starter removed goes, when you did not change it.
- **The executable bit follows the same rule as the content.** A symlink arrives as a symlink.
- **The release record is one more path.** When you did not edit it, it takes the target release.
- **An update step by hand can change any file,** also in a project folder (for example a new key
  in each `service.env`). The agent reports each path of a project folder that a step changed.

## The stops before any write

The update script stops before it writes a file, also in the plan mode, when:

- your copy has uncommitted changes or untracked files in a path that the update compares
  (exit 2). The skill also needs a clean tree and the default branch, before it starts;
- the from-release is unknown, or the target is not a release tag, is not newer, or is past the
  range rule (exit 2). The last line names the reason. Past the range rule, it also names the
  newest target that the rule permits;
- a release in the range states `not accepted` for the spec folders of the version before, and
  your copy has an open spec folder (exit 1). Complete or cancel each one first
  (`docs/agents/issue-tracker.md`). The rule is in `docs/harness-interface.md`, "When the Harness
  version goes up".

## The report

The report has one line for each release in the range, then one line for each path that the
update changed or could not change, then the last line. A path starts at the root of your copy.
For example:

```text
release v1.1 accepted
added .agents/skills/<new skill>/SKILL.md
added .claude/skills/<new skill>
taken STARTER_RELEASE
added docs/releases/v1.1.md
merged kit/WORKFLOW.md
conflict standards/guidelines/<topic>.md content
update: from v1.0 to v1.1: added 3, taken 1, removed 0, merged 1, conflict 1, skipped 0
```

| Line | What it means |
|---|---|
| `release <tag> accepted`, `release <tag> not accepted` | A release in the range, with its line for the spec folders of the version before |
| `open <spec folder>/` | An open spec folder of your copy, when a release states `not accepted` |
| `update: from <from> to <to>: ...` | The last line of a plan or an update: the two releases and the count of each class |
| `update: stopped: ...` | The last line of the stop for the open spec folders |
| `update: usage error: <reason>` | The last line of each other stop |
| `update: could not run: <reason>` | The update could not run: no git, a failed call of git, or a fault of the starter |

The class of a path line, from a closed set:

| Class | The path |
|---|---|
| `added` | The starter added it, and your copy did not have it |
| `taken` | The starter changed it, and you did not: it takes the content and the executable bit of the target |
| `removed` | The starter removed it, and you did not change it |
| `merged` | Each side changed it, and the update combined both changes |
| `conflict` | Each side changed it, and the update could not combine them: the line ends with the kind |
| `skipped` | A folder that your copy removed: nothing below it is written |

The kind of a conflict, from a closed set:

| Kind | When | What your copy holds |
|---|---|---|
| `content` | Each side changed the same lines of a text file | The file with the markers in diff3 form |
| `binary` | Each side changed a file that is not text | Your file, as it was |
| `symlink` | Each side changed the target of a symlink | Your symlink, as it was |
| `type` | The path is not of one kind on the three sides (a file, a symlink, a folder) | Your path, as it was |
| `both-added` | The base does not have the path, and each side added it with another content | Your file, as it was |
| `removed-in-target` | The starter removed a path that you changed | Your file, as it was |
| `removed-in-copy` | You removed a path that the starter changed | No file |

The exit status of the update script:

| Exit | Meaning |
|---|---|
| 0 | The update wrote each change, with no conflict. In the plan mode: the plan has no conflict |
| 1 | A conflict remains for you; or the open spec folders stopped the update before any write (the last line `update: stopped: ...`) |
| 2 | A stop that you fix in the call or in the copy: nothing is written |
| 3 | The update could not run. A failed write can leave the writes before it: on the update branch, `git reset --hard` and `git clean -fd` undo them |

## Resolving a conflict

You decide each conflict. For each `conflict` line, the agent shows both sides and proposes a
resolution with its reason:

- the starter side: `git -C <clone> diff <from> <to> -- <path>`;
- your side: `git -C <clone> show <from>:<path> | diff -u - <path>`.

**In a file of the standards, the routes or the check values, the agent proposes your content.**
These files are `standards/GUIDELINES.md`, `standards/guidelines/`, `standards/gate-routes.txt`,
`standards/checks/`, and the same in each Stack folder. The agent names the starter change that
your content leaves out, so that you can take a part of it. A rule that you approved thus changes
only by your decision. In each other file, the agent proposes a content that keeps your change and
takes the starter change.

- **`content`:** the file holds the markers in diff3 form: your side after `<<<<<<< copy`, the
  base after `||||||| starter <from>`, the target after `=======`, up to `>>>>>>> starter <to>`.
  Replace each block with the decided text. Then
  `grep -nF -e '<<<<<<< copy' -e '>>>>>>> starter ' <path>` prints nothing. To keep your side as a
  whole, run `git checkout HEAD -- <path>`: the update made no commit, so `HEAD` holds your file.
- **Each other kind:** your path stays as it was. Keep it, or take the target side. The mode in
  `git -C <clone> ls-tree <to> -- <path>` tells the kind: for `100644` and `100755`, write the
  output of `git -C <clone> show <to>:<path>` to the path, and for `100755` set the executable
  bit; for `120000`, make a symlink whose target is that output; for a folder (`040000`), take each
  file below it.
- **`removed-in-target`:** keep your file, or remove it. **`removed-in-copy`:** leave the path
  removed, or take the target side.
- **A conflict in `STARTER_RELEASE`:** write the target's record, one line with the target tag.
  The record names the target at the end of each update.

## The update steps by hand

An update step is a change that a file comparison cannot make, for example a new key in each
`service.env`. The section "Update steps by hand" of the release notes of each release holds its
steps as a numbered list, or the line "This release has no update step by hand.". The agent does
each step of each release in the range, in the order of the releases. A step for a path that you
removed is skipped when you agree.

## A copy with no release record

A copy made before the first starter release, `v1.0`, has no `STARTER_RELEASE`. Name the starter
release or the commit that your copy came from:

```text
/update-from-starter --from <release or commit>
```

With no `--from`, the skill proposes one: the newest commit of the default branch of the starter
before the first commit of your copy, and its release when it has one. Confirm it, or name
another commit. The update then writes the record: `added STARTER_RELEASE`.

- **A copy with a record** updates from the release of its record. A `--from` that names another
  commit stops the update (exit 2).
- **A record of another form** stops the update (exit 2). Restore it from the history of your copy
  (`git log -p -- STARTER_RELEASE`).
- **A copy that removed its record** names its from-release with `--from`. Its report has
  `conflict STARTER_RELEASE removed-in-copy`: write the target's record.

## A copy with no update skill

A copy made before `v1.0` has no skill `update-from-starter`. It needs none of its own: the update
script and the skill of the clone of the starter do the work. The update adds the skill and its
link to your copy, so the next update starts with `/update-from-starter`.

- **With an agent:** clone the starter outside your copy (below), start an agent session at the
  root of your copy, and ask it to follow `<clone>/.agents/skills/update-from-starter/SKILL.md`
  with the clone as the starter.
- **By hand,** at the root of your copy, on its default branch, with a clean tree. Choose the
  target `<to>` from the list of the release tags. With a target past the range rule, the plan
  stops with exit 2, and its last line names the newest target that the rule permits.

  ```bash
  tmp="$(mktemp -d)"
  git clone --quiet https://github.com/erdinckocaman/ai-dev-harness.git "$tmp/starter"
  git -C "$tmp/starter" tag --list 'v*'
  git -C "$tmp/starter" checkout --quiet <to>
  bash "$tmp/starter/scripts/update-from-starter.sh" --starter "$tmp/starter" --copy . \
    --from <release or commit> --to <to> --plan
  ```

  Read the plan, and the release notes `"$tmp/starter/docs/releases/<tag>.md"` of each `release`
  line. Then run the update on a new branch:

  ```bash
  git switch -c update-to-<to>
  bash "$tmp/starter/scripts/update-from-starter.sh" --starter "$tmp/starter" --copy . \
    --from <release or commit> --to <to>
  ```

  Give `--from` only for a copy with no record. Resolve each conflict ("Resolving a conflict"), do
  the update steps by hand of each release, and run the tests and the data checks of the
  `README.md` of the target, step 5 of "Make your own copy". Then delete the clone
  (`rm -rf "$tmp"`), review the change and commit it.

## Another starter repository

Name another starter repository with `--starter <url or path>`: a git URL, or the path of a local
clone or mirror, for example the mirror of your company. A relative path starts at the root of your
copy. The repository holds the default branch of the starter and its release tags. The skill clones
it; the update script makes no network call. By hand, clone that repository in place of the public
URL.

## Known limits

- A release record with a CRLF line end (a checkout with `core.autocrlf`) has another form, and
  stops the update with exit 2.
