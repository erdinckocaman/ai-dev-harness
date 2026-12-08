# Updating a copy made before the Stack contract

The Stack contract (ADR-0007) is one breaking change of the starter. A copy made before it gets
no migration tool (ADR-0006): you take the change by hand, with the steps on this page. Do all
the steps in one sitting. Between step 1 and step 3, the old kit scripts refuse the new key, and
the new standards gate blocks each edit of a service with no `STACK`.

Before the change, the copy had one service shape: Spring Boot services on a Maven reactor. That
shape is now the first Stack of the starter. Get a clone of the starter at the change, and keep
it beside your copy: the steps copy files from it.

## 1. Add `STACK` to each `service.env`

Add this line to the `service.env` of each project folder, `projects/<name>/service.env`:

```
STACK=spring-boot-maven
```

On this page, `<stack>` is that value: `stacks/<stack>/` is the folder of the Stack.

- The keys of the Stack keep their names: `SERVICE_NAME`, `SERVICE_PORT`, `CONTAINER_MODULE`,
  `MAIN_CLASS`, `HELM_CHART`, `ROOT_ARTIFACT_ID` and `FILE_HEADER`. The key set is still closed.
- One key is new and optional: `HEALTH_PATH`, the path of the health probe of `run-local.sh`.
  Set `HEALTH_PATH=/actuator/health` when the service has the Spring Boot Actuator. With no
  value, any HTTP response on `/` counts as "the service answers".

## 2. Take the new files of the starter

Copy these folders and files from the starter into your copy. They are new, or you did not
change them in your copy:

- the Stack folder `stacks/<stack>/`, and `stacks/CONTRACT.md` and `stacks/test-conformance.sh`;
- `kit/scripts/` (the entry points, the helpers in `lib/` and the tests);
- `hooks/standards-gate.sh` and `hooks/test-standards-gate.sh`;
- `scripts/check-skills.sh`, `scripts/check-stacks.sh` and their tests;
- `standards/check-routes.sh` and `standards/test-check-routes.sh`;
- `kit/WORKFLOW.md`, `kit/regenerating-codebase.md` and the five skills that changed:
  `codebase-map`, `implement`, `new-project`, `run-acceptance-tests` and `set-version`;
- the documents: `AGENTS.md`, `README.md`, `kit/README.md`, `kit/scripts/README.md`,
  `kit/acceptance-tests/`, `docs/customizing.md`, `docs/adr/` and this page;
- `.github/workflows/test.yml`, and the line `projects/*/.run/` of `.gitignore`; remove the line
  `kit/checks/target/` of `.gitignore`.

When you changed one of these files in your copy, compare your file with the starter file, and
apply your change again to the new file.

Delete the files that the change removed or moved out of the common tree:

- `kit/scripts/mvn-test.sh`, `kit/scripts/lib/pom.sh` and `kit/checks/`;
- `standards/checks/checkstyle.xml` and `standards/checks/architecture.properties`;
- `standards/guidelines/java-coding-conventions.md`, `project-structure.md`,
  `integration-testing.md`, `time-and-time-zones.md` and `database-and-flyway.md`: their rules
  are now in the Stack folder, or in `standards/guidelines/database-and-migrations.md`. A rule
  ID may occur in one file only, so `standards/check-routes.sh` fails while an old file stays;
- `kit/examples/projects/sample-service/service.env`.

First keep a copy of each file that you changed: step 3 moves your changes to the new place.
The table of step 3 says where the content of each file went.

## 3. Move your own changes: each old file and its new place

Your copy can hold its own changes of the standards, the routes and the check values. Take the
new file of the starter, then move each of your changes to the new place of its rule or value.

### The guideline files

Each rule keeps its rule ID. A rule lives in exactly one file, so search for the rule ID to find
its new place. A path that starts with `stacks/<stack>/` is in the Stack folder.

