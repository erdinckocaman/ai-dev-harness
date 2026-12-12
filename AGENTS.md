# AGENTS.md

This file is the canonical guide for AI coding agents in **ai-dev-harness**: a workspace for
AI-driven development of services of more than one Stack. It states the rules first, then maps
the repository.

## What this repository is

The harness is the **workspace** that sits beside the code. It holds one folder per service under
`projects/<name>/` and the parts that every service shares: the kit (scripts, workflow, acceptance
test conventions), the coding standards, the standards gate and the skill chain. The code of each
service lives in its own repository, outside this one.

Each service is of one **Stack**: the kind of service that the harness can build, test and
check, for example one language with one build tool. The Stacks are the folders in `stacks/`.
The key `STACK` in the `service.env` of a service names its Stack. The kit scripts, the
workflow and the skills are neutral: they call the operations of the Stack of the service
(`stacks/CONTRACT.md`).

## Invariants

1. **No AI-tool files in a service repository.** `AGENTS.md`, `CLAUDE.md`,
   `copilot-instructions.md`, acceptance suites and helper scripts stay in this workspace
   (`kit/WORKFLOW.md` invariant 2).
2. **The standards gate.** Before the first edit to a service's source file, read
   `standards/GUIDELINES.md` (the common routing table), the routing table of the Stack of the
   service, and every guideline file they route the task to (`kit/WORKFLOW.md` invariant 1).
   Under Claude Code, `hooks/standards-gate.sh` enforces this rule. Under any other tool,
   nothing enforces it: you hold yourself to it.
3. **Work starts and ends in the project folder.** Read `projects/<name>/` first, work in the
   service repository, then close every obligation of the `kit/WORKFLOW.md` close-out table in the
   same change.
4. **`CLAUDE.md` is only a pointer.** Every `CLAUDE.md` holds only `@AGENTS.md`, which points at
   the `AGENTS.md` in the same folder.
5. **English only.** Every file in this repository is written in English.
6. **No employer content.** No organization-internal name, host, path, or copied standard text
   enters this repository. Every rule of the common tree is written for any service, and every
   rule of a Stack for any service of that Stack.
7. **Each Stack folder is self-contained.** No file outside `stacks/<stack>/` names the Stack,
   except the `STACK` value of a service, and a Stack never names another Stack. The decision
   records and the tracker folders are exempt. `scripts/check-stacks.sh` checks it.

## Library documentation

Before you write, explain, or debug code that uses a library, framework, SDK, API, CLI tool, or
cloud service (the framework and the build tool of a Stack, hurl), fetch its current
documentation with the `context7` MCP server, also when you think you know the answer: call
`resolve-library-id`, then `query-docs` with the full question. Use context7 before a web search for library docs. Skip it
for business logic, refactoring, and code review.

## Repository map

| Path | What it is |
|---|---|
| `HARNESS_VERSION` | The Harness version of this tree: one number for an unattended caller; `docs/harness-interface.md` states what it covers |
| `STARTER_RELEASE` | The release record: the starter release of this tree, one tag `v<H>.<N>`. In the starter, each release raises it (`docs/releasing-the-starter.md`); in a copy, only the update writes it. It is not the version file |
| `kit/` | The shared kit: `WORKFLOW.md`, `scripts/` (`build`, `test`, `run-local`, `set-version`, `run-suite`, `check`), hurl conventions in `acceptance-tests/`, and the example project in `examples/projects/sample-service/`, which `new-project` copies (each Stack supplies its sample `service.env`) |
| `stacks/` | One folder per Stack, the kind of service that the kit can build, test and check: its manifest, its `README.md` (the service shape, its keys of `service.env`, its toolchain), its operation scripts, its rules (`GUIDELINES.md`, the routing table of the Stack, and `guidelines/*.md`), its gate routes (`gate-routes.txt`), its sample repository and its tests. `stacks/CONTRACT.md` states the contract; `stacks/test-conformance.sh` tests each Stack against it. The key `STACK` in `service.env` names the Stack of a service |
| `projects/<name>/` | One folder per service: `AGENTS.md`, `CLAUDE.md`, `service.env`, `CODEBASE.md`, `GLOSSARY.md`, `docs/adr/`, `acceptance-tests/` (only for a service whose Stack supplies `start`), `.scratch/`. The `new-project` skill creates it from a cloned repository |
| `standards/` | The common coding standards: `GUIDELINES.md` (the common routing table), `guidelines/*.md` (the rules for every service; the rules of a Stack are in its Stack folder), `gate-routes.txt` (the common routes that the standards gate enforces, as data), `check-routes.sh` with its test, and `checks/` (the values of the commit check of the harness core; the values of the checks of a Stack are in its Stack folder) |
| `docs/agents/` | How the skills use this workspace: the issue tracker, the triage labels, the domain docs |
| `docs/adr/` | The decisions of the harness itself; a service's decisions live in `projects/<name>/docs/adr/` |
| `docs/releases/` | The release notes: one file `<tag>.md` for each starter release, in the fixed form of `docs/releasing-the-starter.md` |
| `docs/` | `customizing.md` (adapting a copy), `harness-interface.md` (all that an unattended caller relies on), `updating-from-the-starter.md` (the update of a copy to a newer starter release), `releasing-the-starter.md` (a release of the starter) and `updating-to-the-stack-contract.md` (the steps for a copy made before the Stack contract) |
| `.scratch/<feature-slug>/` | Specs and tickets for work on the harness; a service's tickets live in `projects/<name>/.scratch/` |
| `.agents/skills/` | The skill catalog (real files): the chain `to-spec` → `to-tickets` → `implement` / `implement-spec` (with `tdd`) → `code-review` → `pr`, plus `pr-review`, `codebase-map`, `codebase-design`, `domain-modeling`, `diagnosing-bugs`, `grilling`, `grill-with-docs`, `handoff`, `writing-for-agents`; the kit skills `new-project`, `run-acceptance-tests`, `set-version`; `update-from-starter`, which the owner of a copy starts to take a newer starter release |
| `.claude/skills/` | One symlink per skill, `<name>` → `../../.agents/skills/<name>` (ADR-0004); a new skill needs its link |
| `hooks/` | The standards gate: `standards-gate.sh` (`pre` blocks an edit in a guarded path until the routed guidelines are read; `post` records the reads) and its test `test-standards-gate.sh` |
| `.claude/settings.json` | Wires the gate as Claude Code hooks: `pre` on `Write\|Edit\|MultiEdit\|NotebookEdit`, `post` on `Read\|Bash\|Grep\|Glob` |
| `.mcp.json` | The project MCP servers: `context7`. It reads the key from the `CONTEXT7_API_KEY` environment variable; the key itself never goes into the file |
| `scripts/` | The checks and the update script of the harness itself: `check-skills.sh` (the skill catalog), `check-stacks.sh` (each Stack folder is self-contained), `check-interface.sh` (the version file, the interface document, its table of the Harness versions and the callable skills are in step), `check-release.sh` (the release record `STARTER_RELEASE`, the version file, the release notes in `docs/releases/` and the table of the Harness versions are in step; with `--tags`, also the tags), and their tests `test-check-skills.sh`, `test-check-stacks.sh`, `test-check-interface.sh` and `test-check-release.sh`; `update-from-starter.sh` (the three-way update of a copy to a newer starter release, which the update skill runs from a clone of the starter) and its test `test-update-from-starter.sh`; `lib/` holds what these scripts share: `harness-versions.sh`, the reader of the table of the Harness versions, and `release-forms.sh`, the forms of the version file and of the release tags |
| `.github/workflows/` | The CI: each test script in a Linux job and a macOS job, on each push and each pull request; then the release job, which creates the tag and the GitHub release of each starter release, only in the starter repository |

