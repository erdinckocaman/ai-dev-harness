# Services of more than one Stack: the Stack contract

> **Status: Accepted.** (2026-12-08) Supersedes the consequence "The kit assumes one service
> shape" of ADR-0002, the tool names of ADR-0005, the one route file of ADR-0003, and the
> statement "The kit is macOS-only today" of ADR-0004. ADR-0006 holds.

The harness serves services of more than one **Stack**. A Stack is one kind of service that the
harness can build, test and check, for example one language with one build tool. Each Stack is
one self-contained folder, `stacks/<stack>/`, and the folder name is the Stack name. The Stack
supplies its operations as scripts, its standards as data, and a small manifest. A service
names its one Stack with the key `STACK` in its `service.env`. `stacks/CONTRACT.md` states the
contract.

- **The operations.** Five are mandatory: `detect`, `build`, `test`, `check` and `version`.
  The pair `start` and `stop` is optional: a Stack supplies both or neither, so a library
  needs no script that has no meaning for it.
- **One neutral caller for each operation.** `build.sh`, `test.sh`, `check.sh`,
  `set-version.sh` and `run-local.sh` in `kit/scripts/`, and the script of the `new-project`
  skill for `detect`. They read `STACK` and call the operation of that Stack. The workflow,
  the skills and the tests of the neutral parts call only these entry points, and name no build
  tool. `mvn-test.sh` is removed: `test.sh` replaces it.
- **One meaning of each exit status for each operation:** `0` pass, `1` violation or failure,
  `2` usage error, `3` could not run. "Could not run" is never a pass. Zero tests is a failure.
- **The manifest** of a Stack holds only what a script cannot say: the contract version that the
  Stack fulfils, its optional operations, its keys of `service.env`, and its toolchain. It is
  parsed, never sourced. An entry point exits `3` when the contract version is not the version
  of the harness core.
- **The key set of `service.env` stays closed.** A key is common only when a part of the harness
  core reads it: `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH`. Each other key belongs to a
  Stack. `STACK` is mandatory, and a missing or unknown value stops each kit script. There is
  no default Stack.
- **The standards have two layers.** The common tree, `standards/`, holds the rules for every
  service. Each Stack holds its own rules, routing table and gate routes in its folder. A rule
  ID is unique across both layers. The three check tags, `stack-check`, `commit-check` and
  `review`, name no tool.
- **The standards gate** applies the common routes plus the routes of the Stack of the service
  whose source repository holds the edited path. A service with no valid `STACK` blocks each
  edit: a missing value never means "no rules".
- **The selection of a Stack.** `new-project` runs the `detect` of each Stack. Exactly one
  acceptance selects the Stack. Each other result stops before any write and asks for
  `--stack`.
- **Linux and macOS.** Each operation runs on both, with the GNU tools and the BSD tools, and on
  bash 3.2. One conformance test runs each operation of each Stack against the sample repository
  of the Stack, on both systems, in the CI. The Linux job runs in a container that holds only
  the tools of the harness core and the toolchain of the manifest, so the toolchain list is
  proved complete.

The Spring Boot content of the harness before this decision is the first Stack,
`spring-boot-maven`. It keeps the one service shape of ADR-0002 and the tools of ADR-0005.

## Considered Options

- **Keep one service shape, and add a switch for each build tool to each kit script.**
  Rejected: each script grows one branch for each tool, a change for one tool touches the
  scripts of every tool, and the tests of the kit need every toolchain.
- **Find the Stack of a service from its repository at each run.** Rejected: a repository can
  fit two Stacks, and a guess is not certain. The gate must know the Stack of an edit at once,
  and fail closed when it cannot. One key in `service.env` is the record, and `detect` writes
  it once, when the project is made.
- **A default Stack for a service with no `STACK`.** Rejected: a missing value would then apply
  the rules of one Stack to a service of another.
- **One standards tree for every Stack.** Rejected: an agent that edits a file of one Stack would
  read, and be gated on, the rules of another.
- **A Stack as a package that a copy installs from another repository.** Rejected: a copy owns
  each of its files (ADR-0006), and a package brings versions and updates that the starter does
  not promise.

## Consequences

- A new kind of service is one new folder (`stacks/CONTRACT.md`, "Adding a Stack"). The one
  change outside it is the toolchain of the CI, which names tools, not the Stack.
- No file outside a Stack folder names the Stack, except the `STACK` value of a service, and a
  Stack never names another Stack. `scripts/check-stacks.sh` checks it. The decision records
  and the tracker folders are exempt, because they record the past. The root `AGENTS.md`, the
  `README.md`, the kit documents and `docs/customizing.md` point to `stacks/`, and list no
  Stack.
- The shape of a service now belongs to its Stack: the README of the Stack states it. The kit
  and ADR-0002 still hold: one kit, one `service.env` for each service, no copy of a script.
  The example project of the kit holds no `service.env`; each Stack supplies a sample one.
- The tools of ADR-0005 now belong to the Stack that uses them, with their values in its
  folder. Its decision holds for every Stack: the checks run from the harness, with no change to
  the build of the service. `check.sh` runs the commit check of the harness core first, then the
  check of the Stack.
- The routes of ADR-0003 are in two files for each edit: the common route file and the route
  file of the Stack. Its rule holds for both: a route is path-certain.
- A caller with no knowledge of a build tool, a person at a terminal or a script in a Linux
  container, can build, test and check a service by name, and read one result format.
- This is one breaking change of the starter. A copy made before it gets no migration tool
  (ADR-0006 holds): `docs/updating-to-the-stack-contract.md` gives the steps by hand.
