# scripts/

Operational helpers for every service project. They live in the workspace, not in the code
repositories, so no tooling file is committed to a source repository
(`../WORKFLOW.md` invariant 2).

## Choosing the project

Every script works on one service project, `projects/<name>/` of the harness, and reads its
`service.env`.

- `--project <name>` names it, from anywhere;
- without the flag, the script uses the project whose folder holds the working directory;
- with neither, it stops with exit `2` and its usage.

`--repo <path>` still overrides the source repository of `service.env`.

## `service.env`

`lib/service-env.sh` is the one parser of `service.env`: the kit scripts, the `new-project`
script and the standards gate (`hooks/standards-gate.sh`) all read the file through it. It also
parses the manifest of a Stack (`../../stacks/CONTRACT.md`). No script sources `service.env` or
a manifest. The rules:

- One `KEY=value` per line; blank lines and `#` comment lines are skipped. No quotes.
- Spaces around the key and around the value are dropped.
- A key that appears twice takes the value of its last line.
- A value `~`, or one that starts with `~/`, starts at `$HOME`.
- A relative `SOURCE_REPO` or `FILE_HEADER` is relative to the project folder, the folder that
  holds `service.env`, not to the working directory. A trailing `/` is dropped.
- An unknown key, a key of another Stack, or a line that is not `KEY=value`, stops a kit script
  with exit `2`. The gate and `new-project` read only the key they need and skip such lines.
- **`STACK` is mandatory.** Its value is the name of a folder in `stacks/`. A missing `STACK`,
  or a value with no Stack folder, stops a kit script with exit `2`; the message lists the Stack
  folders. A manifest that is broken, or that states another contract version, stops a kit
  script with exit `3`.
- **The key set is closed.** The common keys are `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH`.
  Each other key is a key of the Stack of the service: the manifest of the Stack lists it in
  `SERVICE_ENV_KEYS`.

The `new-project` skill writes it from the source repository when it creates the project.

| Key | Value | Read by |
|---|---|---|
| `STACK` | The name of the Stack folder in `stacks/` | Every kit script: the parser loads the manifest of the Stack; `build.sh`, `test.sh`, `check.sh`, `set-version.sh` and `run-local.sh` call the operation of the Stack. The standards gate applies the routes of the Stack, and blocks each edit in `SOURCE_REPO` when `STACK` is missing or names no Stack folder |
| `SOURCE_REPO` | Path of the source repository; a relative path is relative to the project folder | `build.sh`, `test.sh`, `run-local.sh`, `set-version.sh`, `check.sh` (`--repo` overrides it) |
| `SERVICE_NAME` | The container module name without `-container`; the root `artifactId` for a single-module service | No script. It names the service |
| `SERVICE_PORT` | `server.port` of the container module | `run-local.sh`: the port of the port check, of the probe and of `--stop`, when `SERVER_PORT` is not set |
| `CONTAINER_MODULE` | The `*-container` module directory; `.` for a single-module service | `run-local.sh`: the module it launches |
| `MAIN_CLASS` | Simple name of the `@SpringBootApplication` class | No script. It names the class that `CONTAINER_MODULE` starts |
| `HEALTH_PATH` | Optional. The path of the health probe, for example `/actuator/health` | `run-local.sh`: the probe wants status `200` on it. Without the key, any HTTP response on `/` answers |
| `HELM_CHART` | The directory under `k8s/helm/` | No script. It records the chart whose `appVersion` the version operation of the Stack rewrites (`set-version.sh`) |
| `ROOT_ARTIFACT_ID` | `artifactId` of the root `pom.xml` | `set-version.sh` (the version operation of the Stack): finds the root version |
| `DEFAULT_BRANCH` | `origin/HEAD` of the source repository | `check.sh`: the commit check runs over `origin/<DEFAULT_BRANCH>..HEAD`; the check of a Stack lists the changed files since it |
| `FILE_HEADER` | Optional. A file with the lines that every Java source must start with; a relative path is relative to the project folder | `check.sh`: the file header check of the Stack check. Without the key, the check is off |

