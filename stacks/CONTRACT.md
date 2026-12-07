# The Stack contract

Contract version: **1**. The harness core holds the version in one place:
`MS_KIT_CONTRACT_VERSION` in `kit/scripts/lib/service-env.sh`.

A **Stack** is one kind of service that the harness can build, test and check, for example one
language with one build tool. Each Stack is one self-contained folder, `stacks/<stack>/`. The
Stack supplies its operations as scripts, and a small manifest. A service names its one Stack
with the key `STACK` in its `service.env`. The neutral entry points in `kit/scripts/` read
`STACK` and call the operation of that Stack. The workflow, the skills and the tests of the
neutral parts call only the entry points, never a script in a Stack folder.

This document states the contract for the author of a Stack and for the author of an entry
point.

## The Stack folder

```
stacks/<stack>/
  manifest.env        the manifest: only what a script cannot say
  scripts/<op>.sh     one executable script for each operation of the Stack
  scripts/lib/        optional: the helpers that the scripts of the Stack share
  sample/repo/        the sample repository (see "The sample repository")
  sample/service.env  the service.env of the sample repository
  sample/conformance.env  the values of the sample that the conformance test cannot know
  tests/test-*.sh     optional: the tests of the Stack, through the entry points
```

- **The folder name is the Stack name:** lowercase letters, digits and hyphens.
- **The folder is self-contained.** No file outside the folder names the Stack, except the
  `STACK` value of a service. A Stack never points into the folder of another Stack. A Stack
  can call the helpers of the kit (`MS_KIT_LIB_DIR`).
- **Each file in `stacks/` that is not a folder is not a Stack.** This document is one of them.

## The operations

| Operation | Mandatory | Entry point |
|---|---|---|
| `detect` | yes | the script of the `new-project` skill |
| `build` | yes | `kit/scripts/build.sh` |
| `test` | yes | `kit/scripts/test.sh` |
| `check` | yes | `kit/scripts/check.sh` |
| `version` | yes | `kit/scripts/set-version.sh` |
| `start`, `stop` | no: a Stack supplies both or neither | `kit/scripts/run-local.sh` (`stop` through `--stop`) |

The script of an operation is `scripts/<operation>.sh` in the Stack folder. It must be
executable.

### `build`

`build` makes all that `check`, `test` and `start` need: `check` never builds, and `test`
and `start` can rely on the build output.

```bash
kit/scripts/build.sh [--project <name>] [--repo <path>]
```

- **Arguments:** none. The entry point stops with exit `2` on an argument.
- **Output:** the Stack chooses the lines before the last one. They name the tools that the build
  used, and on a failure the reason (for example the compile errors). The last line is the
  result line (see "The result line"): `build: passed`, `build: failed: <reason>` or
  `build: could not run: <reason>`.
- **Exit status:** `0` built; `1` the build failed; `3` could not run (a missing tool, a tool
  that does not meet its pin, no build file in the repository).

### `test`

`test` runs the full test suite of the service, or the selected tests.

```bash
kit/scripts/test.sh [--project <name>] [--repo <path>] [--] [<selector>...]
```

- **Arguments:** zero or more selectors. With no selector, the full suite runs: each kind of
  test that the build of the service runs. With selectors, only the selected tests run. The entry
  point gives each argument to the Stack, in order; put a selector that starts with `-` after
  `--`.
- **Selectors:** the form of a selector belongs to the Stack. The header of `scripts/test.sh` of
  the Stack states it. A selector of the wrong form is a usage error, exit `2`.
- **Output:** the Stack chooses the lines before the last one. They name the tools, give a line
  for each test class or file, and name each failed test. The last line is the **total line**,
  in this fixed form for each Stack:

  ```
  test: <passed|failed>: tests <n>, failures <n>, errors <n>, skipped <n>
  ```

  `tests` counts each test that the run found, the skipped tests too. `failures` counts the
  tests whose assertion failed, `errors` the tests that stopped on an unexpected error, and
  `skipped` the tests that did not run (for example a disabled test, or a test that needs Docker
  on a machine with no Docker). The total line is the result line of `test`: the helper
  `stack_test_result` of the kit prints it. When the tests could not run (exit `2` or `3`), the
  last line is the usual result line, `test: usage error: <reason>` or
  `test: could not run: <reason>`, and there is no total line.
