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
  README.md           what the Stack is: the service shape that it requires, its keys of
                      service.env, its toolchain and its lookup, its build output and when it
                      is stale, and where each of its operations differs; the neutral
                      documents point here; mandatory
  scripts/<op>.sh     one executable script for each operation of the Stack
  scripts/lib/        optional: the helpers that the scripts of the Stack share
  checks/             optional: the check tools of the Stack and their values (see "check");
                      the build output of the check tools stays here, and git ignores it
  sample/repo/        the sample repository (see "The sample repository")
  sample/service.env  the service.env of the sample repository, and the example service.env of
                      the Stack: the example project of the kit holds none
  sample/conformance.env  the values of the sample that the conformance test cannot know
  sample/violation/   the seeded violation: files that the conformance test copies over a copy
                      of the sample repository
  CODEBASE-NOTES.md   the codebase map notes: what to inspect in the source repository for the
                      CODEBASE.md of a service, and the examples for the steps of the neutral
                      procedure ../kit/regenerating-codebase.md; mandatory
  gate-routes.txt     the routes of the Stack for the standards gate, in the format of
                      ../standards/gate-routes.txt (its header); mandatory, also with no row
  GUIDELINES.md       optional: the routing table of the rules of the Stack ("When -> Read");
                      mandatory when the Stack has guidelines
  guidelines/*.md     optional: the rules of the Stack, each rule with an ID that is unique in
                      the copy and the tag stack-check or review (../standards/GUIDELINES.md)
  tests/test-*.sh     optional: the tests of the Stack, through the entry points
```

- **The folder name is the Stack name:** lowercase letters, digits and hyphens.
- **The folder is self-contained.** No file outside the folder names the Stack, except the
  `STACK` value of a service. A Stack never points into the folder of another Stack. A Stack
  can call the helpers of the kit (`MS_KIT_LIB_DIR`), and can point to a guideline of the common
  tree. `scripts/check-stacks.sh` checks this rule on each file that git tracks; the decision
  records (`docs/adr/`, `projects/<name>/docs/adr/`) and the tracker folders (`.scratch/`,
  `projects/<name>/.scratch/`) are exempt, because they record the past (see "Tests").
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

### `detect`

`detect` tells if a repository is a service of the Stack, and gives the `service.env` values of the
Stack for it. The script of the `new-project` skill calls it to select the Stack of a new service
(see "How a Stack is selected").

```bash
.agents/skills/new-project/scripts/new-project.sh [--dry-run] [--name <project>] [--stack <stack>] <repository path>
```

- **Input:** one argument, the path of the repository, as an absolute path: the top folder of a
  git repository, or a folder below it (one service of a repository that holds more than one).
  `detect` reads that folder as the repository, and gives the same answer as for a repository
  with the same files at its top folder. There is no project yet, so the context has no project,
  no `MS_KIT_REPO` and no `MS_KIT_SVC_` variable: only `MS_KIT_STACK`, `MS_KIT_STACK_DIR`,
  `MS_KIT_LIB_DIR` and `MS_KIT_TOOLCHAIN` (see "How an entry point calls an operation").
- **`detect` writes no file,** in the repository or elsewhere. It reads the repository content
  only.
- **Exit `0`: the repository is a service of this Stack.** The output has two kinds of lines, and
  no other line:
  - **one value line for each key of `SERVICE_ENV_KEYS`** of the manifest, in the line format of
    `service.env`: `KEY=value`, with an empty value when `detect` does not find the value. A
    common key is not a value line: `new-project` finds the common values itself;
  - **one finding line for each finding of the fit check:** `finding: <text>`. A finding says, in
    one line, where the repository does not fit the shape that the Stack requires, and what the
    gap stops (for example an operation that cannot run, or a value that is empty).

  There is no result line on exit `0`, as for the act `read` of `version`.
- **Exit `1`: the repository is not a service of this Stack.** The last line is the result line
  `detect: failed: <reason>`: the reason says what the Stack did not find.
- **Exit `2`:** a wrong argument. **Exit `3`:** could not run.
- **A Stack answers only for itself.** Its `detect` does not know the other Stacks, and accepts
  each repository that is a service of its own shape. A repository of the right kind that does not
  fit the shape is accepted, with findings.
- **`detect` needs no tool of `TOOLCHAIN`.** It reads the repository with the tools of the
  harness core only (see "The toolchain"). Reason: `new-project` runs the `detect` of each
  Stack. A `detect` that needs a missing tool cannot answer, and the selection then stops for a
  person who uses only another Stack.

`new-project` writes `service.env` from the common values that it finds itself (`SOURCE_REPO`, the
path of the repository; `DEFAULT_BRANCH`, from `origin/HEAD` of the git repository that holds it),
the `STACK` value, and the value lines of `detect`, in their order. It records each finding in
"Known limits" of the project `AGENTS.md`. It checks the output against this contract: a `detect`
that exits `0` with a missing value line, a second value line for a key, a key that is not in
`SERVICE_ENV_KEYS`, or any other line, cannot answer (see "How a Stack is selected").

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
  that does not meet its pin, no build file or no lock file that the Stack requires in the
  repository).

### `test`

`test` runs the full test suite of the service, or the selected tests.

```bash
kit/scripts/test.sh [--project <name>] [--repo <path>] [--] [<selector>...]
```

- **Arguments:** zero or more selectors. With no selector, the full suite runs: each test that
  the service states as its suite, through its build or through the configuration of its test
  tool. With selectors, only the selected tests run. The entry point gives each argument to the
  Stack, in order; put a selector that starts with `-` after `--`.
- **Selectors:** the form of a selector belongs to the Stack. The header of `scripts/test.sh` of
  the Stack states it. A selector of the wrong form is a usage error, exit `2`. A selector that
  the test tool can read as an option or as a file of arguments is of the wrong form: no option
  of the caller reaches the test tool. A `--` does not stop each test tool from reading options,
  so the Stack refuses these forms itself, and the header of `scripts/test.sh` names them.
- **The build output.** `test` builds what it needs, or it requires the build output of
  `build`. With the second choice, no build output and stale build output are "could not run":
  exit `3`, and the result line names `build.sh`. The README of the Stack states the choice.
- **The configuration of the test tool in the repository stays in effect.** It belongs to the
  service, for example the folders of its tests. This differs from `check`, which ignores the
  configuration of the repository (see "`check`").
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
  repository, or, for a Stack that requires the build output, no build output or stale build
  output).

### `check`

`check` tells if the service meets the mechanical rules: the rules that a tool checks.

```bash
kit/scripts/check.sh [--project <name>] [--repo <path>]
```

- **Precondition:** `build` ran, and its build output is not stale. `check` never builds. With no
  build output, or with stale build output, the Stack check runs none of its checks: it exits
  `3`, and its result line names `build.sh`. What the build output is, and when it is stale,
  belongs to the Stack. The check tools of a Stack are build output too: `build` makes them.
  The commit check does not need the build output, and runs.
- **Arguments:** none. The entry point stops with exit `2` on an argument.
- **Two checks.** `check.sh` runs the commit check of the harness core first, then the `check`
  script of the Stack. It runs both, also when the first one finds a violation or cannot run,
  and then reports.
  - **The commit check** (CORE-11 to CORE-14): CORE-11 to CORE-13 on each commit of
    `origin/<DEFAULT_BRANCH>..HEAD`, and CORE-14 on each file that the branch changes, the
    working tree included. Its values are in `standards/checks/commit-check.conf`.
  - **The check of the Stack:** the checks of the rules of the Stack, with their values in the
    Stack folder. A check that reads the changed files lists them with the helpers of the kit
    (`changes_files`, `changes_old_files`, see "The helpers of the kit"). The Stack holds no git
    logic of its own.
- **The values of the Stack only.** The check of the Stack runs its tools with the values in the
  Stack folder (harness ADR-0005). A configuration of a check tool in the repository of the
  service, and a suppression comment in a source file, have no effect. A service that must
  deviate from a rule records an ADR with the rule ID (`standards/GUIDELINES.md`).
- **The finding line.** Each finding is one line that starts with the rule ID of the guideline
  that it breaks, then two spaces, then the place and the reason. A check of a Stack that has
  no rule (an opt-in check of a service) starts its lines with a fixed upper-case name instead,
  and the Stack documents it:

  ```
  JAVA-1  src/main/java/com/example/orders/service/OrderService.java:14: Line is longer than 120 characters (found 144).
  CORE-11  fdd107f "Added a property file": not <type>(<scope>): <subject>, type one of feat|fix|...
  ```

  The Stack maps each finding of its tools to one rule ID, or to the fixed name of an opt-in
  check. A finding that the Stack cannot map is never dropped and never a pass: the check could
  not run.

- **Output:** the Stack chooses its lines before the last one, for example one section for each
  of its checks. The last line of the Stack script is its result line (see "The result line").
  The last line of `check.sh` is the result line of the two checks together:

  ```
  check: passed
  check: failed: violations: <checks>[; could not run: <checks>]
  check: could not run: <checks>
  ```

- **Exit status of the Stack script:** `0` no violation; `1` a violation; `2` an argument;
  `3` the precondition does not hold, or no violation and a check could not run (a missing
  tool, a tool that stopped abnormally, a finding with no rule ID).
- **Exit status of `check.sh`:** `1` when either check found a violation, also when the other
  one could not run; else `3` when either check could not run; else `0`. A Stack script that
  exits `2`, or exits with a status outside the contract, could not run. `check.sh` itself
  exits `2` on a usage error and on a `service.env` error (`DEFAULT_BRANCH` is mandatory for
  it).

### `version`

`version` reads, sets or bumps the version of the service.

```bash
kit/scripts/set-version.sh [--project <name>] [--repo <path>]                      # read
kit/scripts/set-version.sh [--project <name>] [--repo <path>] <X.Y.Z>              # set
kit/scripts/set-version.sh [--project <name>] [--repo <path>] bump [patch|minor|major]
```

- **The neutral part.** `set-version.sh` holds the three forms, the strict `MAJOR.MINOR.PATCH`
  rule and the bump arithmetic: `bump` adds one to the patch (the default), the minor or the
  major segment, and sets each segment after it to `0`. It checks the form of the arguments
  before it reads `service.env`. A target that is not strict `MAJOR.MINOR.PATCH`, an unknown
  segment, and an extra argument are usage errors, exit `2`, and the Stack never runs.
- **The two acts of the Stack.** The Stack supplies one script, `scripts/version.sh`, with two
  acts. The entry point gives the act as the first argument:
  - `version.sh read` prints the current version, as the files of the service hold it. On a
    success the output is exactly one line, the version, and nothing else: it is the value,
    not a result line: also no line that names the tools. A Stack that names its tools in the
    output of each script prints those lines in `read` only on a failure, before the result
    line. When the Stack cannot read the version, the last line is the result line
    `version: could not run: <reason>`, exit `3`.
  - `version.sh set <version>` sets the version in each file that holds it, and then checks its
    own edit (the self-check): no version field of the service holds the old version, and a
    read gives the new one. A text search for the old version is not sufficient in each file: a
    lock file can hold a dependency with the same version as the service.
    The Stack lists the changed files, or says that each file already holds the version. The
    last line is the result line. The entry point calls `set` also when the target is the
    current version: a file can drift from the others, and `set` corrects it. When a file
    cannot take the version, `set` changes no file and exits `3`. `set` edits the version
    files only: it needs no network, and it does not change the build output. After a `set`,
    the build output can be stale, and `test` and `check` then say so.

  The strict form is not the business of the Stack: the entry point gives `set` a strict
  version only. A Stack can still refuse a version that its own files cannot take, with exit
  `2`.
- **The flow.** The entry point runs `read`. A current version that is not strict
  `MAJOR.MINOR.PATCH` is could not run, exit `3`: the entry point refuses to guess. With no
  argument, it prints `current version: <X.Y.Z>` and its usage, and exits `0`. Else it
  computes the target, prints the current and the target version, runs `set`, and then
  `read` a second time. When the second read does not give the target, the last line is
  `version: failed: a second read gives '<version>', not the target '<X.Y.Z>'`, exit `1`.
- **Output:** the Stack chooses the lines of `set` before the last one. The last line is the
  result line: `version: passed`, `version: failed: <reason>`,
  `version: usage error: <reason>` or `version: could not run: <reason>`.
- **Exit status of the Stack script:** `read`: `0` read; `2` a wrong argument, or a Stack key
  that the read needs has no value; `3` could not run (no build file, no version in it).
  `set`: `0` set, or each file already holds the version; `1` a write or the self-check failed;
  `2` a wrong argument, or a Stack key that the set needs has no value; `3` could not run, and
  no file changed.
- **Exit status of `set-version.sh`:** the status of the Stack script, and in addition: `2`
  for a wrong form of the arguments; `3` for a current version that is not strict, and for a
  `read` that exits `0` with an output that is not one line; `1` when the second read does
  not give the target. `version` edits files only: it never runs git, commits, tags or builds.

### `start` and `stop`

`start` starts the service locally in the background and returns when it answers. `stop` stops
it. The pair is optional: a Stack supplies both scripts or neither, and its manifest lists
`start stop` in `OPTIONAL_OPERATIONS` exactly when it supplies them.

```bash
kit/scripts/run-local.sh [--project <name>] [--repo <path>] [--timeout <seconds>] [--] [<argument>...]
kit/scripts/run-local.sh [--project <name>] [--repo <path>] --stop [--] [<argument>...]
```

- **The entry point.** `run-local.sh` takes `--stop` and `--timeout` itself, and gives each
  other argument to the Stack, in order. The arguments belong to the Stack: the header of
  `scripts/start.sh` states them. `--timeout` is the time limit of the wait for the probe, in
  whole seconds: 120 by default. The entry point gives it to the Stack in
  `MS_KIT_START_TIMEOUT`. A `--timeout` that is not a whole number of 1 or more, and
  `--timeout` with `--stop`, are usage errors.
- **A Stack with no pair.** When `OPTIONAL_OPERATIONS` of the manifest does not list the pair,
  `run-local.sh` exits `2`, and its last line says that the Stack has no `start`
  (`start: usage error: the Stack '<stack>' has no start: ...`), or no `stop` with `--stop`.
  A service of the Stack has no acceptance suite (`kit/WORKFLOW.md`, the close-out). Thus
  `new-project` writes no acceptance test folder for it, and the project `AGENTS.md` that it
  writes holds no row for the acceptance suites. `new-project` deletes no folder that exists.
- **`start`** builds when the build output is not current, starts the service in the
  background, waits for the health probe, prints the path of the log file, and returns. It does
  not hold the terminal: the service runs until `stop`. Two failure guards stay in each Stack:
  - **the port check, before the build:** when a process holds the port, `start` exits `3`
    before it builds;
  - **a failed start before the time limit:** when the service stops before it answers, or its
    log shows a failure, `start` exits `1` at once, and does not wait for the time limit.
- **The health probe** is one HTTP GET on `127.0.0.1` and the port of the service, repeated
  once a second until it answers or the time limit ends. When the service names a probe path,
  "answers" means status `200` on that path. When it names none, "answers" means any HTTP
  response on `/`. Where the probe path comes from belongs to the Stack (a key of its own in
  `service.env`).
- **One helper of the kit makes the wait,** `stack_start` (see "The helpers of the kit"), so
  each Stack with `start` has the same meaning of "started". It also gives the output lines of
  a success: `probe: <url> <200|any>` names the probe that answered and what it wanted, and
  `log: <file>` names the log file. A failure prints the reason and `log: <file>` too. On a
  failure, on the time limit and on an interrupt, the helper stops the service that it started.
- **`stop`** stops only the service that `start` started, and exits `0` when the port is free,
  also when the service did not run. It never stops another process that holds the port: then
  it exits `3`. The helper `stack_stop` signals the process group of the service, so the whole
  chain goes (for example the build tool and the program that it forked): `SIGTERM` first,
  `SIGKILL` after 20 seconds. `stop` takes the arguments of `start`, so the command of the start
  plus `--stop` stops the service.
- **The state of a started service** is in the run folder of the project,
  `projects/<name>/.run/`, which git ignores: the process group, the start time of its leader,
  the port, and the log file. It depends on no setting of the shell, so a `stop` from another
  shell finds the service. A process group whose leader has another start time is not the
  service.
- **No tool of one system.** The probe and the port check use the `/dev/tcp` of bash (a port is
  held when a process accepts a connection on `127.0.0.1` or `::1`), the process group comes
  from bash (`set -m`), and the start time from `ps`: no `lsof`, no `curl`, no `setsid`.
- **Output:** the Stack chooses the lines before the last one. The last line is the result line:
  `start: passed`, `start: failed: <reason>`, `start: could not run: <reason>`, and the same for
  `stop`.
- **Exit status of `start`:** `0` the probe answered; `1` the build or the start failed, or the
  probe did not answer within the time limit; `2` a wrong argument, or a Stack with no `start`;
  `3` another process holds the port, or a tool is missing.
- **Exit status of `stop`:** `0` the port is free; `1` the service does not stop; `2` a wrong
  argument, or a Stack with no `stop`; `3` another process holds the port.

## The result line

The last line of the output of a Stack script is its result line: `<operation>: passed`,
`<operation>: failed[: <reason>]`, `<operation>: usage error: <reason>` or
`<operation>: could not run: <reason>`. The helper `stack_result` of the kit prints it and exits
with the status (see "The helpers of the kit"). The result line of `test` after a run is its
total line (see "`test`"). The act `read` of `version` prints, on a success, only the version
and no result line (see "`version`"). `detect` prints, on exit `0`, only its value lines and its
finding lines (see "`detect`").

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
that the Stack supports. The tools of the harness core are not in the list: bash, git, the BSD
or the GNU tools, and `python3` for the standards gate (`README.md`, "Install the tools"). The
core fixes no version of `python3` (macOS has 3.9). A Stack script that needs a module of a
given Python version lists the interpreter in `TOOLCHAIN`; `detect` reads its files with the
text tools of the core (see "`detect`").

- **A tool version meets the pin** when it is the pin, or when it starts with the pin and a
  dot. The pin `21` is met by `21` and `21.0.10`, and not by `210` or `17.0.1`. The pin
  `3.9` is met by `3.9.15`.
- **A missing tool, and a tool that does not meet its pin, are "could not run":** exit `3`,
  with the reason in the result line. The operation never runs with another version.
- **No operation downloads a tool of `TOOLCHAIN`.** It finds the tool on the machine, or it
  could not run. An operation can download the packages of the service and of the check tools of
  the Stack, for example on the first build. When a tool downloads by default (for example an
  interpreter), the Stack script turns the download off.
- **The environment of the caller.** A variable of a tool can change what the tool does: it can
  move the build output, turn off the check of a lock file, or add options to the test tool. A
  Stack script can unset such a variable before it runs the tool. The README of the Stack names
  the variables that its scripts unset.
- **The list is complete.** The Linux job of the CI runs in a container that holds only the
  tools of the harness core and the tools of the `TOOLCHAIN` of each Stack (see "Tests"). An
  operation that needs a tool outside each list fails there. With more than one Stack, the
  container holds the union of the lists. Thus an operation that uses a tool of the list of
  another Stack still passes the CI: the CI proves each list against the union, not alone.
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
| `changes_files <filter>` | Prints the files that the branch changes since the default branch (the merge base of `origin/<DEFAULT_BRANCH>` and `HEAD`), in the working tree: one path for each line, relative to the source repository (`MS_KIT_REPO`). `<filter>` is the letters of `git diff --diff-filter` (`A` added, `M` modified, `R` renamed, the new path, ...). With `A`, the untracked files that git does not ignore count as added. For a source repository in a folder below the top folder of its git repository, the files of that folder only: a file that moves into the folder is added, and a file that moves out is deleted |
| `changes_old_files <filter>` | Prints `<status><tab><path>` for each file of the default branch that the working tree modifies (`M`), deletes (`D`) or renames (`R`): the path before the change, relative to the source repository, and only the files of a folder below the top folder, as for `changes_files` |
| `changes_commits`, `changes_base` | Print the commits `origin/<DEFAULT_BRANCH>..HEAD`, oldest first, and the merge base. The commits are those of the whole git repository, also for a folder below the top folder: a commit belongs to the repository |
| `stack_port_check <port>` | Returns 0 when no process accepts a connection on the local port; else 1, with the reason in `stack_port_reason` (the service that `start` started still runs, or another process holds the port) |
| `stack_start <port> <probe path> <failure pattern> <command...>` | Starts the command in the background (`stack_launch`) and waits for the health probe, at most `MS_KIT_START_TIMEOUT` seconds. Returns 0 when the probe answered, after the lines `probe: <url> <200\|any>` and `log: <file>`. Returns 1, with the reason in `stack_start_reason`, when the service stops before it answers, when a line of its log matches the failure pattern (an extended regular expression; empty for none), or at the time limit; it then stops the service |
| `stack_probe <port> [<path>]` | One HTTP GET on `127.0.0.1:<port>`: returns 0 for status 200 on the path, or with no path for any HTTP response on `/` |
| `stack_launch <port> <command...>` | Starts the command in the background, in a process group of its own, with its output in the log file (`stack_log`), records it for `stop`, and returns at once; sets `stack_launch_pid` |
| `stack_stop <port>` | Stops the service that `stack_launch` started for the project (its process group), then checks its port. Returns 0 when the port is free, also when the service did not run; 1 when the service does not stop; 3 when another process holds the port, which it never signals. The reason is in `stack_stop_reason` |

The `changes_` helpers are in `kit/scripts/lib/changes.sh`; `stack.sh` sources it, and the commit
check of the core uses it too. The helpers of `start` and `stop` are in
`kit/scripts/lib/service-run.sh`; `stack.sh` sources it. When the changes cannot be found (no git repository, no
`origin/<DEFAULT_BRANCH>`), a helper prints the reason as one line and returns `1`: the check
that needs it could not run.

## `STACK` and the keys of `service.env`

- **The key set is closed.** A key is common only when a part of the harness core reads it. The
  common keys are `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH`. Each other key is a key of a
  Stack, and its manifest lists it in `SERVICE_ENV_KEYS`.
- **`STACK` is mandatory.** Its value is the name of a Stack folder.
- **A kit script stops with exit `2`** when `STACK` is missing or names no Stack folder (the
  message lists the Stack folders that exist), on an unknown key, and on a key of another Stack
  (the message names that Stack).

## How a Stack is selected

`new-project` selects the Stack of a new service. It never guesses: there is no order of
preference among the Stacks, and no default Stack.

- **With `--stack <stack>`,** it asks only that Stack. The name must be a Stack folder, else
  `new-project` exits `2` and lists the Stack folders. When the Stack accepts, `new-project`
  uses it. When it does not, `new-project` stops before any write, exit `1`, with the reason.
- **With no `--stack`,** it runs the `detect` of each Stack folder. Each Stack answers for
  itself: it **accepts** (exit `0`, with an output of the contract), **refuses** (exit `1`), or
  **cannot answer**: a broken manifest, a manifest of another contract version, no executable
  `scripts/detect.sh`, another exit status, or an output that breaks the contract.
  - **Exactly one Stack accepts, and each other Stack refuses:** `new-project` uses that Stack.
  - **No Stack accepts:** it stops before any write, exit `1`, and prints the reason of each
    Stack.
  - **More than one Stack accepts:** it stops before any write, exit `1`, lists them, and asks
    for `--stack`.
  - **A Stack cannot answer:** the selection is not certain. It stops before any write, exit
    `1`, and prints the answer of each Stack. Repair the Stack, or name the Stack with
    `--stack`.
- **One repository, two services.** A repository with the shapes of two Stacks can be two
  services: run `new-project` once for each Stack, with `--stack` and `--name`. A project
  folder belongs to one repository and one Stack: `new-project` completes an existing project
  folder only when its `service.env` names both, and with no `--name` it takes the project whose
  `service.env` names both.

## How an entry point calls an operation

An entry point in `kit/scripts/` sources `kit/scripts/lib/entry.sh`, the shared helper of the
entry points. The call has these steps:

1. `entry_parse` takes `--project <name>`, `--repo <path>` and `-h`/`--help`. Each other
   argument goes to the operation, in order. Without `--project`, the project is the one
   whose folder holds the working directory.
2. `entry_run <operation>` reads the override of the source checkout, `HARNESS_SOURCE_REPO`: a
   value of the wrong form stops the entry point with exit `2`. Then it loads the `service.env`
   of the project through the one parser, `kit/scripts/lib/service-env.sh`. The parser reads
   `STACK`, loads the manifest of that Stack, compares the contract version, and checks each
   key.
3. The source repository is `--repo`, else the path of `HARNESS_SOURCE_REPO=<project>:<path>`
   when its project is the project of the call, else `SOURCE_REPO`. When there is none, or
   when it is not a folder, the entry point exits `2`. `kit/scripts/README.md`, "The source
   repository", states the override.
4. The entry point runs `stacks/<stack>/scripts/<operation>.sh` in the source repository,
   with the arguments of step 1. When the Stack has no executable script for the operation,
   the entry point exits `3`.
5. The exit status of the script reaches the caller unchanged (see "The exit statuses").

`entry_run` is `entry_prepare` (steps 2 and 3, and the context below), then `entry_exec` (step 4).
An entry point that does more than call one operation calls the two steps itself: `check.sh`
runs the commit check between them, and joins the two results (see "`check`").

The order of step 3 is a part of the entry points, not of a Stack. The override did not change
the contract version, which stays 1, and a Stack script sees no change: it gets the source
repository of the call in `MS_KIT_REPO`, as before. The script of `new-project` does not read
the override.

The script gets its context in the environment. The script of `new-project` calls `detect` with
the four variables of the Stack only (see "`detect`"):

| Variable | Value |
|---|---|
| `MS_KIT_REPO` | The source repository of the call, an absolute path, in the order of step 3 |
| `MS_KIT_PROJECT`, `MS_KIT_PROJECT_DIR` | The project name and its folder |
| `MS_KIT_STACK`, `MS_KIT_STACK_DIR` | The Stack name and its folder |
| `MS_KIT_LIB_DIR` | `kit/scripts/lib`, the helpers of the kit (see "The helpers of the kit") |
| `MS_KIT_TOOLCHAIN` | `TOOLCHAIN` of the manifest |
| `MS_KIT_START_TIMEOUT` | `run-local.sh` only: the time limit of the wait for the probe, in seconds (`--timeout`, else 120) |
| `MS_KIT_SVC_<KEY>` | The value of each common key and each Stack key of `service.env`, empty when the file does not set it. A relative `SOURCE_REPO` is resolved against the project folder. The override does not change `MS_KIT_SVC_SOURCE_REPO` |

## The sample repository

Each Stack supplies a sample repository in `sample/repo/`: a small service in the shape that the
Stack requires, with at least one test. The conformance test runs each operation of the Stack
against a copy of it, so the sample must pass each operation: it builds, and its tests pass.

- **Keep it small.** It holds only what an operation needs to prove itself. It has no `.git`
  folder and no build output: the conformance test makes the git history.
- **`sample/service.env`** is the `service.env` of the sample repository, and the example
  `service.env` of the Stack: the example project of the kit,
  `kit/examples/projects/sample-service/`, holds no `service.env`. It has a value for each Stack
  key that the operations read. The conformance test keeps its Stack keys and writes the
  common keys `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH` for its copy.
- **`sample/conformance.env`** holds the values of the sample that the conformance test cannot
  know, one `KEY=value` per line in the line format of `service.env`. It is parsed and never
  sourced:

  | Key | Value |
  |---|---|
  | `TEST_SELECTOR` | One test selector, in the form of the Stack, that selects at least one test of the sample |
  | `CHECK_RULE` | The rule ID that `check` reports for the seeded violation of `sample/violation/` |

- **`sample/violation/`** holds the seeded violation: files in the layout of the sample
  repository. The conformance test copies them over a second copy of the sample repository, runs
  `build.sh`, and expects `check.sh` to exit `1` with a line that starts with `CHECK_RULE`. The
  seeded files must build.

## Adding a Stack

A new Stack is one new folder. Do the steps in this order, from the root of the harness. The
second Stack of the starter followed them; its README is an example of a small Stack with no
`start`.

1. **Name the Stack.** Make the folder `stacks/<stack>/`. The name has lowercase letters, digits
   and hyphens. Choose a name that no file of the harness holds as a word: after the steps, only
   the folder and the `STACK` value of a service may hold it.
2. **Write `manifest.env`** with the four keys (see "The manifest"). `CONTRACT_VERSION` is the
   version at the top of this document. List `start stop` in `OPTIONAL_OPERATIONS` only when the
   Stack supplies both. List each key of `service.env` that the scripts read in
   `SERVICE_ENV_KEYS`, and each tool with its pin in `TOOLCHAIN`. Write `scripts/detect.sh` of
   step 3 in the same change, and make it executable: with a manifest and no executable
   `detect.sh`, the Stack cannot answer, and `new-project` with no `--stack` stops for each
   repository (see "How a Stack is selected"). Never commit a Stack folder with no executable
   `detect.sh`.
3. **Write the scripts** in `scripts/`: `detect.sh`, `build.sh`, `test.sh`, `check.sh` and
   `version.sh`, and `start.sh` with `stop.sh` for the optional pair. Make each one executable.
   Each script follows the section of its operation above: the arguments, the output, the last
   line and the exit statuses. Source `$MS_KIT_LIB_DIR/stack.sh` for the result line, the total
   line, the pins, the changed files and the wait for a started service (see "The helpers of the
   kit"). State the arguments and the steps of each script in its header. Write for bash 3.2,
   with the BSD tools and the GNU tools.
   - `detect.sh` needs no tool of `TOOLCHAIN`: it reads the repository with the text tools of
     the harness core (see "`detect`").
   - The other scripts find their tools as "The toolchain" says: they never download a tool of
     `TOOLCHAIN`, and the order of the lookup is the same on Linux and macOS.
   - Decide what the build output is and when it is stale, and if `test` builds or requires the
     build output (see "`test`").
4. **Write the rules.** Put the rules of the Stack in `guidelines/*.md`, each with a rule ID that
   no other file of the copy uses, and the tag `stack-check` or `review`. When the Stack has
   guidelines, write the routing table `GUIDELINES.md`. Write `gate-routes.txt` in each case, also
   with no row. A route names a guideline of this folder or of the common tree.
   - **How a pattern matches.** The gate matches a pattern against the absolute path of the
     edited file, and `*` matches `/` too (the header of `../standards/gate-routes.txt`). Thus a
     pattern of a file name only never matches: write `*/test_*.py`, not `test_*.py`.
   - **The check.** Put the check tools and their values in `checks/`. The build output of the
     check tools stays in the Stack folder, and git ignores it: `build` makes it, and `check`
     never does. The check uses the values of the Stack only (see "`check`").
   - **A rule with the tag `stack-check` gets its check in the same change**
     (`../docs/customizing.md`). When the work is done in slices, keep the rules and their check
     on one branch until the merge.
5. **Write `README.md` and `CODEBASE-NOTES.md`** (see "The Stack folder").
6. **Add the sample** (see "The sample repository"): `sample/repo/`, `sample/service.env`,
   `sample/conformance.env` and `sample/violation/`.
   - The seeded violation breaks only the rule of `CHECK_RULE`. The conformance test looks only
     for one line that starts with `CHECK_RULE`, so a second broken rule does not show. Run
     `check.sh` on the seeded violation one time, and read each finding line.
   - `TEST_SELECTOR` needs the `test` script, and `CHECK_RULE` needs the rules and the
     `check` script. When the work is done in slices, add each key with its operation. Until an
     operation exists, its blocks of the conformance test fail; the blocks of the manifest, the
     documents, `detect` and `run-local.sh` pass first.
7. **Add the tests of the Stack** in `tests/`, for what the conformance test cannot know (see
   "Tests"). Test the routes of the Stack through the standards gate, in a throwaway harness
   that holds the routes and the guidelines of the Stack. In the throwaway harness, also write a
   stub Stack with routes that match each path, and a service of the stub Stack: then the test
   also proves that no edit requires a guideline of another Stack. The test passes also when
   the Stack is the only Stack folder of the harness, and it names no other Stack.
8. **Give the CI the toolchain.** Each job of `.github/workflows/test.yml` must hold the tools of
   `TOOLCHAIN` of each Stack: the Linux job through the image of its container or through setup
   steps, and the macOS job through setup steps. Keep the versions in step with `TOOLCHAIN`. The
   workflow names tools, not the Stack. A setup step can download a tool; an operation never
   does.
9. **Run the checks and the tests.** `scripts/check-stacks.sh` reads only the files that git
   tracks. Thus first add the new folder to the index, else the check does not read the files of
   the folder:

   ```bash
   git add stacks/<stack>
   bash scripts/check-stacks.sh
   bash standards/check-routes.sh
   bash stacks/test-conformance.sh
   for test in stacks/<stack>/tests/test-*.sh; do bash "$test"; done
   ```

   Then run each test of "Tests": a new Stack must not make a test of a neutral part fail. The
   Stack is complete when the conformance test passes. A service names the Stack with
   `STACK=<stack>` in its `service.env`; `new-project` writes it.

**The changes outside the folder.** The CI (step 8) is the one change outside its folder that each
new Stack needs. Each other change outside the folder is a defect of the contract or of a neutral
part: this document, a neutral entry point, the skill `new-project`, a test of a neutral part.
Repair the neutral part with a test at its seam, keep it free of the name of the Stack, and record
the change with its reason. A change to a file of another Stack is also a change outside the
folder: record it in the same way. The second Stack of the starter needed these changes outside
its folder, beside the CI:

- **`new-project`** writes no acceptance test folder, and no row of the acceptance suites in the
  project `AGENTS.md`, for a Stack with no `start`. Reason: a service that cannot start has no
  acceptance suite.
- **The folder maps** of `AGENTS.md`, `README.md` and `kit/README.md` say that only a service
  of a Stack with `start` has `acceptance-tests/`. Reason: the maps were wrong for a Stack with
  no `start`.
- **This document** got the statements that the steps above lacked, and
  `docs/customizing.md` names the setup steps of the Linux job. Reason: the second Stack showed
  each gap.
- **The route test of the first Stack** (its `tests/test-gate-routes.sh`) writes a stub Stack
  into its throwaway harness (step 7). Reason: its check that no edit requires a guideline of
  another Stack had no guideline of another Stack to find, and a test of a Stack must pass also
  when the Stack is the only Stack folder. A test change only: no route and no rule changed.

A repair that changes the meaning of the contract for an existing Stack is a decision of the
owner, not of the author of a Stack.

## Tests

No test calls a script in a Stack folder directly. Each test runs a neutral entry point and
asserts its exit status and its output.

- **The conformance test,** `stacks/test-conformance.sh`, finds each Stack by its folder and
  names no Stack. For each Stack it checks the manifest: the four keys and no other, the optional
  operations match the scripts that exist, and `CONTRACT_VERSION` is the version of the core.
  It checks that `README.md` and `CODEBASE-NOTES.md` exist.
  It then copies the sample repository into a temp folder, commits it, pushes it to a bare
  origin, and writes a project folder for it. Through the entry points it asserts: `detect`
  (a dry run of `new-project` with `--stack`) accepts the copy, gives a value line for each key
  of `SERVICE_ENV_KEYS` and writes no file in it; `detect` accepts the same files in a folder
  below the top folder of a git repository, and gives the same answer; `detect` refuses an empty
  repository with exit `1`; `build.sh`
  exits `0` and ends with `build: passed`; `test.sh` exits `0` and its total line shows one
  test or more; `test.sh` with `TEST_SELECTOR` of the sample exits `0` and its total line shows
  one test or more; `check.sh` before `build.sh` exits `3` and names `build.sh`; `check.sh` after
  `build.sh` exits `0` and ends with `check: passed`; `check.sh` on the seeded violation exits
  `1` with a line that starts with `CHECK_RULE`; `set-version.sh` reads the version of the
  sample, sets an exact version, bumps the patch and the minor segment, and after each change a
  second read gives the new value. For a Stack with the optional pair, `run-local.sh` exits `0`
  and ends with `start: passed`, the test sends its own HTTP GET to the URL of the line
  `probe: <url> <200|any>` and gets that answer, `run-local.sh --stop` exits `0` and ends with
  `stop: passed`, and the port is free. For a Stack with no pair, `run-local.sh` exits `2` and
  says that the Stack has no `start`. A Stack is complete when the conformance test passes.
- **The dispatch test,** `kit/scripts/test-dispatch.sh`, writes stub Stacks in a temp folder and
  tests the dispatch through `build.sh`, `test.sh`, `check.sh` and `set-version.sh`: the exit
  statuses, the join of the commit check and the Stack check, the bump arithmetic and the strict
  version form, the `STACK` errors,
  the key errors, the manifest errors, the selectors that reach the Stack, the order of the
  source repository (`--repo`, `HARNESS_SOURCE_REPO`, `SOURCE_REPO`) with each wrong form of
  the override, and the context and the helpers that a Stack script gets (the total line of
  `stack_test_result` among them). Through
  `run-local.sh` it tests the Stack with no pair (exit `2`), the flags `--stop` and `--timeout`,
  and with a stub Stack that has the pair, the helpers of `start` and `stop`: the time limit, a
  service that stops before it answers, a failure line in the log, a service that already runs,
  and a `stop` that stops only the service of its own project. It needs no JDK,
  and it names no real Stack. `MS_KIT_STACKS_DIR` moves the Stack folder for the kit tests only,
  as `MS_KIT_PROJECTS_DIR` moves the projects folder. It is not a user setting.
- **The test of `new-project`,** `.agents/skills/new-project/scripts/test-new-project.sh`, writes
  stub Stacks and tests the selection: one Stack accepts, none accepts, two accept, `--stack`,
  one repository as two services of two Stacks, two services of two Stacks in two folders below
  the top folder of one repository, and each case of a Stack that cannot answer. It
  also tests the files that `new-project` writes, for a Stack with the pair and for a Stack with
  no pair, and the `service.env` from the common values and the value lines of `detect`. It
  names no real Stack.
- **The commit check test,** `kit/scripts/test-check.sh`, tests the commit check of the core
  (CORE-11 to CORE-14) and the `changes_` helpers through `check.sh`, with a stub Stack, also
  in the checkout of the override, and for two services in two folders below the top folder of
  one repository. It needs git and no JDK.
- **The tests of a Stack,** `stacks/<stack>/tests/test-*.sh`, test what the conformance test
  cannot know, for example the lookup of a tool. They too run only the entry points. A test of
  the routes of the Stack runs the standards gate, `hooks/standards-gate.sh`, in a throwaway
  harness with the routes and the guidelines of the Stack and a stub Stack that the test writes,
  and names no other Stack. Each test of a Stack passes also when the Stack is the only Stack
  folder of the harness. A
  test that starts a service holds a port of the machine: two runs of it at the same time on one
  machine fail, so run such a test once at a time.
- **The Stack folder check,** `scripts/check-stacks.sh`, fails when a file that git tracks
  outside the folder of a Stack holds the name of the Stack as a whole word, also a file of
  another Stack. The decision records (`docs/adr/`, `projects/<name>/docs/adr/`) and the
  tracker folders (`.scratch/`, `projects/<name>/.scratch/`) are exempt. The `STACK` value of a
  service (`STACK=<stack>`) is permitted anywhere. Its test, `scripts/test-check-stacks.sh`,
  builds harness trees with fixture Stacks and asserts the findings.
- **The gate test,** `hooks/test-standards-gate.sh`, writes fixture Stacks and tests the routes
  of an edit: the common routes plus the routes of the Stack of each service that holds the
  path, and the block of each edit of a service with no valid `STACK` or whose Stack has no
  route file. It also tests the guarded paths: the path of `HARNESS_SOURCE_REPO`, and each
  linked git worktree of a guarded repository. It names no real Stack.

The CI runs each of them in two jobs, on each push and each pull request: a macOS job with bash
3.2 and the BSD tools, and a Linux job with the GNU tools. The Linux job runs in one container
that holds only the tools of the harness core and the tools of the `TOOLCHAIN` of each Stack: the
image of the container gives some tools, and setup steps give the others. The macOS job installs
the same tools with setup steps. Run the tests from the root of the harness:

```bash
bash scripts/test-check-skills.sh
bash standards/test-check-routes.sh
bash kit/scripts/test-dispatch.sh
bash kit/scripts/test-check.sh
bash .agents/skills/new-project/scripts/test-new-project.sh
bash hooks/test-standards-gate.sh
bash scripts/test-check-stacks.sh
bash scripts/test-check-interface.sh
bash stacks/test-conformance.sh
for test in stacks/*/tests/test-*.sh; do bash "$test"; done
```
