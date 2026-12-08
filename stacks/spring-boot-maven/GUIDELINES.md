# Coding standards of this Stack — routing table

This file is the routing table of the rules of the Stack `spring-boot-maven`: services in Java,
built with Spring Boot on a Maven reactor. Read it after the common routing table,
`standards/GUIDELINES.md`. The common table holds the rules for every service, the meaning of
the check tags, and the `Status:` line, which is also the status of the rules of this Stack.
This file does not hold rules.

- **Paths.** A guideline path in the table below starts at this Stack folder:
  `guidelines/rest-api.md` is the file `stacks/spring-boot-maven/guidelines/rest-api.md`. A
  path that starts with `standards/` is a file of the common tree.
- **The gate.** `gate-routes.txt` in this folder lists the routes of this Stack. The standards
  gate applies them, with the common routes, to each edit in a service of this Stack.

## The checks of this Stack

A rule of this Stack has the tag `stack-check` or `review`. The check of this Stack runs three
tools for the `stack-check` rules. `checks/README.md` lists the rule IDs of each tool, and each
guideline names the tool of its rules.

| Tool | What it reads | Values in |
|---|---|---|
| Checkstyle | The Java sources of every module, main and test | `checks/checkstyle.xml` |
| ArchUnit, from the module `checks/tools/` | The compiled production classes | `checks/architecture.properties` |
| The migration check | The Flyway migrations that the branch adds, changes, renames or deletes | `checks/migration.conf` |

Run `kit/scripts/build.sh`, then `kit/scripts/check.sh`. The check never builds.

## When → Read

| When | Read |
|---|---|
| Writing or reviewing any Java code | `guidelines/java-coding-conventions.md` |
| Adding a class, a package, a module or a dependency; editing `pom.xml` or `application*.yml` | `guidelines/project-structure.md` |
| Writing, moving or deleting a test | `guidelines/testing-strategy.md`, then `guidelines/unit-testing.md` or `guidelines/integration-testing.md` for the kind of test |
| Adding or changing an HTTP endpoint, a request or response type, or a status code | `guidelines/rest-api.md` — review entry point: its "Review checklist" section |
| Throwing, catching or mapping an exception; adding a log line; calling another service | `guidelines/error-handling-and-logging.md` |
| Creating, parsing, storing or returning a date, a time or a timestamp; calling `now()`; picking a time zone | `guidelines/time-and-time-zones.md` |
| Writing SQL, a Flyway migration, a JPA entity or a repository query | `guidelines/database-and-flyway.md` |

A row of this table adds to the row of the common table with the same trigger: read the files of
both layers. When a row names a file, read the whole file.

## Changing the rules of this Stack

Follow `standards/GUIDELINES.md`, "Changing the standards". The values of the checks of this
Stack live in `checks/`. Run the tests in `tests/` after a change there, and
`bash standards/check-routes.sh` after a change of a guideline, of this table or of
`gate-routes.txt`.
