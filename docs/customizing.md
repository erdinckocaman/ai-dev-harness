# Customizing your copy

This repository is a starter. You make one copy of it, and then you own every file in the copy
(`docs/adr/0006-starter-copied-once.md`). The starter sends no updates to your copy. "The
owner" in the documents of your copy is you.

This guide lists every file that you are expected to change, what it controls, and the check to
run after a change. Run every check from the repository root.

## Customization points

| File | What it controls | After a change, run |
|---|---|---|
| `standards/guidelines/*.md` | The common rules, for every service: one file per topic, each rule with an ID and a check tag | `bash standards/check-routes.sh` |
| `stacks/<stack>/guidelines/*.md`, `stacks/<stack>/GUIDELINES.md` | The rules of a Stack and its routing table | `bash standards/check-routes.sh` |
| `standards/GUIDELINES.md` | The common routing table: which guidelines a task needs. Its section "Changing the standards" is the procedure for a new or changed rule | `bash standards/check-routes.sh` |
| `standards/gate-routes.txt` | The common routes of the standards gate: the guidelines that every edit in a service needs. Its header gives the format | `bash standards/check-routes.sh`, then `bash hooks/test-standards-gate.sh` |
| `stacks/<stack>/gate-routes.txt` | The routes of a Stack: the paths of its services and the guidelines each path needs, in the format of `standards/gate-routes.txt` | `bash standards/check-routes.sh`, then the tests in `stacks/<stack>/tests/` |
| `standards/checks/commit-check.conf` | The commit-message format of the commit check (CORE-11 to CORE-13) | `bash kit/scripts/test-check.sh` |
| `stacks/<stack>/checks/` | The check tools of a Stack and their values (for example a style configuration, a layer model, the migration file names, the tool versions); `stacks/<stack>/checks/README.md` | `bash stacks/test-conformance.sh`, then the tests in `stacks/<stack>/tests/` |
| `stacks/<stack>/scripts/`, `stacks/<stack>/README.md` | The operations of a Stack, and the service shape that it requires (the README of the Stack). Change the shape in the Stack, not in the kit | `bash stacks/test-conformance.sh`, then the tests in `stacks/<stack>/tests/` |
| `stacks/<stack>/manifest.env` | The contract version, the optional operations, the keys of `service.env` and the toolchain of a Stack (`stacks/CONTRACT.md`, "The manifest"). A change of `TOOLCHAIN` also changes the CI: the image or the setup steps of the Linux job, and the setup steps of the macOS job, in `.github/workflows/test.yml` | `bash stacks/test-conformance.sh`, then the tests in `stacks/<stack>/tests/`; then push, and see both CI jobs pass |
| `stacks/<new stack>/` | A new Stack, for another kind of service: one new folder (`stacks/CONTRACT.md`, "Adding a Stack") | `bash scripts/check-stacks.sh`, `bash standards/check-routes.sh`, then `bash stacks/test-conformance.sh` |
| `.github/workflows/test.yml` | The CI: each test script in a Linux job (in a container with only the tools of the harness core and the toolchain of each Stack) and a macOS job | Push, and see both jobs pass |
| `.agents/skills/<name>/` | The skill catalog. A new skill also needs its link `.claude/skills/<name>` → `../../.agents/skills/<name>` (`docs/adr/0004-skill-catalog-mirrored-by-symlink.md`) | `bash scripts/check-skills.sh`, then `bash scripts/test-check-skills.sh` |
| `scripts/check-skills.sh` (`foreign_re`) | The names that a skill must not use. They come from the knowledge base that the starter's skills came from. Remove a name if your own skills need it | `bash scripts/test-check-skills.sh` |
| `kit/` | The neutral entry points, the workflow and the acceptance-test conventions, for every Stack (`kit/README.md`, ADR-0002, ADR-0007). They name no Stack and no build tool | `bash kit/scripts/test-dispatch.sh`, `bash kit/scripts/test-check.sh`, then `bash .agents/skills/new-project/scripts/test-new-project.sh` and `bash scripts/check-stacks.sh` |
| `AGENTS.md` | The invariants and the map that every agent session reads first | — |
| `.mcp.json` | The project MCP servers. Keep every secret in an environment variable, never in the file | `/mcp` in a Claude Code session |

A rule change touches two places: the text in `standards/guidelines/` or in the `guidelines/`
folder of the Stack, and the value in `standards/checks/` (the commit check) or in the `checks/`
folder of the Stack. A rule with a check tag gets its check in the same change.

## Approve your standards

The starter owner approved the standards for the starter, not for your company. Review the
rules, and change the ones that do not fit. Then set the `Status:` line of
`standards/GUIDELINES.md` to your own approval and its date. That line is the only status of the
standards.

The file header check is opt-in, because a header text belongs to an organization. To use it, set
`FILE_HEADER` in a project's `service.env` (`stacks/<stack>/checks/README.md`).

## Rules that bind the starter only

Two `AGENTS.md` invariants keep the starter neutral. Your copy can keep them or remove them:

- **Invariant 5, English only.** Write your copy in the language of your team.
- **Invariant 6, No employer content.** Your copy can name your company, its hosts, and its own
  standards.

All other invariants keep the workspace working. Keep them.

## Remove a Stack

A copy keeps only the Stacks of its services. To remove a Stack that no service of your copy
uses, first run `bash scripts/check-stacks.sh`. When it passes, no file outside the folder names
the Stack, so no other file needs it (a decision record can still name it: it records the past).
Then delete the folder `stacks/<stack>/`, remove its tools from the CI
(`.github/workflows/test.yml`), and run the tests of `README.md`, step 5.
