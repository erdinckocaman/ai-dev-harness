# The interface for an unattended caller

An **unattended caller** is a program that starts an agent session in a copy with no person, and
that runs the neutral entry points itself. A **callable skill** is a skill that an unattended
caller can name: it states its arguments and its result in a fixed form. Each part below also
works for a person at a terminal, and none needs a caller.

This document lists all that an unattended caller relies on in a copy: all that the Harness
version covers. It is the one home of the table of the Harness versions, the table of the
callable skills, the form of the result block, the rule for a raise of the Harness version, and
the rule for the spec folders of the version before. A change of a part of the closed list ("What
the Harness version covers") breaks an unattended caller that does not support the new Harness
version. The interface check keeps the version file, this document and the callable skills in
step (see "The interface check"). The reasons for each part are in
`docs/adr/0008-harness-version-and-unattended-caller.md`.

## The version of this tree

This tree: Harness version 2, contract version 1.

The line above states the pair of this tree: the Harness version, and the contract version of
the Stack contract that the harness core implements. The line has a fixed form, on a line of its
own, one time in this document:

```text
This tree: Harness version <n>, contract version <n>.
```

The interface check compares the line with `HARNESS_VERSION`, and with `MS_KIT_CONTRACT_VERSION`
in `kit/scripts/lib/service-env.sh`.

## The version file

- **The name is `HARNESS_VERSION`, and the place is the root of the copy.**
- **The form:** one line with one positive whole number in decimal digits, with no leading zero,
  and one newline at the end. The file holds nothing else: no key, no comment, no blank line. For
  Harness version 1, the file holds two bytes: `1` and a newline.
- **The place and the form never change,** in each Harness version. A caller can thus read the
  file before it knows the version, also through the API of a git host, with no clone.
- **A reader that finds no file, or a file of another form, has no Harness version.** It never
  guesses a number.
- **No script of the kit and no hook reads the file at run time.** The file is a statement for a
  caller. Three scripts of the harness read it: the interface check (`scripts/check-interface.sh`)
  and the release check (`scripts/check-release.sh`) read the file of the tree, and the update
  script (`scripts/update-from-starter.sh`) reads the file of the starter at a from-release that
  is a commit, in its clone of the starter.
- **A record of another kind never goes into the version file.** It gets a file of its own. For
  example, the release record `STARTER_RELEASE` names the starter release of a copy
  (`docs/updating-from-the-starter.md`). It is not in the closed list, and no unattended caller
  reads it.

## The Harness version and the contract version

- **A caller reads only the version file.** It reads no manifest of a Stack.
- **The contract version is an inner value of the harness.** The manifest of each Stack states it
  in `CONTRACT_VERSION`, and the harness core holds its one value in `MS_KIT_CONTRACT_VERSION`
  (`stacks/CONTRACT.md`). The harness guards the match itself: an entry point exits 3 when a
  manifest states another contract version, and the conformance test
  (`stacks/test-conformance.sh`) compares each manifest with the core.
- **One Harness version has exactly one contract version.** A raise of the contract version
  raises the Harness version in the same change. A raise of the Harness version does not raise
  the contract version.

| Harness version | Contract version | Accepts the spec folders of the version before | What changed |
|---|---|---|---|
| 1 | 1 | — | The first version: each part of the closed list, as this document states it |
| 2 | 1 | yes | The script of the `new-project` skill accepts a folder below the top folder of a git repository as the repository of a service: exit `0` for a path that had exit `1`. The input of `detect` names that folder too (`stacks/CONTRACT.md`, "`detect`") |

The column "Accepts the spec folders of the version before" states whether the callable skills of
the version accept the spec folders and the tickets of the Harness version before it (see "When
the Harness version goes up"). The value set:

- **`yes` or `no`** for a version after 1.
- **`—`** for version 1, which has no version before. The character is the em dash (U+2014). A
  hyphen or another dash is another value.

The interface check and the release check (`scripts/check-release.sh`) read this table: the
header row as it is, the Harness version in the first column, and the value of the column
"Accepts the spec folders of the version before". A cell of that column holds the value alone,
with no backticks and no other text.

## What the Harness version covers

The Harness version covers this closed list, and nothing else:

| Part | Name and place | What a caller relies on |
|---|---|---|
| The version file | `HARNESS_VERSION` at the root of the copy | Its place and its form. They never change |
| The Stack contract | The six neutral entry points of the table "The operations" of `stacks/CONTRACT.md`: `kit/scripts/build.sh`, `test.sh`, `check.sh`, `set-version.sh` and `run-local.sh`, and the script of the `new-project` skill, `.agents/skills/new-project/scripts/new-project.sh` | Their names, arguments, result lines and exit statuses, at the contract version of the pair |
| The override | The environment variable `HARNESS_SOURCE_REPO`, with the value `<project>:<path>` (see "The override") | The name of the variable and the form of its value |
| The project folder | `projects/<name>/service.env`, with the common keys `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH` (`kit/scripts/README.md`) | The place of `service.env`, and the common keys |
| The gate connection | `.claude/settings.json` connects the gate script `hooks/standards-gate.sh` | The settings file that connects the gate, and the place of the gate script |
| The tracker files | A spec folder `.scratch/<feature-slug>/` (at the root for the harness, in `projects/<name>/` for a service), its `spec.md`, a ticket file `issues/<NN>-<slug>.md`, and the `Status:` line of each (`docs/agents/issue-tracker.md`) | The place and the form of a spec folder, of a ticket file and of its `Status:` line |
| The callable skills | `.agents/skills/<name>/SKILL.md`, with its link `.claude/skills/<name>`; the table of "The callable skills" | Their names, their arguments and the fields of their results |

### The override

- **The name is `HARNESS_SOURCE_REPO`.** A caller sets it in the environment of the agent
  session.
- **The value has two parts: `<project>:<path>`.** The project is the name of a project folder in
  `projects/`. The path is the absolute path of the source checkout of that project. The first
  colon divides the value. An empty variable is the same as no variable.
- **A value of the wrong form:** no colon, an empty part, a project name that is not a folder
  name, or a path that is not absolute.
- **The neutral entry points.** The five entry points that take `--repo` read the override:
  `build.sh`, `test.sh`, `check.sh`, `set-version.sh` and `run-local.sh`. The source
  repository of a call is `--repo`, else the path of the override when its project is the
  project of the call, else `SOURCE_REPO`. An override for another project has no effect on the
  call. A value of the wrong form stops each of the five with exit 2, also with `--repo`, and
  also for a call of another project. The message names the variable and the form. A path that
  is not a folder is exit 2. The Stack script gets the source repository of the call in
  `MS_KIT_REPO`, as before: the contract version does not change.
- **The script of `new-project` and the hurl runner (`kit/scripts/run-suite.sh`) do not read the
  override.**
- **The standards gate adds, and never replaces.** The path of the override is one more guarded
  path of the named project, with the common routes and the routes of the Stack of that project.
  The `SOURCE_REPO` of each project stays guarded. A value of the wrong form blocks each edit of
  the session. A project with no folder or no `service.env` blocks each edit in the path. The
  behavior of the gate is not in the closed list: the header of `hooks/standards-gate.sh` states
  it, also the linked git worktrees that the gate guards.

## The callable skills

| Skill | Arguments | Fields after the three common fields |
|---|---|---|
| `to-spec` | None: the subject comes from the conversation | `spec` |
| `to-tickets` | The spec file | `spec`, `tickets` |
| `implement-spec` | The spec file, `--no-review`, `--on-current-branch` | `spec`, `branch`, `tickets-done`, `tickets-open`, `review` |
| `code-review` | The fixed point, and the spec file when there is one | `fixed-point`, `spec`, `standards-violations`, `standards-judgements`, `spec-findings` |

The interface check reads this table: the header row as it is, the name of a skill in backticks
in the first column, and the name of each field in backticks in the third column. No other skill
is callable.

- **The arguments have a fixed form:** in the order of the table, separated by spaces. A spec
  file is the path of a `spec.md`, from the root of the harness.
- **`to-spec`** takes no argument. Text after its name is a part of the conversation.
- **`to-tickets`** takes the spec file. With no argument, it breaks the plan or the discussion
  of the conversation.
- **`implement-spec`** takes the spec file, then the options:
  - `--no-review`: the skill does not call `code-review`, and makes no fix round. Each other
    step holds: it closes the tickets, cleans the worktrees, and ends with its result.
  - `--on-current-branch`: the integration branch is the branch that is checked out at the
    start, in the source checkout for a service and in the harness for work on the harness. The
    skill creates no integration branch, and switches to no other branch there. A detached
    `HEAD` is no branch: the skill stops.
  - In each mode, a ticket gets `Status: done` with its merge commit when its work is merged
    into the integration branch, in a commit of its own in the harness. A start works only the
    tickets with no terminal state. With no option, the skill reviews and fixes.
  - The source checkout of a service is the path of the override when the override names the
    project, else `SOURCE_REPO`.
- **`code-review`** takes the fixed point (a commit, a branch, a tag or a merge base), and the
  spec file when there is one. A spec file of the argument comes before a spec that the skill
  finds itself.
- **No callable skill has a mode for the questions that it asks a person.** `to-spec` checks the
  seams with the user, `to-tickets` asks for the approval of the breakdown, and `code-review`
  asks for a missing fixed point, and for the spec when it finds none. A caller gives the
  inputs, and answers each question or replaces it with a step of its own. A question is not the
  end of a skill (see "The result block").

## The sections of a callable skill

The `SKILL.md` of each callable skill has two sections. Each one starts with a heading of level 2
at the left margin, and ends at the next heading of level 1 or 2:

- **`## Arguments`** states the arguments of the skill, in the order of the table, and what each
  one is.
- **`## Result`** holds a template of the result block: a fenced code block with one line for each
  field, in the fixed order. Each line starts at the left margin with the name of the field and a
  colon, and then a space and a description of the value, or nothing. The section can also state
  the values in text.

The interface check finds a field only in this form: a line of a fenced block of the "Result"
section that starts with the name of the field and a colon. A field that only the text names is
not found. The check reads the three common fields from the list "The three common fields" of
"The result block": the name in backticks at the start of each item. A skill that is not in the table has no "Result" section. For example, the two
sections of `to-tickets`, with the text after the template left out:

````markdown
## Arguments

`/to-tickets <spec file>`. The spec file is the path of a `spec.md`, from the root of the
harness. With no argument, break the spec, the plan or the discussion of the conversation.

## Result

End the last message of the skill with the result block. Give it in each case: at a terminal
too, and also when you stop before the end of the skill. When you ask the user a question and
wait for the answer, the skill has not ended: give the result block at the end of the skill.

```text
result: to-tickets
outcome: <done or stopped>
reason: <one line; empty when the outcome is done>
spec: <the path of the spec file>
tickets: <the path of each ticket file that you wrote, in the order of the numbers>
```
````

## The result block

- **The form.** The last lines of the last message of a callable skill are the result block: one
  `name: value` line for each field, with no other line between them. The order is the three
  common fields, then the fields of the row of the skill, in the order of the table. Each field
  is present, also with an empty value: then the line is the name and the colon. The last line
  of the message is the line of the last field: no code fence surrounds the block.
- **The skill prints the result block in each case:** also at a terminal, and also when it stops
  before its end. A skill has one behavior.
- **A last message with no result block** means that the skill did not reach its end, for
  example because it waits for the answer to a question. A caller treats such a message as the
  outcome `stopped`.
- **The three common fields:**
  - `result` is the name of the skill.
  - `outcome` is `done` or `stopped`. `stopped` means that the skill did not reach its end.
  - `reason` is one line. It is empty when the outcome is `done`.
- **The values.** A path starts at the root of the harness, and has no whitespace. A list
  separates its items with one space. A count is a whole number. A field is empty when the skill
  stopped before it knew the value.
- **The fields of each skill:**
  - `to-spec`: `spec` is the path of the spec file that the skill wrote, and empty when it wrote
    none.
  - `to-tickets`: `spec` is the path of the spec file, and empty when the skill broke a plan or
    a discussion with no spec file. `tickets` lists the path of each ticket file that the skill
    wrote, in the order of the numbers, and is empty when it wrote none.
  - `implement-spec`: `spec` is the path of the spec file. `branch` is the integration branch.
    `tickets-done` lists the tickets with the state `done`. `tickets-open` lists the tickets
    with no terminal state. A `wontfix` ticket is in neither list. `review` is `done` when
    `code-review` ran in this start, and `skipped` with `--no-review`. With no `--no-review`,
    it is empty when the skill stopped before its review step. The outcome is `done` only when `tickets-open` is empty.
  - `code-review`: `fixed-point` is the fixed point of the review, as the caller or the user
    gave it. `spec` is the path of the spec file that the Spec axis used, or `none`.
    `standards-violations` is the count of the hard violations of the Standards axis,
    `standards-judgements` the count of the judgement calls of the Standards axis, and
    `spec-findings` the count of the findings of the Spec axis: `0` with no spec. The outcome
    is `done` when the review ran, also with findings. The text before the result block is the
    review report: its two headings `## Standards` and `## Spec`, and its one-line summary.
- **A caller with a schema uses the same names.** The schema of a result stays with the caller.
  The harness fixes the names, the meaning and the value sets. A caller carries the review report
  of `code-review` in a field with the name `report`.

For example, the end of the last message of `implement-spec` with `--no-review`:

```text
result: implement-spec
outcome: done
reason:
spec: projects/orders/.scratch/refunds/spec.md
branch: refunds
tickets-done: projects/orders/.scratch/refunds/issues/01-schema.md projects/orders/.scratch/refunds/issues/02-endpoint.md
tickets-open:
review: skipped
```

## The two facts for a caller

1. **The session starts at the root of the copy, with the project settings loaded.** The working
   directory of the session is the root of the copy. The project settings connect the standards
   gate (`.claude/settings.json`) and make the skills of the catalog callable (`.claude/skills/`).
   The agent tool reads the settings file and its hooks from the working directory only: a
   session that starts in another folder runs with no gate. A session with no project settings
   has no gate and no callable skill. With an SDK of the agent tool, select the setting source
   `project`.
2. **A caller starts a skill with its name and its arguments in the prompt.** The prompt starts
   with `/<skill>`, then the arguments of the table in their order. The skill gets the text after
   its name as its arguments. For example:

   ```text
   /implement-spec projects/orders/.scratch/refunds/spec.md --no-review --on-current-branch
   ```

## When the Harness version goes up

- **Each change of a part of the closed list raises the Harness version:** a name, a place, an
  argument, a field, a value set, an exit status, and an addition that a caller is to rely on. A
  correction of wording does not. A change outside the closed list does not, for example a rule,
  a guideline or a route of the gate.
- **A raise of the contract version raises the Harness version in the same change.**
- **The callable skills of a Harness version accept the spec folders and the tickets of the
  Harness version before it.** The work of an open spec folder thus continues after an update of
  the copy to the next Harness version. An open spec folder is a spec folder with a ticket that
  has no terminal state (`docs/agents/issue-tracker.md`). The rule covers one raise only: the
  Harness version before, and no older version.
- **A raise that changes the place or the form of the tracker files keeps a reader of the old
  form in each callable skill that reads them.** The tracker files are a part of the closed list.
- **When a raise cannot keep the rule,** its value in the table of the Harness versions is `no`,
  and the release notes of its first release state `not accepted`. The owner of a copy then
  completes or cancels each open spec folder before the update to that version. When the raise
  keeps the rule, its value is `yes`.
- **The change that raises the Harness version** writes the next whole number into
  `HARNESS_VERSION`, changes the line of the pair in "The version of this tree", adds a row to
  the table of the Harness versions with the value of the column "Accepts the spec folders of the
  version before" and what changed, and changes each part of this document that changed. Then run
  the interface check. In the starter, that change is the first release of the new Harness version
  (`docs/releasing-the-starter.md`, "A raise of the Harness version").

## The interface check

```bash
bash scripts/check-interface.sh
bash scripts/test-check-interface.sh
```

`scripts/check-interface.sh` takes the root of a tree as an optional argument. It exits 0 with no
finding, 1 with a finding, and 2 on a usage error. It gives a finding when:

- `HARNESS_VERSION` is missing, or has another form than the form of "The version file";
- this document has no line of the pair, has it more than one time, or states a pair that
  differs from `HARNESS_VERSION` or from `MS_KIT_CONTRACT_VERSION` of the harness core;
- a skill of the table of the callable skills is not in the catalog, has no "Arguments" section,
  has no "Result" section, or has a "Result" section that does not name a common field or a
  field of its row;
- a skill has a "Result" section and is not in the table;
- this document has no table of the Harness versions, or the table has no column "Accepts the
  spec folders of the version before", has a row with a Harness version that is not a positive
  whole number, or has a value of that column outside the value set.

The check reads the two tables and the common fields from this document, and the contract
version from the harness core. It holds no copy of a table, of a field name or of a version: of
the column of the spec folders, it holds only the value set. The reader of the table of the
Harness versions is `scripts/lib/harness-versions.sh`: each check that reads the table sources
it. Its test, `scripts/test-check-interface.sh`, builds small trees and asserts the exit status
and the finding for each. The CI runs both, in each job.