- **Exit status:** `0` the tests passed: one test or more ran, and no test failed or erred;
  `1` a test failed or erred, the run failed (for example a compile error), or **zero tests
  ran**: a selector with no match, and a run where each test was skipped, are failures, not
  passes; `2` a selector of the wrong form;
  `3` could not run (a missing tool, a tool that does not meet its pin, no build file in the
  repository).

## The result line

The last line of the output of a Stack script is its result line: `<operation>: passed`,
`<operation>: failed[: <reason>]`, `<operation>: usage error: <reason>` or
`<operation>: could not run: <reason>`. The helper `stack_result` of the kit prints it and exits
with the status (see "The helpers of the kit"). The result line of `test` after a run is its
total line (see "`test`").

## The exit statuses

Each operation and each entry point uses the same four exit statuses:

| Status | Meaning |
|---|---|
| `0` | Pass. |
| `1` | A violation or a failure. |
| `2` | A usage error: a wrong argument, or a wrong `service.env`. |
| `3` | Could not run: a missing tool, a tool of the wrong version, a missing precondition, a broken Stack. The output gives the reason. |

"Could not run" is never a pass. When a Stack script exits with another status, the entry point
exits `3` and names the status.

## The manifest

`manifest.env` has one `KEY=value` per line, in the line format of `service.env`
(`kit/scripts/README.md`, section "`service.env`"). The kit parses it and never sources it.
It has four keys, and each key is mandatory:

| Key | Value |
|---|---|
| `CONTRACT_VERSION` | The contract version that the Stack fulfils. It must be the version of the harness core. |
| `OPTIONAL_OPERATIONS` | Empty, or `start stop`: the optional operations that the Stack supplies. |
| `SERVICE_ENV_KEYS` | The `service.env` keys that belong to this Stack, separated by spaces. A key has the characters `A-Z`, `0-9` and `_`. A common key is not a Stack key. |
| `TOOLCHAIN` | The tools that the operations need, as `tool:version` entries separated by spaces. Empty when the operations need no tool. See "The toolchain". |

An entry point exits `3` when the manifest is missing, has a line that is not `KEY=value`, has
an unknown or a missing key, has a value of the wrong form, or states another contract version.

## The toolchain

`TOOLCHAIN` lists each tool that an operation of the Stack needs, with its pin, the version
that the Stack supports. The tools of the harness core (bash, git, the BSD or the GNU tools) are
not in the list.

- **A tool version meets the pin** when it is the pin, or when it starts with the pin and a
  dot. The pin `21` is met by `21` and `21.0.10`, and not by `210` or `17.0.1`. The pin
  `3.9` is met by `3.9.15`.
- **A missing tool, and a tool that does not meet its pin, are "could not run":** exit `3`,
  with the reason in the result line. The operation never runs with another version.
- **The list is complete.** The Linux job of the CI runs in a container that holds only the
  tools of the harness core and the tools of `TOOLCHAIN` (see "Tests"). An operation that
  needs a tool outside the list fails there.
- **Where a Stack finds a tool** is its own decision. The order of the lookup is the same on
  Linux and macOS; a system can only add a last step. The header of the Stack scripts states
  the order.

## The helpers of the kit

A Stack script can source `$MS_KIT_LIB_DIR/stack.sh`:

| Helper | What it does |
|---|---|
| `stack_pin <tool>` | Prints the pin of the tool in `TOOLCHAIN`; returns 1 when `TOOLCHAIN` has no entry for it |
| `stack_meets_pin <version> <pin>` | True when the version meets the pin |
| `stack_result <operation> <status> [<reason>]` | Prints the result line and exits with the status |
| `stack_test_result <tool status> <tests> <failures> <errors> <skipped>` | Prints the total line of `test` and exits: `0` when the test tool exited `0`, one test or more ran (`tests` minus `skipped`), and no test failed or erred; else `1`. A count that is not a number is exit `3` |

## `STACK` and the keys of `service.env`

- **The key set is closed.** A key is common only when a part of the harness core reads it. The
  common keys are `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH`. Each other key is a key of a
  Stack, and its manifest lists it in `SERVICE_ENV_KEYS`.
- **`STACK` is mandatory.** Its value is the name of a Stack folder.
- **A kit script stops with exit `2`** when `STACK` is missing or names no Stack folder (the
  message lists the Stack folders that exist), on an unknown key, and on a key of another Stack
  (the message names that Stack).

## How an entry point calls an operation

An entry point sources `kit/scripts/lib/entry.sh`, the shared helper of the entry points. The
call has these steps:

