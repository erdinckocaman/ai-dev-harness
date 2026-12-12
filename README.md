# ai-dev-harness

An AI coding agent writes code fast, but it does not follow your team's standards unless
something makes it. Teams also do not want `CLAUDE.md` files, prompts and agent scripts in
every service repository.

ai-dev-harness is a workspace that sits beside your services. It keeps the agent instructions,
the coding standards, the acceptance tests and the tickets of each service in one place, and the
service repositories stay as the team keeps them. Each service is of one **Stack**: the kind of
service that the harness can build, test and check, for example one language with one build
tool. The Stacks are the folders in [`stacks/`](stacks/), and you can add one
([`stacks/CONTRACT.md`](stacks/CONTRACT.md)). A Claude Code hook, the
standards gate, blocks every edit to a service until the agent has read the guidelines for that
file. A rule that the agent only reads is a suggestion; this one is enforced.

![The standards gate blocks an edit to a test class until the agent has read the nine guidelines that the path routes to: the common guidelines and the guidelines of the Stack of the service](docs/images/standards-gate-blocked.svg)

In the picture, `<stack>` is the folder of the Stack of the service.

What you get:

- **The standards gate.** Routes from file paths to guidelines, as data: the common routes in
  `standards/gate-routes.txt`, and the routes of each Stack in its folder. The gate fails closed
  and has no bypass.
- **Coding standards.** Guidelines with rule IDs in two layers: the common rules for every
  service, and the rules of each Stack. A commit check and the checks of the Stack run against
  the service from the harness.
- **Stacks.** One folder for each kind of service: its operations (detect, build, test, check,
  version, and an optional start and stop) as scripts, its rules, and a sample repository. The
  kit scripts, the workflow and the skills call the operations through neutral entry points,
  and name no build tool. A conformance test proves each Stack on Linux and macOS.
