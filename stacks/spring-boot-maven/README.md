# The Stack `spring-boot-maven`

A service of this Stack is written in Java, built with Spring Boot, on a Maven reactor. The kit
calls the operations of this Stack through its neutral entry points in `kit/scripts/`
(`../CONTRACT.md`). This file states what belongs to this Stack: the service shape, the keys of
`service.env`, the toolchain, and where each operation differs from the contract text.

## The service shape

- A Maven reactor with one `*-container` module that starts the application, or one module.
- An optional Helm chart in `k8s/helm/<chart>/`.
- Strict `MAJOR.MINOR.PATCH` versions.

`detect` (`scripts/detect.sh`) accepts each repository with a root `pom.xml`. Where the
repository does not fit the shape, it gives a finding, and `new-project` records the finding in
"Known limits" of the project `AGENTS.md`. Extend a script of this Stack when real work needs it.

## The keys of `service.env`

The manifest lists these keys in `SERVICE_ENV_KEYS`. The common keys `STACK`, `SOURCE_REPO` and
`DEFAULT_BRANCH` are in `kit/scripts/README.md`, section "`service.env`".
`sample/service.env` is the example.

| Key | Value | Read by |
|---|---|---|
| `SERVICE_NAME` | The container module name without `-container`; the root `artifactId` for a single-module service | No script. It names the service |
| `SERVICE_PORT` | `server.port` of the container module | `start` and `stop`: the port of the port check, of the probe and of the stop, when `SERVER_PORT` is not set |
| `CONTAINER_MODULE` | The `*-container` module directory; `.` for a single-module service | `start`: the module that it launches |
| `MAIN_CLASS` | Simple name of the `@SpringBootApplication` class | No script. It names the class that `CONTAINER_MODULE` starts |
| `HEALTH_PATH` | Optional. The path of the health probe: `/actuator/health` when the service has the Actuator | `start`: the probe wants status `200` on it. Without the key, any HTTP response on `/` answers |
| `HELM_CHART` | The directory under `k8s/helm/` | No script. It records the chart whose `appVersion` `version` rewrites |
| `ROOT_ARTIFACT_ID` | `artifactId` of the root `pom.xml` | `version`: finds the root version |
| `FILE_HEADER` | Optional. A file with the lines that every Java source must start with; a relative path is relative to the project folder | `check`: the file header check. Without the key, the check is off |

## The toolchain

`TOOLCHAIN` in `manifest.env` pins the JDK and Maven. The JDK is the first of these that meets
the pin: `JAVA_HOME`, the `java` on `PATH`, and on macOS only `/usr/libexec/java_home`. Maven is
the `mvn` on `PATH` (`scripts/lib/toolchain.sh`). A missing tool, or a tool that does not meet
its pin, is "could not run", exit `3`.

## The operations

The header of each script in `scripts/` states its arguments and its steps.

| Operation | What it runs |
|---|---|
| `build` | `mvn clean install -DskipTests`, then the build of the check tools in `checks/tools/` when they are not current |
| `test` | No selector: `mvn verify`, the full suite. Selectors: `mvn test -Dtest=<filter>`. A selector is `<Class>[#<method>]`, for example `OrderTest`, `'OrderTest#cancel*'`, `Order*Test`. The totals come from the XML reports of the run |
| `check` | Checkstyle, the ArchUnit rules, the migration check (DB-11, DB-12) and the opt-in file header check (`checks/README.md`) |
| `version` | Reads the root version of the reactor; sets the version in each `pom.xml` and the `appVersion` of each Helm chart |
| `start`, `stop` | `mvn spring-boot:run` on `CONTAINER_MODULE`, in the background, with the arguments `--env <file>` (the developer env file: `$MS_KIT_ENV_FILE`, else `~/.ms-kit/local.env`) and `--profile <name>` |

Examples of the output:

```
test: passed: tests 12, failures 0, errors 0, skipped 1
STRUCT-2  layer domain may not use layer service (may use: domain): Method <...OrderNames.nameOf(...)> calls method <...OrderService.find(...)> in (OrderNames.java:8)
probe: http://127.0.0.1:8080/actuator/health 200
```

- **A failed start is found before the time limit.** With `spring-boot-devtools`, Maven prints
  `BUILD SUCCESS` even when the Spring context fails to start. `start` also reads the log for
  the failure banner of Spring, and exits `1` with the reason.
- **`stop`** stops the process group of `mvn spring-boot:run`, with the JVM that Maven forked.
- **A skipped test is not a pass.** A Testcontainers test skips without Docker, and the total line
  shows it.

## The folder

| Path | What it is |
|---|---|
| `manifest.env` | The manifest (`../CONTRACT.md`, "The manifest") |
| `scripts/` | The operations, and their helpers in `scripts/lib/` |
| `GUIDELINES.md`, `guidelines/` | The routing table and the rules of this Stack |
| `gate-routes.txt` | The routes of this Stack for the standards gate |
| `checks/` | The check tools and their values (`checks/README.md`) |
| `CODEBASE-NOTES.md` | The codebase map notes |
| `sample/` | The sample repository, its `service.env`, its conformance values and its seeded violation |
| `tests/` | The tests of this Stack, through the entry points: `for test in tests/test-*.sh; do bash "$test"; done` |
