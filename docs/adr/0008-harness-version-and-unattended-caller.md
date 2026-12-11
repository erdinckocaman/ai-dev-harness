# One Harness version, one override and callable skills for an unattended caller

> **Status: Accepted.** (2026-12-11) Amends the statement of the guarded paths of ADR-0003.
> ADR-0006 and ADR-0007 hold.

An **unattended caller** is a program that starts an agent session in a copy with no person, and
that runs the neutral entry points itself. Before this decision, only a person at a terminal
could use a copy: a copy stated no version, the source repository was a path on the machine of
one person, `implement-spec` always called its review and made its own branch, and each skill
ended with free text. The harness now gives a caller the parts below. Each part also works for a
person at a terminal, and none names a caller. `docs/harness-interface.md` states each part; this
record gives the reasons.

- **One number for a copy.** The file `HARNESS_VERSION` at the root of the copy holds one
  positive whole number and one newline, and nothing else. The first value is 1. Its place and
  its form never change, so a caller can read it before it knows the version, also through the
  API of a git host with no clone. A file of another form is no version: a caller never guesses.
  No kit script and no hook reads the file at run time. A record of another kind gets a file of
  its own.
- **The contract version stays an inner value.** The Harness version covers a closed list: the
  version file, the neutral entry points of the Stack contract, the override, the project
  folder, the gate connection, the tracker files and the callable skills. One Harness version
  has exactly one contract version. A raise of the contract version raises the Harness version
  in the same change; a raise of the Harness version does not raise the contract version. A
  caller reads only the version file, never a manifest: the harness guards the match of the
  manifests itself (ADR-0007). The rule for a raise has one home, `docs/harness-interface.md`,
  "When the Harness version goes up".
- **The override of the source checkout has two parts.** `HARNESS_SOURCE_REPO=<project>:<path>`
  names one project folder and the absolute path of the source checkout of that project. A
  caller sets it in the environment of the session, and does not change `service.env`: the
  agent can commit a change of that file. The neutral entry points that take `--repo` use the
  path before `SOURCE_REPO`, and `--repo` still wins. A value of the wrong form stops each of
  them with exit 2. The name has no `MS_KIT_` prefix: that prefix is for the context that an
  entry point gives to a Stack script, and for the variables of the tests.
- **Why two parts.** A copy holds more than one project. With a path only, the gate cannot know
  which Service the path belongs to. It must then apply the routes of each Stack of the copy,
  which ADR-0007 rejects ("One standards tree for every Stack"), and one project with no valid
  `STACK` then blocks each edit in the path. One variable with two parts cannot be half set.
- **The gate adds, and never replaces.** The path of the override is one more guarded path of
  the named project, with the common routes and the routes of the Stack of that project. The
  `SOURCE_REPO` of each project stays guarded. A value of the wrong form blocks each edit of the
  session, and a project with no folder or no `service.env` blocks each edit in the path. The
  variable can thus only make the gate guard more. It is not the escape hatch that ADR-0003
  rejects: the gate still has no bypass.
- **The gate guards each linked git worktree of a guarded repository.** An implementer works in
  a linked worktree, at another path than its repository. The gate asks git for the worktrees
  of each guarded repository at each edit, and guards each one with the routes of the same
  Service. A path that is not a git repository, and a git that fails, give no worktree: the gate
  still guards the path itself, as before. This behavior is not in the closed list, so a change
  of it raises no Harness version.
- **Four callable skills, each with a result block.** `to-spec`, `to-tickets`,
  `implement-spec` and `code-review` state their arguments in an "Arguments" section. Each one
  ends its last message with a result block: one `name: value` line for each fixed field. The
  schema of a result stays with the caller; the harness fixes the names, the meaning and the
  value sets. A skill prints the block also at a terminal: a skill has one behavior.
  `implement-spec` gets `--no-review` and `--on-current-branch`, and closes each ticket in a
  commit of its own when its work is merged. A push then holds the progress, and a new start
  works only the tickets that remain. No skill gets a mode for the questions that it asks a
  person.
- **The interface check** (`scripts/check-interface.sh`) keeps the version file, the interface
  document and the callable skills in step. The CI runs it and its test on Linux and macOS.
- **The starter names no caller product.** Its documents say "unattended caller".

## Amendment of ADR-0003

ADR-0003 says: "A source repository is registered when `SOURCE_REPO` of a
`projects/*/service.env` names it." The gate now guards these paths: the `SOURCE_REPO` of each
`projects/*/service.env`, the path of `HARNESS_SOURCE_REPO`, and each linked git worktree of
one of them. The rest of ADR-0003 holds for each guarded path: the gate keeps to path-certain
rules, and a write through the shell still passes.

## Considered Options

- **The contract version as the version that a caller reads.** Rejected: a change of a skill
  result would then change the manifest of each Stack, and a caller would read a manifest to
  know the copy.
- **A version line in a file of another kind** (for example the `README.md`, or a file of
  release records). Rejected: a caller must then parse a file whose form can change.
- **A change of `SOURCE_REPO` in `service.env` for the run.** Rejected: the agent can commit the
  change, and the path is then wrong on each other machine.
- **An override with a path only.** Rejected: see "Why two parts".
- **Two variables, one for the project and one for the path.** Rejected: a caller can set one
  without the other.
- **An override that replaces `SOURCE_REPO` in the gate.** Rejected: an environment variable
  then removes a guard, and the gate gets a bypass.
- **A mode of a skill for its questions to a person.** Rejected: a caller gives the inputs, and
  answers each question or replaces it with a step of its own. A mode gives one skill two
  behaviors.

## Consequences

- A change of a part of the closed list breaks an unattended caller, and raises the Harness
  version by the rule of `docs/harness-interface.md`. `docs/customizing.md` tells the owner of
  a copy. A correction of wording, a rule, a guideline and a route raise nothing.
- A kit script in a linked worktree needs `--repo`: the override and `SOURCE_REPO` name one
  checkout, not its worktrees.
- `new-project` and the hurl runner do not read the override.
- The gate asks git once for each guarded git repository at each edit, so the time of an edit
  grows with the count of the git repositories that the copy guards.
