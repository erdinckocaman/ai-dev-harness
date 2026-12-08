# checks/ — the check of this Stack

The operation `check` of this Stack (`../scripts/check.sh`) runs four checks against the source
repository, from the workspace, with no change to the service's `pom.xml`. The neutral entry
point `kit/scripts/check.sh` calls it after the commit check of the harness core
(`../../CONTRACT.md`, "`check`"). Run `kit/scripts/build.sh` first: `build` compiles the
service and builds the check tools, and `check` never builds.

| Check | What it reads | Rules | Values in |
|---|---|---|---|
| Checkstyle | `src/main/java` and `src/test/java` of every module (`target/` is skipped) | `stack-check` rules: JAVA-1 to JAVA-8, JAVA-10 to JAVA-13, JAVA-20, ERR-3, TEST-8 to TEST-10 (test sources only) | `checkstyle.xml` |
| ArchUnit | `target/classes` of every module that has `src/main/java` | `stack-check` rules: STRUCT-1 to STRUCT-4, JAVA-16, JAVA-21, REST-4, REST-10, ERR-1, ERR-7, ERR-14, TIME-1, TIME-4, TIME-6, DB-21 | `architecture.properties` (layers, allowed uses, annotation placement, the layers that STRUCT-3, ERR-7 and DB-21 name) |
| Migration check | The files that the branch adds, changes, renames or deletes since `origin/<DEFAULT_BRANCH>`, in the working tree, untracked files included | `stack-check` rules: DB-11, DB-12 | `migration.conf` |
| File header | Every Java source; only when `service.env` sets `FILE_HEADER` | — (opt-in per project) | The `FILE_HEADER` file |

Each finding is one line that starts with the rule ID:

```
JAVA-1  src/main/java/com/example/orders/service/OrderService.java:14: Line is longer than 120 characters (found 144).
DB-11  src/main/resources/db/migration/V2__AddIndex.sql: a migration is named V<yyyyMMddHHmm>__<snake_case>.sql
```

The file header check has no rule ID, because the standards have no header rule: its lines start
with `HEADER`.

**The precondition comes first.** When a module has no `target/classes`, a main source is newer
than its class file (stale classes), or the check tools are not built or are stale, no check
runs: `check` exits `3` with a reason that names `build.sh`. After that, a check that cannot
run is reported by name with the reason, and never counts as passed: no JDK that meets the pin
of `TOOLCHAIN`, no `origin/<DEFAULT_BRANCH>` (run `git fetch origin`), or no
`@SpringBootApplication` class (the base package of the layers is its package).

- **The values live here.** A limit, a pattern or a layer is in one file of this folder; change
  it there, not in the script. A rule change also changes the guideline text in
  `../guidelines/` (`standards/GUIDELINES.md`, "Changing the standards").
- **The tool versions live in `tools/pom.xml`.** `tools/` is a Maven module of the workspace:
  the ArchUnit rules (`dev.aidevharness.checks`) and the classpath of both tools. `build` builds
  it when it is not built, or when a file of it is newer than its build
  (`../scripts/lib/check-tools.sh`). The dependencies are downloaded once; the build goes to
  `tools/target/`, which git ignores.
- **Why the Checkstyle CLI, and not the Maven plugin.** `mvn checkstyle:check` on the service
  would run inside the service's build: it merges with a plugin configuration that the service
  may already have, and it uses the plugin's default Checkstyle version, which is too old for
  current Java syntax. The CLI on the module's classpath runs a pinned Checkstyle, on exactly
  the source folders it is given, without the service's build.
- **The working tree counts.** The migration check reads the files as they are now, so you can
  run `check.sh` before you commit. The kit helpers `changes_files` and `changes_old_files`
  list the changed files: the Stack holds no git logic of its own.
- **The file header is opt-in.** The standards have no header rule, because a header text
  belongs to an organization. Put the header lines in a file (for example
  `projects/<name>/file-header.txt`) and set `FILE_HEADER=file-header.txt`. The check compares
  the first lines of each Java source with the file, character for character.
- **The test.** `../tests/test-check.sh` builds a small Spring-Boot-shaped repository in a temp
  folder (compiled with `javac` against annotation stubs), seeds one violation per case, and
  asserts the exit status and the rule ID through `kit/scripts/check.sh`. It first runs
  `build.sh` on a copy of the sample, which builds the check tools. It takes about 30 seconds
  after the first build.
