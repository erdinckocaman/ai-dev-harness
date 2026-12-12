# Customizing your copy

This repository is a starter. You make one copy of it, and then you own every file in the copy
(`docs/adr/0006-starter-copied-once.md`). The starter publishes releases, and you take a newer
release into your copy when you want (`docs/updating-from-the-starter.md`). At an update, a file
that you changed and that the starter changed too is merged, or comes to you as a conflict. "The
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
| `.github/workflows/test.yml` | The CI: each test script in a Linux job (in a container with only the tools of the harness core and the toolchain of each Stack) and a macOS job. The release job runs only in the starter (see "The release record and the release job") | Push, and see both jobs pass |
| `.agents/skills/<name>/` | The skill catalog. A new skill also needs its link `.claude/skills/<name>` → `../../.agents/skills/<name>` (`docs/adr/0004-skill-catalog-mirrored-by-symlink.md`). A callable skill is a part of the closed list ("Changes that break an unattended caller") | `bash scripts/check-skills.sh`, then `bash scripts/test-check-skills.sh`; for a callable skill, also `bash scripts/check-interface.sh` |
| `HARNESS_VERSION`, `docs/harness-interface.md` | The Harness version of the copy, and all that an unattended caller relies on (see "Changes that break an unattended caller") | `bash scripts/check-interface.sh` |
| `scripts/check-skills.sh` (`foreign_re`) | The names that a skill must not use. They come from the knowledge base that the starter's skills came from. Remove a name if your own skills need it | `bash scripts/test-check-skills.sh` |
| `kit/` | The neutral entry points, the workflow and the acceptance-test conventions, for every Stack (`kit/README.md`, ADR-0002, ADR-0007). They name no Stack and no build tool. The entry points are a part of the closed list ("Changes that break an unattended caller") | `bash kit/scripts/test-dispatch.sh`, `bash kit/scripts/test-check.sh`, then `bash .agents/skills/new-project/scripts/test-new-project.sh` and `bash scripts/check-stacks.sh` |
| `AGENTS.md` | The invariants and the map that every agent session reads first | — |
| `.mcp.json` | The project MCP servers. Keep every secret in an environment variable, never in the file | `/mcp` in a Claude Code session |

A rule change touches two places: the text in `standards/guidelines/` or in the `guidelines/`
folder of the Stack, and the value in `standards/checks/` (the commit check) or in the `checks/`
folder of the Stack. A rule with a check tag gets its check in the same change.

## Changes that break an unattended caller

An unattended caller is a program that starts an agent session in your copy with no person. It
reads the Harness version in `HARNESS_VERSION`, and it relies on each part of the closed list of
the interface document, `docs/harness-interface.md` ("What the Harness version covers"):

- the version file;
- the neutral entry points of the Stack contract: their names, arguments, result lines and exit
  statuses;
- the override `HARNESS_SOURCE_REPO` and the form of its value;
- the place of `service.env` and its common keys;
- the settings file that connects the standards gate, and the place of the gate script;
- the place and the form of the tracker files and of their `Status:` line;
- the callable skills: their names, their arguments and the fields of their results.

**A change of a part of this list breaks an unattended caller of your copy.** Examples: a new
argument of an entry point, another exit status, a renamed field of a result block, a callable
skill with another name, or `service.env` in another place. A change of a rule, a guideline or a
gate route does not break a caller. Before such a change, read the rule for a raise of the
Harness version. Its one home is the interface document, "When the Harness version goes up".

After such a change, run the interface check:

```bash
bash scripts/check-interface.sh
```

The check finds a version file of another form, a version pair in the interface document that
differs from the version file or from the contract version, and a callable skill with no
"Arguments" or "Result" section or with a missing field. It does not find a change of an entry
point, of the override or of a place: compare such a change with the interface document. After a
change of the check itself, run `bash scripts/test-check-interface.sh`.

## The release record and the release job

- **The release record `STARTER_RELEASE` is not a customization point.** It names the starter
  release that your copy is at, and it is the base of your next update. The update writes it.
  Never edit it by hand: a record that names another release makes the next update compare the
  wrong trees. The release check, `bash scripts/check-release.sh`, compares the record with the
  version file and the release notes.
- **The release job runs only in the starter.** The job `release` of
  `.github/workflows/test.yml` creates the tag and the GitHub release of each starter release.
  Its condition names the starter repository, so it never runs in your copy, and your copy gets no
  tag and no release that you did not make. Your copy can delete the job. Keep the top-level
  `permissions: contents: read`: it gives the test jobs only the read of the contents. After the
  deletion, a change of the starter in that file comes to you at an update as a merge or a
  conflict.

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
(`.github/workflows/test.yml`), and run the tests of `README.md`, step 5. An update from the
starter keeps the folder removed.
