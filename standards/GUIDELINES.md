# Coding standards — routing table

Status: not approved. The split of the rules into the common tree and the Stack folders
(2026-12-08) waits for the approval of the starter owner; the approval of 2026-10-10 covered the
rules before the split. In a copy, the copy's owner reviews the rules and sets this line
(`docs/customizing.md`, "Approve your standards"). This line is the status of the rules of the
common tree and of each Stack.

This file is the entry point of the coding standards for every service in this workspace. It
does not hold rules. It tells you which guideline files a task needs, so that you read only what
the task triggers.

- **Two layers.** The common tree, `standards/guidelines/`, holds the rules for every service.
  Each Stack holds its own rules in `stacks/<stack>/guidelines/`, with its own routing table,
  `stacks/<stack>/GUIDELINES.md`. The Stack of a service is the value of `STACK` in
  `projects/<name>/service.env`. Each rule lives in exactly one file, and its rule ID is unique
  across both layers.
- **Paths.** A guideline path in the table below starts at `standards/`: `guidelines/rest-api.md`
  is the file `standards/guidelines/rest-api.md`. A path in the table of a Stack starts at its
  Stack folder.
- **Read in place.** Do not copy a guideline into a service repository (`kit/WORKFLOW.md`,
  invariant 2).
- **The gate.** `gate-routes.txt` lists the common routes that the standards gate enforces
  from the edited path. Each Stack adds its own routes in `stacks/<stack>/gate-routes.txt`.
  The tables also route on the kind of change. The gate cannot see the kind of change, so you
  apply those rows yourself.

## How to read a rule

Each rule has an ID (for example `CORE-4`) and one check tag. No tag names a tool:

| Tag | Who checks the rule |
|---|---|
| `stack-check` | The check of the Stack of the service (`kit/scripts/check.sh`). The routing table of the Stack names its tools. |
| `commit-check` | The commit check of the harness core, over the commits since the default branch (`kit/scripts/check.sh`) |
| `review` | You, and the reviewer. A tool cannot decide it. |

A rule of the common tree has the tag `commit-check` or `review`. A rule of a Stack has the tag
`stack-check` or `review`. A rule with a check tag still applies when the check is not run. Run
`check.sh` before you ask for a review, and fix every finding. Cite rule IDs in review comments.

## Task start check

1. Read `guidelines/core-principles.md`. Every task starts there.
2. Write down the goal of the task and what you do not know yet. Ask when an unknown changes the
   design.
3. Find every row of the table below that the task triggers. Then read the routing table of the
   Stack of the service, `stacks/<stack>/GUIDELINES.md`, and find its rows too. Read each file
   that a row names. A row triggers on the file you edit **or** on the kind of change you make.
4. Define how you will prove the change works: a test, a check, or a run.
5. Change only the files and the lines that the task needs.
6. Before you commit, run `check.sh`, then review every file you touched against the
   `review` rules of the guidelines you read.

## When → Read

| When | Read |
|---|---|
| Any task | `guidelines/core-principles.md` |
| Writing, moving or deleting a test | `guidelines/testing-strategy.md`, then `guidelines/unit-testing.md` for a unit test |
| Adding or changing an HTTP endpoint, a request or response type, or a status code | `guidelines/rest-api.md` — review entry point: its "Review checklist" section |
| Throwing, catching or mapping an exception; adding a log line; calling another service | `guidelines/error-handling-and-logging.md` |
| Writing SQL, a schema migration, a persistent entity or a repository query | `guidelines/database-and-migrations.md` |

The routing table of the Stack (step 3 of the task start check) adds the rows of the Stack: more
files for the kinds of change above, and the kinds of change that only the Stack knows, such as
the files of its language. When a row names a file, read the whole file.
A guideline that refers to another guideline does not replace the other file.

## Changing the standards

- A rule goes into the common tree only when it holds for every service. A rule whose text names
  a tool, a language or a framework of a Stack goes into that Stack, or gets a neutral text that
  a reviewer can check as well as the first text. A rule with the tag `stack-check` lives in a
  Stack.
- A rule ID is unique across the common tree and every Stack. A new rule gets a new ID. A moved
  rule keeps its ID, so the numbers in a file can have gaps.
- A new guideline gets a row in the table of its layer: the table above for the common tree, the
  table of the Stack for a Stack. If its trigger is path-certain (extension, source root,
  migration folder), it also gets a row in `gate-routes.txt`, or in the route file of the Stack
  when only that Stack needs it (`docs/adr/0003-gate-path-certain-rules-only.md`).
- A rule with the tag `stack-check` or `commit-check` gets its check in the same change. A rule
  that has no check yet is tagged `review` until it has one. The values of the commit check live
  in `checks/`; run `kit/scripts/test-check.sh` after a change there. The values of the checks of
  a Stack (limits, patterns, the layer model) live in the `checks/` folder of the Stack; run the
  tests in `stacks/<stack>/tests/` after a change there.
- A service that must deviate from a rule records the deviation as an ADR in
  `projects/<name>/docs/adr/`, with the rule ID.
- Run `bash standards/check-routes.sh` after every change in `standards/` or in the guidelines,
  the routing table or the route file of a Stack. It fails when a route row or a table row names a
  file that does not exist, when a guideline file has no row, when a route of a Stack names
  another Stack, when a rule ID occurs twice, or when a rule has no check tag of its layer.