| Old file | New place, whole |
|---|---|
| `standards/guidelines/core-principles.md` | `standards/guidelines/core-principles.md`: CORE-1 to CORE-14, CORE-16, CORE-17 |
| `standards/guidelines/java-coding-conventions.md` | `stacks/<stack>/guidelines/java-coding-conventions.md`: JAVA-1 to JAVA-27 |
| `standards/guidelines/project-structure.md` | `stacks/<stack>/guidelines/project-structure.md`: STRUCT-1 to STRUCT-13 |
| `standards/guidelines/integration-testing.md` | `stacks/<stack>/guidelines/integration-testing.md`: IT-1 to IT-12 |
| `standards/guidelines/time-and-time-zones.md` | `stacks/<stack>/guidelines/time-and-time-zones.md`: TIME-1 to TIME-12 |

Five files are split. Their common part stays in `standards/guidelines/`, and their Stack part
is in `stacks/<stack>/guidelines/`. The common part of `database-and-flyway.md` has a new name,
`database-and-migrations.md`, because the common tree names no tool.

| Old file | Common part, `standards/guidelines/` | Stack part, `stacks/<stack>/guidelines/` |
|---|---|---|
| `testing-strategy.md` | `testing-strategy.md`: TEST-1 to TEST-3, TEST-5, TEST-12 to TEST-14 | `testing-strategy.md`: TEST-4, TEST-6 to TEST-11 |
| `unit-testing.md` | `unit-testing.md`: UNIT-3 to UNIT-5, UNIT-7 to UNIT-9 | `unit-testing.md`: UNIT-1, UNIT-2, UNIT-6 |
| `rest-api.md` | `rest-api.md`: REST-1 to REST-3, REST-5 to REST-9, REST-15, REST-16, REST-18 | `rest-api.md`: REST-4, REST-10 to REST-14, REST-17 |
| `error-handling-and-logging.md` | `error-handling-and-logging.md`: ERR-4, ERR-5, ERR-8, ERR-10 to ERR-13, ERR-17 to ERR-19, ERR-21 | `error-handling-and-logging.md`: ERR-1 to ERR-3, ERR-6, ERR-7, ERR-9, ERR-14 to ERR-16, ERR-20 |
| `database-and-flyway.md` | `database-and-migrations.md`: DB-1 to DB-10, DB-13 to DB-15, DB-22, DB-23 | `database-and-flyway.md`: DB-11, DB-12, DB-16 to DB-21, DB-24 |

Five rules of the common tree have a neutral text now: CORE-5, TEST-12, UNIT-4, DB-9 and
DB-22. Their demand did not change.

### The routing tables and the gate routes

| Old file | New place |
|---|---|
| `standards/GUIDELINES.md` | The common rows stay in `standards/GUIDELINES.md`. The rows of the Stack (Java code, project structure, time, and the Stack files of the split topics) are in `stacks/<stack>/GUIDELINES.md`. A path in the Stack table starts at the Stack folder |
| `standards/gate-routes.txt` | The two `*` rows stay in `standards/gate-routes.txt`. Each other row is in `stacks/<stack>/gate-routes.txt`. A new `*` row of the Stack requires `stacks/<stack>/GUIDELINES.md` for each edit |

**Each guideline path in a route file now starts at the harness root.** The old
`guidelines/core-principles.md` is now `standards/guidelines/core-principles.md`, and a guideline
of the Stack is `stacks/<stack>/guidelines/<name>.md`. A row of your own that only a service of
the Stack needs goes into the route file of the Stack.

### The check values, the check tools and the scripts