1. `entry_parse` takes `--project <name>`, `--repo <path>` and `-h`/`--help`. Each other
   argument goes to the operation, in order. Without `--project`, the project is the one
   whose folder holds the working directory.
2. `entry_run <operation>` loads the `service.env` of the project through the one parser,
   `kit/scripts/lib/service-env.sh`. The parser reads `STACK`, loads the manifest of that
   Stack, compares the contract version, and checks each key.
3. The source repository is `--repo`, else `SOURCE_REPO`. When it does not exist, the entry
   point exits `2`.
4. The entry point runs `stacks/<stack>/scripts/<operation>.sh` in the source repository,
   with the arguments of step 1. When the Stack has no executable script for the operation,
   the entry point exits `3`.
5. The exit status of the script reaches the caller unchanged (see "The exit statuses").

The script gets its context in the environment:

| Variable | Value |
|---|---|
| `MS_KIT_REPO` | The source repository, an absolute path: `--repo`, else `SOURCE_REPO` |
| `MS_KIT_PROJECT`, `MS_KIT_PROJECT_DIR` | The project name and its folder |
| `MS_KIT_STACK`, `MS_KIT_STACK_DIR` | The Stack name and its folder |
| `MS_KIT_LIB_DIR` | `kit/scripts/lib`, the helpers of the kit (see "The helpers of the kit") |
| `MS_KIT_TOOLCHAIN` | `TOOLCHAIN` of the manifest |
| `MS_KIT_SVC_<KEY>` | The value of each common key and each Stack key of `service.env`, empty when the file does not set it. A relative `SOURCE_REPO` is resolved against the project folder |

## The sample repository

Each Stack supplies a sample repository in `sample/repo/`: a small service in the shape that the
Stack requires, with at least one test. The conformance test runs each operation of the Stack
against a copy of it, so the sample must pass each operation: it builds, and its tests pass.

- **Keep it small.** It holds only what an operation needs to prove itself. It has no `.git`
  folder and no build output: the conformance test makes the git history.
- **`sample/service.env`** is the `service.env` of the sample repository. It has a value for each
  Stack key that the operations read. The conformance test keeps its Stack keys and writes the
  common keys `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH` for its copy.
- **`sample/conformance.env`** holds the values of the sample that the conformance test cannot
  know, one `KEY=value` per line in the line format of `service.env`. It is parsed and never
  sourced:

  | Key | Value |
  |---|---|
  | `TEST_SELECTOR` | One test selector, in the form of the Stack, that selects at least one test of the sample |

## Tests

No test calls a script in a Stack folder directly. Each test runs a neutral entry point and
asserts its exit status and its output.

- **The conformance test,** `stacks/test-conformance.sh`, finds each Stack by its folder and
  names no Stack. For each Stack it checks the manifest: the four keys and no other, the optional
  operations match the scripts that exist, and `CONTRACT_VERSION` is the version of the core.
  It then copies the sample repository into a temp folder, commits it, pushes it to a bare
  origin, and writes a project folder for it. Through the entry points it asserts: `build.sh`
  exits `0` and ends with `build: passed`; `test.sh` exits `0` and its total line shows one
  test or more; `test.sh` with `TEST_SELECTOR` of the sample exits `0` and its total line shows
  one test or more. A Stack is complete when the conformance test passes.
- **The dispatch test,** `kit/scripts/test-dispatch.sh`, writes stub Stacks in a temp folder and
  tests the dispatch through `build.sh` and `test.sh`: the exit statuses, the `STACK` errors,
  the key errors, the manifest errors, the selectors that reach the Stack, and the context and
  the helpers that a Stack script gets (the total line of `stack_test_result` among them). It needs no JDK,
  and it names no real Stack. `MS_KIT_STACKS_DIR` moves the Stack folder for the kit tests only,
  as `MS_KIT_PROJECTS_DIR` moves the projects folder. It is not a user setting.
- **The tests of a Stack,** `stacks/<stack>/tests/test-*.sh`, test what the conformance test
  cannot know, for example the lookup of a tool. They too run only the entry points.

The CI runs each of them in two jobs, on each push and each pull request: a macOS job with bash
3.2 and the BSD tools, and a Linux job with the GNU tools. The Linux job runs in a container that
holds only the tools of the harness core and the tools of `TOOLCHAIN`. Run the tests from the
root of the harness:

```bash
bash kit/scripts/test-dispatch.sh
bash stacks/test-conformance.sh
for test in stacks/*/tests/test-*.sh; do bash "$test"; done
```
