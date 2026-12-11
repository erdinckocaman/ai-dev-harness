---
name: implement-spec
description: "Implement the result of /to-spec and /to-tickets in code."
argument-hint: "<spec file> [--no-review] [--on-current-branch]"
disable-model-invocation: true
---

You have been provided a spec. This spec should have tickets associated with it, describing how to implement the spec.

The issue tracker is local markdown: `docs/agents/issue-tracker.md` describes the files, the `Status:` line and how work is closed (`Status: done — <commit>`).

The goal is the entire spec implemented on a single **integration branch**, with every ticket resolved the way the issue tracker closes work.

The tickets are not a list of steps. They are a **task graph** with blocking relationships between them. This means there is always a **frontier** of tickets which are ready to be grabbed.

Communication to and from subagents should be sparse. Communicate primarily through **context pointers**: to the spec, tickets, research notes, and previous commits. Don't duplicate information already available via pointers.

**Implementer subagents** should be run in the background where possible for maximum concurrency.

## Arguments

`/implement-spec <spec file> [--no-review] [--on-current-branch]`. The arguments are the text after the name of the skill, in this order:

- **The spec file:** the path of a `spec.md`, from the root of the harness. Its tickets are the files of the `issues/` folder beside it.
- **`--no-review`:** step 7 calls no `code-review` and makes no fix round. Each other step holds: the skill closes the tickets, cleans up the worktrees, and ends with its result.
- **`--on-current-branch`:** the integration branch is the branch that is checked out at the start (step 3).

Each option can come alone, with the other, or not at all. With no option, the skill reviews and fixes. A missing spec file, a spec file that does not exist, and an unknown argument stop the skill at step 1.

## Where the work happens

The place of the spec file tells what the work is on:

- **Work on the harness** (the spec is in `.scratch/` at the root): the **code repository** is the harness.
- **Work on a Service** (the spec is in `projects/<name>/.scratch/`): the code repository is the **source checkout** of the project. It is the path of the environment variable `HARNESS_SOURCE_REPO` when its value `<project>:<path>` names the project, else `SOURCE_REPO` in `projects/<name>/service.env`.

The integration branch and the branch of each ticket are in the code repository. The tickets and their `Status:` lines are in the harness.

## Steps

1. Read the arguments, then the spec and its tickets to understand the task graph. Find the code repository (see "Where the work happens").

2. (optional) Use an **exploration subagent** to conduct any exploration required by the tickets - relevant codebase files or external documentation. Ensure the exploration subagent can save files - it should save its markdown notes in a directory outside the repo, accessible by all future subagents. This lets **implementer subagents** focus on implementation rather than exploration.