## `build.sh` — build a service

The neutral entry point of the operation `build` (`../../stacks/CONTRACT.md`). It reads `STACK`
in `service.env`, checks the manifest of that Stack, and runs the build script of the Stack in
the source repository. It names no build tool.

```bash
scripts/build.sh --project orders-service
```

| Flag | Default | Description |
|---|---|---|
| `--project <name>` | the project of the working directory | The service project |
| `--repo <path>` | `SOURCE_REPO` | Source repo path |

Exit status: `0` built, `1` the build failed, `2` usage error, `3` could not run (for example a
missing tool, or a tool that does not meet the pin of `TOOLCHAIN` in the manifest). The exit
status of the Stack script reaches the caller unchanged. The last line of the output is the
result line, `build: passed`, `build: failed: <reason>` or `build: could not run: <reason>`.

The tests: `scripts/test-dispatch.sh` runs `build.sh` against stub Stacks in a temp folder;
`../../stacks/test-conformance.sh` runs it against the sample repository of each Stack.

---

## `run-local.sh` — start the service locally, or stop it

The neutral entry point of the optional operations `start` and `stop`
(`../../stacks/CONTRACT.md`, "`start` and `stop`"). It reads `STACK` in `service.env` and
runs the start script of that Stack, or with `--stop` its stop script, in the source repository.
It names no build tool. A Stack supplies both operations or neither: for a Stack with neither,
`run-local.sh` exits `2` and says that the Stack has no `start`.

```bash
scripts/run-local.sh --project orders-service
scripts/run-local.sh --project orders-service --timeout 300 -- --env ~/.ms-kit/local.env --profile dev
scripts/run-local.sh --project orders-service --stop
```

`start` builds when the build output is not current, starts the service in the background,
waits until its health probe answers, prints the path of the log file, and returns. It does not
hold the terminal: the service runs until `--stop`. The output ends with these lines:

```
probe: http://127.0.0.1:8080/actuator/health 200
log: /path/to/harness/projects/orders-service/.run/service.log
start: passed
```

| Flag | Default | Description |
|---|---|---|
| `--project <name>` | the project of the working directory | The service project |
| `--repo <path>` | `SOURCE_REPO` | Source repo path |
| `--timeout <seconds>` | `120` | The time limit of the wait for the health probe |
| `--stop` | — | Stop the service that `run-local.sh` started, then exit |

Each other argument goes to the Stack; the header of `stacks/<stack>/scripts/start.sh` states
them. Put them after `--` when one of them could be a flag of `run-local.sh`.

- **The health probe** is one HTTP GET on the local port of the service, once a second. With a
  probe path (in a Stack key of `service.env`), "answers" means status `200` on that path. With
  no path, it means any HTTP response on `/`. One helper of the kit makes the wait
  (`lib/service-run.sh`), so each Stack has the same meaning of "started".
- **Two failure guards.** Before the build, `start` exits `3` when a process holds the port: a
  second instance never runs a full build only to die on the port. A failed start is found
  before the time limit: when the service stops, or its log shows a failure (for example the
  failure banner of Spring, which Maven hides behind `BUILD SUCCESS` with
  `spring-boot-devtools`), `start` exits `1` at once, with the reason. After a failed start,
  the time limit, or `Ctrl-C` during the wait, `start` stops the service that it started.
- **Stopping.** `--stop` stops only the service that `start` started: the whole process group
  of the launch (for example Maven and the JVM that it forked), `SIGTERM` first and `SIGKILL`
  after 20 seconds. It never stops another process that holds the port: then it exits `3`.
  `--stop` takes the arguments of the start, so the start command plus `--stop` stops the
  service.
- **The state** of a started service (its process group and port) and its log file are in the
  run folder of the project, `projects/<name>/.run/`, which git ignores. A service that was not
  started by `run-local.sh`, for example an IDE run, is "another process" for both guards.

