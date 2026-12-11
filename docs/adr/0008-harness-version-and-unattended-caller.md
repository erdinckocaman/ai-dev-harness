# One Harness version, one override and callable skills for an unattended caller

> **Status: Accepted.** (2026-12-11) Amends the guarded paths of ADR-0003: the gate guards the
> `SOURCE_REPO` of each `projects/*/service.env`, the path of `HARNESS_SOURCE_REPO`, and each
> linked git worktree of one of them. The rest of ADR-0003 holds for each guarded path.
> ADR-0006 and ADR-0007 hold.

An **unattended caller** is a program that starts an agent session in a copy with no person, and
that runs the neutral entry points itself. Before this decision, a copy stated no version, the
source repository was a path on the machine of one person, `implement-spec` always called its
review and made its own branch, and each skill ended with free text. So only a person at a
terminal could use a copy. The harness now gives a caller the parts below, each of which also
works for a person at a terminal. `docs/harness-interface.md` states each part and the rule for
a raise of the Harness version; this record gives the decisions and their reasons.

- **One number for a copy, in a file of its own.** `HARNESS_VERSION` at the root holds the
  Harness version, and its place and its form never change. A caller can thus read it before it
  knows the version, also through the API of a git host with no clone. A file of another form is
  no version, so a caller never guesses.
- **The contract version stays an inner value.** One Harness version has exactly one contract
  version, and a caller reads only the version file. The harness guards the match of the
  manifests itself (ADR-0007). A change of a skill result thus changes no manifest of a Stack.
- **The override of the source checkout has two parts,** `HARNESS_SOURCE_REPO=<project>:<path>`.
  A caller sets it in the environment of the session, and does not change `service.env`: the
  agent can commit a change of that file. The name has no `MS_KIT_` prefix: that prefix is for
  the context that an entry point gives to a Stack script, and for the variables of the tests.
- **Why two parts.** A copy holds more than one project. With a path only, the gate cannot know
  which Service the path belongs to. It must then apply the routes of each Stack of the copy,
  which ADR-0007 rejects ("One standards tree for every Stack"), and one project with no valid
  `STACK` then blocks each edit in the path. One variable with two parts cannot be half set.
- **The gate adds, and never replaces.** The path of the override is one more guarded path of
  the named project, and each `SOURCE_REPO` stays guarded. A value of the wrong form blocks each
  edit, because the gate cannot know which path to guard. The variable can thus only make the
  gate guard more, and the gate keeps the "no escape hatch" of ADR-0003.
- **The gate guards the linked git worktrees.** An implementer works in a linked worktree, at
  another path than its repository, so the gate asks git for the worktrees of each guarded path
  at each edit. A guarded path in a folder below the top folder of a git repository gives the
  same folder in each worktree, never the rest of that repository: else a `SOURCE_REPO` in a
  home folder or a monorepo in git would make the gate guard each file of it. This behavior is
  not in the closed list, so a change of it raises no Harness version.
- **Four callable skills, each with a result block of fixed fields.** A caller holds the schema
  of a result, so the harness fixes only the names, the meaning and the value sets. A skill
  prints the block also at a terminal: a skill has one behavior. `implement-spec` gets
  `--no-review` and `--on-current-branch`, and closes each ticket in a commit of its own at its
  merge: a push is then the checkpoint of the progress, and a new start works only the tickets
  that remain.
- **One check keeps the parts in step.** The interface check compares the version file, the
  interface document and the callable skills, on Linux and macOS in the CI.
- **The starter names no caller product.** Its documents say "unattended caller".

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
  version (`docs/harness-interface.md`). `docs/customizing.md` tells the owner of a copy.
- A kit script in a linked worktree needs `--repo`: the override and `SOURCE_REPO` name one
  checkout, not its worktrees.
- The gate asks git once for each guarded path in a git repository at each edit, so the time of
  an edit grows with the count of such paths.