## Where to look

| Need | Read |
|---|---|
| The workflow, its invariants and the close-out obligations | `kit/WORKFLOW.md` |
| The coding standards: which guideline a task needs, and the rule IDs | `standards/GUIDELINES.md` |
| Adding or changing a guideline or a gate route | `standards/GUIDELINES.md`, section "Changing the standards"; the common routes are in `standards/gate-routes.txt`, the routes of a Stack in `stacks/<stack>/gate-routes.txt`; then run `bash standards/check-routes.sh` and `bash standards/test-check-routes.sh` |
| Script usage, the `service.env` keys, and the order of the source repository (`--repo`, `HARNESS_SOURCE_REPO`, `SOURCE_REPO`) | `kit/scripts/README.md` |
| The Stack contract: the Stack folder, the manifest, the operations, the toolchain, the sample repository, how an entry point calls an operation | `stacks/CONTRACT.md`; after a change of the dispatch run `bash kit/scripts/test-dispatch.sh`; after a change of a Stack run `bash stacks/test-conformance.sh` and the tests in `stacks/<stack>/tests/` |
| Running the build checks (the commit check, then the check of the Stack) or changing a limit they enforce | `kit/scripts/README.md`, section "`check.sh`"; the values of the commit check are in `standards/checks/`, the values of a Stack check in `stacks/<stack>/`; after a change run `bash kit/scripts/test-check.sh` and the tests in `stacks/<stack>/tests/` |
| Running and gating hurl suites | `kit/acceptance-tests/README.md` |
| The shape of a project folder | `kit/examples/projects/sample-service/` |
| Refreshing a project's `CODEBASE.md` | `kit/regenerating-codebase.md` |
| Specs and tickets: folders, the `Status:` line, close-out | `docs/agents/issue-tracker.md` |
| The five triage roles and their label strings | `docs/agents/triage-labels.md` |
| Which glossary and ADRs to read before you explore | `docs/agents/domain.md` |
| Why the harness is built this way | `docs/adr/` |
| Adapting a copy of the starter: which files to change, the check after each change, the starter-only rules | `docs/customizing.md` |
| Updating a copy to a newer starter release: the update skill, the report, the conflicts, a copy with no release record or no update skill | `docs/updating-from-the-starter.md`; after a change of the update script run `bash scripts/test-update-from-starter.sh` |
| Updating a copy made before the Stack contract | `docs/updating-to-the-stack-contract.md` |
| Making a release of the starter: the release record, the release notes, the release job, a raise of the Harness version | `docs/releasing-the-starter.md`; run `bash scripts/check-release.sh`, and after a change of the check `bash scripts/test-check-release.sh` |
| Adding a Stack | `stacks/CONTRACT.md`, section "Adding a Stack"; then run `bash scripts/check-stacks.sh` and `bash stacks/test-conformance.sh` |
| Why an edit is blocked, which paths the gate guards, and its known limits | The header of `hooks/standards-gate.sh`; after a change run `bash hooks/test-standards-gate.sh` |
| Checking the skill catalog after you add or edit a skill (links resolve, no foreign or unknown names) | Run `scripts/check-skills.sh`; its test is `scripts/test-check-skills.sh` |
| An unattended caller: the Harness version, the override `HARNESS_SOURCE_REPO`, the callable skills and their result block, and when the Harness version goes up | `docs/harness-interface.md`; after a change of a part of its closed list run `bash scripts/check-interface.sh`, and after a change of the check `bash scripts/test-check-interface.sh` |