| Old file | New place |
|---|---|
| `standards/checks/checkstyle.xml` | `stacks/<stack>/checks/checkstyle.xml` |
| `standards/checks/architecture.properties` | `stacks/<stack>/checks/architecture.properties` |
| `standards/checks/commit-check.conf` | Stays, with the values of CORE-11 to CORE-14 only. `MIGRATION_DIR` and `MIGRATION_NAME` (DB-11, DB-12) are in `stacks/<stack>/checks/migration.conf` |
| `kit/checks/` (the ArchUnit module) | `stacks/<stack>/checks/tools/` |
| `kit/scripts/lib/pom.sh` | `stacks/<stack>/scripts/lib/pom.sh` |
| `kit/scripts/mvn-test.sh` | `kit/scripts/test.sh`, which calls `stacks/<stack>/scripts/test.sh` |
| `kit/scripts/check.sh` | `kit/scripts/check.sh` keeps the commit check. Checkstyle, ArchUnit, the migration check and the file header check are in `stacks/<stack>/scripts/check.sh` |
| `kit/scripts/run-local.sh` | `kit/scripts/run-local.sh`, which calls `stacks/<stack>/scripts/start.sh` and `stop.sh` |
| `kit/scripts/set-version.sh` | `kit/scripts/set-version.sh` keeps the forms and the bump; `stacks/<stack>/scripts/version.sh` reads and writes the files |
| `kit/scripts/test-check.sh` | `kit/scripts/test-check.sh` tests the commit check; the rule tests of the Stack are in `stacks/<stack>/tests/test-check.sh` |
| `kit/examples/projects/sample-service/service.env` | `stacks/<stack>/sample/service.env`, the example of the Stack |
| The inspection step and the examples of `kit/regenerating-codebase.md` | `stacks/<stack>/CODEBASE-NOTES.md` |
| `.gitignore`: `kit/checks/target/` | `stacks/<stack>/checks/tools/.gitignore` |

## 4. Rename the check tags

There are three tags now, and none names a tool:

| Old tag | New tag |
|---|---|
| `checkstyle` | `stack-check` |
| `archunit` | `stack-check` |
| `commit-check` on DB-11 and DB-12 | `stack-check`: the migration check moved into the Stack |
| `commit-check` on CORE-11 to CORE-14 | `commit-check`, no change |
| `review` | `review`, no change |

A rule of your own in the common tree has `commit-check` or `review`. A rule of your own with a
tool tag goes into the Stack, with `stack-check`.

## 5. Use the new script names

| Before | Now |
|---|---|
| `mvn-test.sh --project <name> <module> <Class>...` | `test.sh --project <name> [<selector>...]`. With no selector it runs the full suite. A selector is `<Class>[#<method>]`; there is no module argument and no `--am`: the run covers the whole reactor |
| `mvn-test.sh` exit `3` when no test ran | `test.sh` exit `1`: zero tests is a failure |
| — | `build.sh --project <name>`, new. Run it before `check.sh`: `check.sh` never builds, and exits `3` with no build output |
| `run-local.sh` holds the terminal while the service runs | `run-local.sh` returns when the health probe answers. The service runs in the background until `run-local.sh --stop`. `--env` and `--profile` still work; `--timeout <seconds>` is new |
| `MS_KIT_JDK` | Removed. `TOOLCHAIN` in `stacks/<stack>/manifest.env` pins the JDK and Maven |

Search your project folders and your own skills for the old names, and change them:

```bash
grep -rnE -e 'mvn-test\.sh|MS_KIT_JDK|kit/checks|standards/checks/(checkstyle|architecture)' \
  -e 'standards/guidelines/(java-coding-conventions|project-structure|integration-testing)' \
  -e 'standards/guidelines/(time-and-time-zones|database-and-flyway)' projects .agents
```

## 6. Run the checks

Run each command from the root of your copy. Each data check ends with `OK`, and each test ends
with its pass and fail count:

```bash
bash scripts/check-skills.sh
bash scripts/check-stacks.sh
bash standards/check-routes.sh
bash hooks/test-standards-gate.sh
bash kit/scripts/test-dispatch.sh
bash kit/scripts/test-check.sh
bash stacks/test-conformance.sh
```

Then, for each project folder, run each kit script once:

```bash
kit/scripts/build.sh --project <name>
kit/scripts/test.sh --project <name>
kit/scripts/check.sh --project <name>
kit/scripts/set-version.sh --project <name>
kit/scripts/run-local.sh --project <name>
kit/scripts/run-local.sh --project <name> --stop
```

Last, check the gate. In a Claude Code session at the root of your copy, ask the agent to edit a
source file of each service. The gate must block the edit, and name the common guidelines and the
guidelines of `stacks/<stack>/`. After the agent reads them, the same edit goes through.
