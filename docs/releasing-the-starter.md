# Releasing the starter

This page is for the owner of the starter. Each change of the default branch of the starter is one
starter release (ADR-0009): a tag `v<H>.<N>` on the commit of the merge, with its release notes.
The owner of a copy reads the release notes, and takes the release with the update skill
(`docs/updating-from-the-starter.md`).

- **The tag** is `v<H>.<N>`. H is the Harness version of the tree (`HARNESS_VERSION`). N counts the
  releases of that Harness version from 0, and a raise of the Harness version starts N at 0 again.
  H and N are decimal digits with no leading zero, and H is 1 or more. The order of two releases
  is the order of H, then of N, as numbers: `v1.10` is newer than `v1.9`.
- **The release record** `STARTER_RELEASE` at the root names the release of the tree: one line
  with the tag, and one newline at the end.
- **A release never moves.** Move or delete no tag, and delete no release notes file. The next
  release fixes a fault of a release.

## The steps of a release

Do steps 1 to 4 on the branch of the change, before the merge.

1. **Name the next release:** the release of `STARTER_RELEASE` with N one greater. After `v1.3`
   comes `v1.4`. For the first release of a new Harness version, follow "A raise of the Harness
   version" first.
2. **Write the tag into the release record:** `printf '%s\n' v1.4 > STARTER_RELEASE`.
3. **Write the release notes,** `docs/releases/v1.4.md`, in the form of "The release notes".
4. **Run the release check and the tests** of the `README.md`, step 5 of "Make your own copy". Each
   test ends with 0 failed, and each data check with `OK`:

   ```bash
   bash scripts/check-release.sh
   bash scripts/test-check-release.sh
   ```

5. **Push the branch, and see both test jobs of the CI pass.**
6. **Merge the change into `main` with one push,** for example one merge of a pull request. The
   release job runs after the test jobs of that push.
7. **Check the release on GitHub:** the tag on the commit of the merge, and the GitHub release
   with the release notes as its body.
8. **Wait for the release job before the next merge.** The release jobs that wait run in the order
   in which their test jobs end, not in the order of the pushes. When the newer one runs first,
   the older one fails at the release check ("a tag newer than the record"), and its release gets
   no tag and no GitHub release. To repair a missed release, create its tag on the full commit name
   of its merge, with its GitHub release:

   ```bash
   gh release create v1.4 --target <full commit name> --title "Starter release v1.4" \
     --notes-file docs/releases/v1.4.md --latest=false
   ```

## The release notes

One file for each release, in the folder `docs/releases/`. The name of the file is the tag with
the extension `.md`: `docs/releases/v1.4.md`. The GitHub release is a copy of the file, so the
text has one home. The fixed form:

```markdown
# Starter release v1.4

Spec folders of the version before: accepted

## What changed

<text for the owner of a copy>

## Update steps by hand

This release has no update step by hand.
```

- **Line 1 is the title line,** `# Starter release <tag>`, with the tag of the name of the file.
  Lines 2 and 4 are empty. Line 5 is `## What changed`.
- **Line 3 is the line for the spec folders of the version before:** `Spec folders of the version
  before: accepted` or `Spec folders of the version before: not accepted`. A release that does
  not raise the Harness version states `accepted`: it cannot change the tracker files, because
  they are in the closed list. The first release of a raise states the value of its Harness
  version in the table of the Harness versions: `yes` is `accepted`, and `no` is `not accepted`.
- **"What changed"** holds one or more lines of text for the owner of a copy. It says when the
  release raises the Harness version.
- **"Update steps by hand"** holds the steps as a numbered list, in their order, or the line
  `This release has no update step by hand.` alone. An update step is a change that a file
  comparison cannot make, for example a new key in each `service.env`. Text before the list is
  free.
- **The headings of level 2 are these two, in this order, and no other.** A heading of level 3 is
  free. A line of a fenced block is no heading.
- **The folder holds only release notes files.** An entry that is not a file, or a file with
  another name, is a finding. A name that starts with a dot is not read.

The release check, `scripts/check-release.sh`, finds each fault of the form, a gap in N, and a
record that does not name the newest release. Its header comment lists each finding.

## The release job

The CI workflow, `.github/workflows/test.yml`, has a third job, `release`.

- **It runs only after both test jobs pass, only for a push to `main`, and only in the starter
  repository.** Its condition names the starter repository, `erdinckocaman/ai-dev-harness`. It
  never runs in a copy, for a pull request, or for the push of a tag.
- **Only this job can write the contents of the repository.** Each other job only reads them.
- **One release job runs at a time,** and a release job that waits is not cancelled.
- **Its first step is the release check in the mode for the tags:**
  `bash scripts/check-release.sh --tags`. It fails for a tag that is newer than the record, a tag
  with no release notes file, and the tag of the record on a commit other than the pushed commit.
- **Then the job acts on the tag of the record:**
  - no tag: the job creates the tag on the pushed commit, and the GitHub release. The title is the
    title line with no `# `, and the body is the release notes file;
  - the tag on the pushed commit, with no GitHub release (a tag made by hand): the job creates only
    the GitHub release;
  - the tag and its GitHub release exist: the job creates nothing. A re-run thus changes nothing;
  - the tag on another commit: the release check already failed, with the message that the
    default branch changed with no new release.
- **The job uses the token of the workflow,** so the tag that it creates starts no new run.

**A rename of the starter repository stops the releases with no error.** The condition then names
a repository that does not exist, so GitHub skips the job, and a skipped job counts as a success.
After a rename, change the name in the condition of the job and in the header comment of the
workflow. `git grep -n 'erdinckocaman/ai-dev-harness'` lists each other place that names the
repository, for example the clone URL of the `README.md` and the default starter of the update
skill.

When the release check of the job fails with "the default branch changed with no new release", a
change reached `main` with no new release. Merge the next change with the next release: its record
and its release notes. A re-run of an older run after a newer release fails with "a tag newer
than the record", and creates nothing.

## A raise of the Harness version

The first release of a new Harness version has extra steps. The rule for a raise, and the rule for
the spec folders of the version before, have one home: `docs/harness-interface.md`, "When the
Harness version goes up". Do these steps on the branch of the change, before step 1 of "The steps
of a release":

1. **Make the change of the raise,** as that section says. It includes the row of the new version
   in the table of the Harness versions, with its value of the column "Accepts the spec folders of
   the version before": `yes` or `no`. Then run `bash scripts/check-interface.sh`.
2. **Test by hand that the new tree accepts a spec folder of the version before.**
   1. Make an open spec folder with the tree of the version before: in a throwaway copy of the
      last release of that version, run `to-spec` and `to-tickets`, and leave each ticket open.
   2. Copy the spec folder into a throwaway copy of the new tree, at the same place.
   3. In a Claude Code session at the root of that copy, run
      `/implement-spec <spec file> --no-review`, with the `implement-spec` of the new tree.
   4. Note the result: the skill read the spec and the tickets of the version before, and worked
      them; or the point where it failed. When it fails and the raise cannot keep the rule, the
      value of step 1 is `no`.
3. **The release is `v<H>.0`,** with the new Harness version as H.
4. **Write the release notes:** the line for the spec folders follows the value of step 1, and
   "What changed" says that the release raises the Harness version, what changed for an unattended
   caller, and the result of the test by hand: the spec folder, the command, and the outcome. For
   `not accepted`, tell the owner of a copy to complete or cancel each open spec folder before the
   update: else the update stops before any write.

Then follow "The steps of a release" from step 2. The release check compares the line for the spec
folders with the table.