Exit status of start: `0` the probe answered, `1` the build or the start failed or the probe
did not answer in time, `2` usage error or a Stack with no `start`, `3` another process holds
the port, or a tool is missing. Exit status of stop: `0` the port is free (also when the service
did not run), `1` the service does not stop, `2` usage error, `3` another process holds the
port. The last line of the output is the result line, `start: passed`, `stop: passed`, or the
reason.

The arguments of the start script, the source of its probe path, and how it finds the port
belong to the Stack: the header of `stacks/<stack>/scripts/start.sh` states them. For example, a
Stack can take a developer env file (`--env <file>`; the default is `$MS_KIT_ENV_FILE`, else
`~/.ms-kit/local.env`), and export it line by line, never sourced: a `KEY=VALUE` file is not a
shell script.

---

## `test.sh` — run the tests of a service

The neutral entry point of the operation `test` (`../../stacks/CONTRACT.md`). It reads `STACK`
in `service.env` and runs the test script of that Stack in the source repository. With no
selector it runs the full test suite; with selectors it runs the selected tests. The form of a
selector belongs to the Stack: the header of `stacks/<stack>/scripts/test.sh` states it.

```bash
scripts/test.sh --project orders-service                        # the full suite
scripts/test.sh --project orders-service OrderTest               # one test class
scripts/test.sh --project orders-service 'OrderTest#cancel' MoneyTest
```

| Flag | Default | Description |
|---|---|---|
| `--project <name>` | the project of the working directory | The service project |
| `--repo <path>` | `SOURCE_REPO` | Source repo path |

The output gives a line for each test class and names each failed test. It ends with the total
line, in one form for each Stack:

```
test: passed: tests 12, failures 0, errors 0, skipped 1
```

Exit status: `0` passed, `1` a test failed, the run failed, or **zero tests ran**, `2` usage
error, `3` could not run (for example a missing tool, or a tool that does not meet the pin of
`TOOLCHAIN` in the manifest). A selector with no match is a failure, not a pass. A skipped test
is in the total line, and is not a pass: a Testcontainers test skips without Docker. A run
where each test was skipped is zero tests.

The tests: `scripts/test-dispatch.sh` runs `test.sh` against stub Stacks in a temp folder;
`../../stacks/test-conformance.sh` runs it against the sample repository of each Stack.

---

## `set-version.sh` — read, set or bump the version

The neutral entry point of the operation `version` (`../../stacks/CONTRACT.md`, "`version`").
It keeps the three forms, the strict `MAJOR.MINOR.PATCH` rule and the bump arithmetic. The
version script of the service's Stack (`STACK` in `service.env`) reads the current version,
and sets an exact version in each file that holds it. It names no build tool.

```bash
scripts/set-version.sh --project orders-service                 # print the current version + usage
scripts/set-version.sh --project orders-service 1.3.0           # set an exact version
scripts/set-version.sh --project orders-service bump            # patch bump: 1.2.5 -> 1.2.6
scripts/set-version.sh --project orders-service bump minor      # 1.2.5 -> 1.3.0
scripts/set-version.sh --project orders-service bump major      # 1.2.5 -> 2.0.0
```

| Flag | Default | Description |
|---|---|---|
| `--project <name>` | the project of the working directory | The service project |
| `--repo <path>` | `SOURCE_REPO` | Source repo path |

- **Strict `MAJOR.MINOR.PATCH`.** The current version and an exact target must be plain
  numeric `X.Y.Z`. A qualifier such as `-SNAPSHOT` is refused, so the bump arithmetic has one
  answer. A target that is not strict is a usage error (exit `2`); a current version that is
  not strict is could not run (exit `3`).
- **Edits files only.** No git, no build, no commit, no tag: the commit is yours to do.
- **Each file, and a second read.** The Stack sets the version in each file that holds it and
  checks its own edit. Then `set-version.sh` reads the version again, and fails when the read
  does not give the target. The set form calls the Stack also when the target is the current
  version, so a file that drifted is corrected.

The output of a set names the current version, the target and the changed files, and ends with
the result line `version: passed`. When each file already holds the target, the Stack says
so. Exit status: `0` done, `1` the set failed, `2` usage error, `3` could not run.