- **Acceptance tests.** [hurl](https://hurl.dev) suites per service, and scripts that run the
  service locally and test it.
- **A skill chain.** Spec → tickets → test-first implementation → code review → pull request.
  It works with Claude Code, Codex, opencode and other agents that read `AGENTS.md`.

## Layout

```
ai-dev-harness/
  AGENTS.md  CLAUDE.md  README.md
  HARNESS_VERSION        the Harness version of the tree, for an unattended caller
  STARTER_RELEASE        the release record: the starter release of the tree
  kit/                   shared scripts, workflow, acceptance-test conventions and the example
                         project (examples/projects/sample-service/)
  standards/             the common standards: GUIDELINES.md (routing table), guidelines/, the
                         values of the commit check
  stacks/                the Stack contract (CONTRACT.md) and one folder for each Stack, with its
                         scripts, its rules and routing table, its check tools and their values
  hooks/                 standards-gate.sh and its test
  docs/agents/           issue tracker, triage labels, domain docs
  docs/adr/              decisions of the harness itself
  docs/releases/         the release notes of each starter release
  docs/                  customizing.md, harness-interface.md (for an unattended caller), the
                         pages for the update of a copy and for a release of the starter, and
                         the steps for a copy made before the Stack contract
  .agents/skills/        the skill catalog (real files)
  .claude/skills/        symlinks to .agents/skills/
  .claude/settings.json  the standards gate hooks
  .github/workflows/     CI: each test script on Linux and macOS, on every push and pull request,
                         and the release job of the starter
  scripts/               harness checks (check-skills.sh, check-stacks.sh, check-interface.sh,
                         check-release.sh), the update script update-from-starter.sh, and
                         their tests
  projects/<name>/       one folder per service: AGENTS.md, CLAUDE.md, service.env,
                         CODEBASE.md, GLOSSARY.md, docs/adr/, .scratch/, and
                         acceptance-tests/ for a service that can start;
                         the code stays in its own repository
```

Start an agent session at the root of this repository. The agent reads `AGENTS.md`, then the
project folder of the service it works on.

## Make your own copy

This repository is a starter. Make one copy of it for your company or for yourself, then adapt
the copy: the standards, the gate routes, the build checks and the skills. You own each file of
your copy. The starter publishes releases, and you take a newer release into your copy when you
want, with the skill `/update-from-starter` (step 8, and
`docs/adr/0009-starter-releases-and-the-update.md`). `docs/customizing.md` lists every file to
change and the check to run after each change. A copy made before the Stack contract takes that
change by hand: `docs/updating-to-the-stack-contract.md` gives the steps.

### 1. Make a copy

On GitHub, click "Use this template" → "Create a new repository". Choose the owner and the
visibility. The copy starts with a fresh history, and with the release record `STARTER_RELEASE`
of the starter release that it copies.

On another host, clone the starter and push it to a new, empty repository:

```bash
git clone https://github.com/erdinckocaman/ai-dev-harness.git my-harness
cd my-harness
git remote set-url origin <your repository URL>
git push -u origin main
```

Do not use a GitHub fork: a fork of a public repository cannot be private.

### 2. Install the tools

| Tool | Needed by |
|---|---|
| bash 3.2+ with `find`, `grep`, `sed`, `awk`, `ps` | every script |
| git | `kit/scripts/check.sh` (the commit check, and the changed files for the check of a Stack), the `new-project` skill, the update of the copy |
| python3 | `hooks/standards-gate.sh` (the standards gate) |
| The toolchain of each Stack: `TOOLCHAIN` in `stacks/<stack>/manifest.env` | `build.sh`, `test.sh`, `check.sh`, `set-version.sh` and `run-local.sh` for a service of that Stack, and the tests of the Stack |
| [hurl](https://hurl.dev) 8.x | `kit/scripts/run-suite.sh` (the acceptance suites) |
| [Claude Code](https://claude.com/claude-code) | runs the standards gate hooks |

### 3. Set the context7 key

`.mcp.json` connects the `context7` MCP server, which serves current library documentation. It
reads the key from the environment. Set it before you start the agent:

```bash
export CONTEXT7_API_KEY=<your key>
```

### 4. Start Claude Code at the root

Run `claude` at the root of your copy. Trust the folder, and approve the project MCP server
`context7`. Then `/hooks` shows the standards gate hooks, and `/mcp` shows `context7` connected.

### 5. Run the tests

Run each test from the root. Each one ends with its pass and fail count.

```bash
bash hooks/test-standards-gate.sh
bash scripts/test-check-skills.sh
bash scripts/test-check-stacks.sh
bash scripts/test-check-interface.sh
bash scripts/test-check-release.sh
bash scripts/test-update-from-starter.sh
bash standards/test-check-routes.sh
bash .agents/skills/new-project/scripts/test-new-project.sh
bash kit/scripts/test-check.sh
bash kit/scripts/test-dispatch.sh
bash stacks/test-conformance.sh
for test in stacks/*/tests/test-*.sh; do bash "$test"; done
```

The conformance test and the tests of each Stack build the sample repository of each Stack.
They need the toolchain of each Stack (`TOOLCHAIN` in `stacks/<stack>/manifest.env`), and
their first run downloads the dependencies of the samples and of the check tools of each Stack.
`kit/scripts/test-check.sh`, `scripts/test-check-release.sh` and
`scripts/test-update-from-starter.sh` need only git.

Then run the five data checks on the tree. Each one ends with `OK`:

```bash
bash scripts/check-skills.sh
bash scripts/check-stacks.sh
bash standards/check-routes.sh
bash scripts/check-interface.sh
bash scripts/check-release.sh
```

### 6. Add your first service

Clone the service repository on your machine. In a Claude Code session at the root, run:

```text
/new-project <path to the service repository>
```

The skill selects the Stack of the service (the one Stack that accepts the repository; name it
with `--stack` when more than one accepts), creates `projects/<name>/` from the kit's example
project, and fills `service.env` from the repository. It leaves every change uncommitted for your
review.

### 7. Customize the copy

Follow `docs/customizing.md`. Review the standards first: the starter owner chose them, not you.

### 8. Update the copy

Each starter release is a tag `v<H>.<N>` of the starter, with its release notes in
`docs/releases/`. `STARTER_RELEASE` names the release that your copy is at; never edit it by
hand. To take a newer release, start Claude Code at the root of your copy, on its default branch
with a clean tree, and run:

```text
/update-from-starter
```

The skill shows the plan and the release notes before any write, and brings you each conflict. It
keeps each file that only your copy has, for example your project folders. It leaves the change on
a new branch with no commit, for your review. `docs/updating-from-the-starter.md` gives the
details, and the steps for a copy with no release record or no update skill.

## The standards gate runs under Claude Code only

`.claude/settings.json` connects `hooks/standards-gate.sh` as Claude Code hooks. The gate blocks
an edit in a service repository until the agent has read the guidelines for that path. Codex,
opencode and other tools do not load these hooks. Under those tools, only the `AGENTS.md`
invariant asks the agent to read the guidelines first, and nothing blocks an edit.

## A program as the caller

A program can start an agent session in your copy with no person: an **unattended caller**. The
starter gives it these parts. Each one also works for a person at a terminal:

- **The version file.** `HARNESS_VERSION` at the root holds one number: the Harness version of
  the copy. Its place and its form never change. A caller reads it first, and refuses a copy of
  a version that it does not support.
- **The override of the source checkout.** `HARNESS_SOURCE_REPO=<project>:<path>` names another
  checkout of one project: the kit scripts use it, and the standards gate guards it, with no
  change of `service.env` (`kit/scripts/README.md`, "The source repository").
- **The callable skills.** `to-spec`, `to-tickets`, `implement-spec` and `code-review` state
  their arguments, and end with a result block of fixed fields.

`docs/harness-interface.md` lists all that the Harness version covers. `docs/customizing.md`
says which changes of your copy break an unattended caller.

## License

[MIT](LICENSE)
