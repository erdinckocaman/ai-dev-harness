# The starter publishes releases, and a copy takes one with the update skill

> **Status: Accepted.** (2026-12-12) Amends ADR-0006: the starter publishes releases, and a copy
> takes a newer release when its owner wants. The rest of ADR-0006 holds: each copy owns each of
> its files, and there is no sync and no overlay. ADR-0007 and ADR-0008 hold.

Before this decision, the starter had no release. Its default branch moved with each merge, so a
person could not name a state of the starter, or read what changed between two states. "Use this
template" starts a copy with a fresh history, so a copy and the starter have no common commit, and
an update is not a `git merge`. A copy held no record of the state that it came from, so the base
of a three-way comparison was unknown. A fix of the starter reached only new copies (ADR-0006),
and a person who wanted it compared the whole tree by hand.

The starter now publishes releases. A copy takes a release when its owner wants, at a terminal,
through the update skill `update-from-starter`. The starter promises the update steps and a
three-way update, not an update with no conflict. There is no sync, no overlay and no update by a
program. Each copy still owns each of its files: the update proposes, and the owner decides each
conflict and makes each commit.

- **A starter release is a tag `v<H>.<N>` with its release notes.** H is the Harness version of
  the tree, and N counts the releases of that Harness version from 0. A reader of the tag list
  thus sees each raise of the Harness version. A release never moves: the next release fixes a
  fault.
- **Each change of the default branch of the starter is one release.** The merge raises the
  release record and adds the release notes. The default branch thus holds only released states,
  and "Use this template" always copies a state with a true record.
- **The release notes live in the tree,** one file for each release in `docs/releases/`, in a
  fixed form that a script can read. The GitHub release is a copy of the file. The text thus has
  one home, and a clone holds the notes of each release.
- **The release record is `STARTER_RELEASE` at the root,** with one tag. "Use this template"
  copies it, so each new copy starts with a true record. It is not the version file (ADR-0008),
  and it is not in the closed list: no unattended caller reads it. In a copy, the update writes it,
  and a person never edits it by hand.
- **The CI of the starter creates the tag and the GitHub release,** after both test jobs pass,
  only for a push to the default branch, and only in the starter repository. The owner of the
  starter cannot forget a tag, no failed state is released, and a copy gets no release that its
  owner did not make. A release check keeps the record, the version file, the release notes and
  the tags in step.
- **The update compares three trees, file by file:** the starter at the release of the record
  (the base), the starter at the target release, and the copy. A file that the owner did not
  change takes the starter change. A file that both changed is merged with `git merge-file`, and a
  conflict goes to the person. A path that only the copy has is never written, and a folder that
  the copy removed stays removed.
- **The update script of the target release runs, from a temporary clone.** The skill fetches the
  starter, and the script makes no network call. A fix of the update thus has effect at once, also
  in a copy whose own skill is older or missing. Each git URL or path works, for example a mirror.
- **An update crosses at most one raise of the Harness version.** The callable skills of a Harness
  version accept the spec folders of the version before it, and of no older version. That rule
  has one home: `docs/harness-interface.md`, "When the Harness version goes up". The update stops
  before any write when a release in the range does not accept the open spec folders of the copy.
- **The update commits nothing,** and leaves its change on a new branch. The owner reviews the
  change, commits it, and opens a pull request by the rule of the copy.

## Considered Options

- **A default branch that can be ahead of the last release.** Rejected: a new copy could then
  start between two releases, and its record would not name its true state.
- **A `git merge` of the starter into the copy.** Rejected: a copy from "Use this template" has no
  common commit with the starter, so git has no base for the merge.
- **A supported sync, with the core of the starter apart from the customization points in an
  overlay.** Still rejected (ADR-0006): it needs an overlay design for the standards, the routes
  and the skills. The three-way update keeps the owner's changes with no such design.
- **An update by a program, for example a job that opens a pull request in each copy.** Rejected:
  a conflict in a file of the standards needs the owner's decision, and a copy owns its files.
- **The release notes only in the GitHub release.** Rejected: a clone or a mirror would not hold
  them, and the update skill reads them from the tree.
- **The record in `HARNESS_VERSION`.** Rejected: the version file holds one number, and its form
  never changes (ADR-0008).
- **The update script of the copy.** Rejected: a copy made before the update script has none, and
  an older script does not have the fixes of the target.
- **An update across more than one raise.** Rejected: the rule for the spec folders covers one
  raise only.
- **An automatic resolution of a conflict.** Rejected: the owner's standards give way to the
  starter's only by the owner's decision.

## Consequences

- ADR-0006 said that a fix in the starter reaches only new copies. Now a fix reaches an existing
  copy at its next update, with the update steps of its release notes.
- A copy that changed many files of the starter gets many conflicts at its first update. The plan
  mode of the update shows each one before any write, and the owner can stop there.
- A copy made before the first release has no record: its owner names the starter commit that the
  copy came from. A copy made before the Stack contract first follows
  `docs/updating-to-the-stack-contract.md`. `docs/updating-from-the-starter.md` is the page for
  the owner of a copy.
- The condition of the release job names the starter repository, so a rename of the repository
  stops the releases with no error. The owner of the starter merges the next change only after the
  release job of the merge before has passed. `docs/releasing-the-starter.md` is the page for the
  owner of the starter.
- At a raise of the Harness version, the owner of the starter tests `implement-spec` of the new
  tree by hand on an open spec folder of the version before, and records the result in the release
  notes.
- A copy can delete the release job: it never runs there.