The files that hold the version belong to the Stack: the header of
`stacks/<stack>/scripts/version.sh` names them, for example each `pom.xml` and the Helm
`appVersion` of a Maven service.

The tests: `scripts/test-dispatch.sh` tests the forms and the bump arithmetic against a stub
Stack; `../../stacks/test-conformance.sh` reads, sets and bumps the version of the sample
repository of each Stack.

---

## `check.sh` — check a service against the mechanical rules

The neutral entry point of the operation `check` (`../../stacks/CONTRACT.md`, "`check`"). It
runs the commit check of the harness core first, then the check of the service's Stack (`STACK`
in `service.env`). It runs both, also when the first one finds a violation, and then reports.
The checks run from the workspace: the service's build files do not change
(`../../docs/adr/0005-build-checks-run-from-the-harness.md`).

```bash
scripts/build.sh --project orders-service
scripts/check.sh --project orders-service
```

**Run `build.sh` first: `check` never builds.** With no build output, or with stale build
output, the Stack check could not run, and the output names `build.sh`. Every finding is one
line that starts with the rule ID, so you can look the rule up in the guideline:

```
CORE-11  fdd107f "Added a property file": not <type>(<scope>): <subject>, type one of feat|fix|...
STRUCT-2  layer domain may not use layer service (may use: domain): Method <...OrderNames.nameOf(...)> calls method <...OrderService.find(...)> in (OrderNames.java:8)
```

The last line is the result line: `check: passed`, `check: failed: violations: <checks>[; could
not run: <checks>]` or `check: could not run: <checks>`.

| Check | What it reads | Rules | Values in |
|---|---|---|---|
| Commit check (the harness core) | The commits `origin/<DEFAULT_BRANCH>..HEAD`; the files that differ from the merge base in the working tree, untracked files included | `commit-check` tag: CORE-11 to CORE-14 | `standards/checks/commit-check.conf` |
| Stack check | What the Stack states: `stacks/<stack>/` | The rules of the Stack that a tool checks | The Stack folder |

| Flag | Default | Description |
|---|---|---|
| `--project <name>` | the project of the working directory | The service project |
| `--repo <path>` | `SOURCE_REPO` | Source repo path |

Exit status: `0` no violation, `1` a violation, `2` usage error, `3` a check could not run. A
violation in either check is exit `1`, also when the other check could not run. A check that
cannot run is reported by name with the reason, and never counts as passed: for example no
`origin/<DEFAULT_BRANCH>` (run `git fetch origin`), a missing tool, or no build output.

- **The commit values live in `standards/checks/commit-check.conf`.** A limit or a pattern is in
  one file; change it there, not in the script. A rule change also changes the guideline text
  in `standards/guidelines/` (`../../standards/GUIDELINES.md`, "Changing the standards"). The
  values of a Stack check live in its Stack folder.
- **The working tree counts.** The conflict-marker check reads the files as they are now, so you
  can run `check.sh` before you commit. The message checks read the commits.
- **Exempt commits.** A merge commit (two parents), a header that starts with `Revert "`, and a
  header that starts with `fixup!`, `squash!` or `WIP` (`FIXUP_HEADER`) are exempt from CORE-11
  to CORE-13. The squash merge removes them.
- **The changed files come from the kit.** `lib/changes.sh` lists the commits and the files that
  the branch changes. The commit check and the check of each Stack use it, so the git logic is
  in one place.
- **The tests.** `scripts/test-check.sh` tests the commit check and `lib/changes.sh` with a stub
  Stack (git only, no JDK). `scripts/test-dispatch.sh` tests the join of the two checks. The
  rules of a Stack are tested in `stacks/<stack>/tests/`.

---

## `run-suite.sh` — run the hurl acceptance suites, gated

Runs the project's `acceptance-tests/suites/*.hurl` against a running instance, after it has
resolved every gate annotation. Without `--suite` it runs every suite of the project.

```bash
scripts/run-suite.sh --project orders-service --env local --app-version <pom version>
```

The flags, the gates and the house style: `../acceptance-tests/README.md`.