3. Check out the integration branch in the code repository:
   - With `--on-current-branch`, the integration branch is the branch that is checked out there at the start. Create no integration branch, and switch to no other branch there. A detached `HEAD` is no branch: stop.
   - With no `--on-current-branch`, create the integration branch from the branch that is checked out, with the name that the user gives, else the name of the spec folder (its `<feature-slug>`), and check it out. When the branch exists from an earlier start, check it out and go on with it: a new start goes on from the tickets that the earlier start closed.

   If the issue tracker closes work through PRs, or the user asks for one, open a draft PR after the first merge in step 5 (a branch with no commits ahead of main can't open one), marked as closing the spec and tickets.

   Completion criterion: `git -C <code repository> branch --show-current` prints the integration branch.

4. Use **implementer subagents** to implement each ticket of the frontier. The frontier is each ticket with no terminal state whose `Blocked by:` tickets are all `done`: read the `Status:` lines as they are after step 3. A ticket that is `done` or `wontfix` is never in the frontier, so a new start works only the tickets that remain. Give each ticket one implementer in a start.

   Each implementer subagent works in its own linked git worktree of the code repository (for a Service, of the source checkout), on its own branch, at a path outside the harness and the source checkout. Each implementer subagent:
   - confirms its worktree is based on the integration branch before starting, and resets onto it if not;
   - for a Service, gives the path of its worktree to each kit script with `--repo`, from the root of the harness: for example `kit/scripts/build.sh --project <name> --repo <worktree>`, and the same for `test.sh` and `check.sh`;
   - calls the Skill tool with `tdd` to build the ticket;
   - leaves the `Status:` line of its ticket to the merger;
   - merges the integration branch tip into its own branch before reporting done

5. Once an **implementer subagent** completes, merge its work to the integration branch with a **merger subagent**, and close the ticket at its merge. The merger subagent:
   1. merges the branch of the ticket into the integration branch with `--no-ff`, so that the ticket has its own merge commit for its close;
   2. changes the state in the `Status:` line of the ticket to `done — <short hash of the merge commit>`, and keeps the markup of the line;
   3. commits that change alone, in the harness, on the branch that is checked out there. For work on the harness, this is the integration branch.

   Close each ticket at its merge: then the record is true at each point where the session can stop, and a push of the branch holds the progress. Completion criterion: the `Status:` line of the ticket names its merge commit, in a commit that changes no other line.

6. If this changes the **frontier** of available tickets, kick off more **implementer subagents** to work on the new tickets. This allows for maximum concurrency.

7. Once each ticket has a terminal state: with `--no-review`, go to step 8. Else call the Skill tool with `code-review` in the code repository, on the integration branch, with its two arguments, so that it asks for neither:
   - the fixed point: the merge base of the integration branch and the default branch of the code repository, `git -C <code repository> merge-base <integration branch> <default branch>`. The default branch is `origin/<DEFAULT_BRANCH>` for a Service (`service.env`), and `origin/HEAD` for the harness or when `DEFAULT_BRANCH` is empty;
   - the spec file.

   The result block of `code-review` ends its own step only: go on. Fix all issues raised by the code review in a single **implementer subagent**, and merge its work as in step 5, with no ticket to close.

8. If a draft PR exists, mark it ready for review.

9. Clean up all **implementer subagent** worktrees with `git worktree remove`. The branches of the tickets stay. Completion criterion: `git -C <code repository> worktree list` shows none of them.

10. End with the result block (see "Result").

## Result

End the last message of the skill with the result block. Give it in each case: at a terminal too, and also when you stop before the end of the skill. When you ask the user a question and wait for the answer, the skill has not ended: give the result block at the end of the skill.

```text
result: implement-spec
outcome: <done or stopped>
reason: <one line; empty when the outcome is done>
spec: <the path of the spec file>
branch: <the integration branch>
tickets-done: <the path of each ticket with the state done>
tickets-open: <the path of each ticket with no terminal state>
review: <done or skipped>
```

- The result block is the last lines of the message: one `name: value` line for each field, in the order of the template, with no other line between them. The last line of the message is the line of the last field, so put no code fence around the block. Each field is present, also with an empty value: then the line is the name and the colon.
- **Stop** when an argument is wrong, when a step cannot go on, or when the frontier is empty and a ticket stays open (for example, a ticket that is blocked by a `wontfix` ticket). When an implementer cannot finish its ticket, the ticket stays open: go on with the tickets that do not depend on it, then stop. At a stop, clean up as in step 9, then end with the result block.
- `outcome` is `done` when the skill reached the end of step 9, and `stopped` when it stopped before. It is `done` only when `tickets-open` is empty. `reason` is empty when the outcome is `done`. Else it says in one line why the skill stopped.
- `spec` is the path of the spec file. `branch` is the name of the integration branch, in the code repository. Each one is empty when the skill stopped before it knew the value.
- Read `tickets-done` and `tickets-open` from the `Status:` lines of the ticket files at the end, in the order of the numbers. A `wontfix` ticket is in neither list.
- `review` is `done` when `code-review` ran in this start, and `skipped` with `--no-review`. With no `--no-review`, it is empty when the skill stopped before step 7.
- A path starts at the root of the harness and has no whitespace. A list separates its items with one space.
