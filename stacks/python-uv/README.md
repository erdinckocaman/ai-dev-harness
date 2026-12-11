# The Stack `python-uv`

A service of this Stack is a Python library or a Python command-line tool, with uv as the build
tool. The kit calls the operations of this Stack through its neutral entry points in
`kit/scripts/` (`../CONTRACT.md`). This file states what belongs to this Stack: the service
shape, the key of `service.env`, the toolchain, and where each operation differs from the
contract text.

**This Stack is minimal on purpose.** It proves the Stack contract with a second kind of
service, and it serves small Python tools. It has no `start` and no `stop`: a library has no
HTTP contract, and the close-out of a change has two obligations, not three
(`../../kit/WORKFLOW.md`). Its rules are a sample, not the Python guidelines of a company:
replace them with the rules of your copy (see "The rules").

## The service shape

- One Python project, with a `pyproject.toml` at the root of the repository. A uv workspace of
  more than one project is not the shape.
- A `uv.lock` that git tracks. The operations make the environment from the lock file only.
- A static version in strict `MAJOR.MINOR.PATCH` form: `version` in the table `[project]`, not
  in `project.dynamic`.
- Tests that pytest runs, with pytest in a dependency group that uv installs by default: the
  group `dev`, or a group of `tool.uv.default-groups`.
- The environment folder `.venv/` at the root, ignored by git.

`detect` (`scripts/detect.sh`) accepts each repository with a `pyproject.toml` at its root.
Where the repository does not fit the shape, it gives a finding, and `new-project` records the
finding in "Known limits" of the project `AGENTS.md`. `detect` needs no tool of the toolchain:
it reads `pyproject.toml` with awk, and asks git if `.venv/` is ignored. Thus `new-project`
selects a Stack also on a machine that has only the toolchain of another Stack.

## The key of `service.env`

The manifest lists this key in `SERVICE_ENV_KEYS`. The common keys `STACK`, `SOURCE_REPO` and
`DEFAULT_BRANCH` are in `kit/scripts/README.md`, section "`service.env`".
`sample/service.env` is the example.

| Key | Value | Read by |
|---|---|---|
| `PACKAGE_NAME` | The name of the project: `name` in the table `[project]` of `pyproject.toml` | `version`: finds the entry of the project in `uv.lock`. It also names the service |

## The toolchain

`TOOLCHAIN` in `manifest.env` pins the Python interpreter and uv. The check tool (ruff) and
the test tool (pytest) are not in the list: the Stack pins ruff in `checks/requirements.txt`,
and the lock file of the service pins pytest. `build` installs both.

**The lookup of the tools** is the same on Linux and macOS (`scripts/lib/toolchain.sh`):

- **uv** is the `uv` on `PATH`.
- **The interpreter** is the one that uv finds for the pin of the manifest: first the
  interpreters that uv manages, then the interpreters on `PATH` (`uv python find --system`).
- **No operation downloads an interpreter.** The scripts set `UV_PYTHON_DOWNLOADS=never` and
  give uv `--no-python-downloads`. To get the interpreter of the pin, run
  `uv python install <pin>` one time.
- A missing tool, and a tool that does not meet its pin, are "could not run": exit `3`. The
  output of `build` names the uv, the interpreter and the check tool that it used.
- The scripts ignore each variable of uv in the environment of the caller that changes the
  interpreter, the place of the environment, or what uv installs. `scripts/lib/toolchain.sh`
  unsets `UV_PYTHON`, `UV_SYSTEM_PYTHON`, `UV_MANAGED_PYTHON`, `UV_NO_MANAGED_PYTHON`,
  `VIRTUAL_ENV`, `UV_PROJECT`, `UV_PROJECT_ENVIRONMENT`, `UV_WORKING_DIR`, `UV_FROZEN`,
  `UV_LOCKED`, `UV_NO_SYNC`, `UV_NO_DEV`, `UV_NO_DEFAULT_GROUPS`, `UV_NO_EDITABLE`,
  `UV_NO_INSTALL_PROJECT` and `UV_NO_INSTALL_LOCAL`, and sets `UV_PYTHON_DOWNLOADS=never`.
  `scripts/test.sh` also unsets `PYTEST_ADDOPTS`.

## The build output

`build` runs `uv sync --locked`: it makes the environment of the service, `.venv/` at the
root of the repository, from `uv.lock`, with the project in editable mode and the default
dependency groups. `--locked` never writes `uv.lock`: when `uv.lock` does not match
`pyproject.toml`, `build` fails (exit `1`), and you run `uv lock` yourself. `build` then
makes the environment of the check tool, `checks/env/` in this folder (git ignores it), when it
is not current. `build` makes no distribution file: no wheel and no source archive.

- **The build output** is the environment of the service and the environment of the check tool.
- **It is stale when `pyproject.toml` or `uv.lock` changed after the last build.** `build`
  records their checksums, and `TOOLCHAIN`, in `.venv/ms-kit-build.record`
  (`scripts/lib/build-output.sh`). A change of a source file does not make the build output
  stale: the project is installed in editable mode, and `check` reads the sources.
- **`test` and `check` never build.** With no build output, or with stale build output, they
  exit `3` and name `build.sh`.
- **The first build needs the network,** or a cache of uv that holds the packages: uv gets the
  packages of `uv.lock`, the build backend of the project, and the check tool.

## The operations

The header of each script in `scripts/` states its arguments and its steps. The sections below
give the details of `test`, `check` and `version`.

| Operation | What it runs | Where it differs from the contract default |
|---|---|---|
| `detect` | awk on `pyproject.toml`, and `git check-ignore` for `.venv/` | Needs no tool of `TOOLCHAIN` |
| `build` | `uv sync --locked`, then the environment of ruff in `checks/env/` when it is not current | No `uv.lock` is exit `3`, as no `pyproject.toml` is. A `uv.lock` that does not match `pyproject.toml` is exit `1`. No distribution file |
| `test` | `.venv/bin/pytest` with an XML report | Requires the build output: it does not build. A selector is a pytest node ID; a selector that starts with `-` or `@` is exit `2`. An internal error of pytest, and a usage error of pytest that no selector causes, are exit `3` |
| `check` | ruff, with `checks/ruff.toml` and the codes of `checks/rule-ids.txt` | A changed source file does not make the build output stale. A code with no rule ID, and a repository with no Python source, are exit `3` |
| `version` | `scripts/lib/version.py` with the interpreter of the pin; no uv command | Two version files: `pyproject.toml` and the entry of the project in `uv.lock`. The self-check reads the version fields, not a text search |
| `start`, `stop` | Not supplied | `run-local.sh` exits `2`: the Stack has no `start`. A project folder of this Stack has no `acceptance-tests/` |

## The operation `test`

`test` runs pytest in the environment of the service: `.venv/bin/pytest`, at the root of the
repository, with an XML report. **`test` does not build.** With no build output, or with stale
build output, it exits `3` and names `build.sh`. It never runs `uv sync` or `uv run`, and
it never changes the environment. A changed source file needs no new build.

- **A selector is a pytest node ID:** a path in the repository, relative to its root, with an
  optional test name after `::`: `tests/test_text.py`, `tests/test_text.py::test_slug`,
  `tests/test_text.py::TestSlug::test_empty`. Give one selector for each argument. With no
  selector, pytest runs the full suite that the configuration of the service states.
- **A selector that starts with `-` or `@` is a usage error,** exit `2`. pytest reads an
  option also after `--`, and reads a file of arguments for `@<file>`. Thus no option of the
  caller reaches pytest. `PYTEST_ADDOPTS` of the caller has no effect.
- **The configuration of pytest in the repository stays in effect** (`pytest.ini`,
  `[tool.pytest]` of `pyproject.toml`, `conftest.py`): it belongs to the service. Only
  `check` ignores the configuration of the repository.
- **The totals come from the XML report.** The total line counts the skipped tests in `tests`
  and in `skipped`. A failed test, a collection error (for example an import error), and zero
  tests (a selector with no match, a run where each test is skipped) are a failure, exit `1`.
  An internal error of pytest is "could not run", exit `3`.
- **A usage error of pytest (pytest exit `4`).** pytest gives exit `4` for a selector with no
  match or a path that does not exist: that is a failure with zero tests, exit `1`. pytest gives
  the same exit `4` for a usage error that no selector causes: a wrong option or value in the
  configuration of pytest of the service, a plugin that cannot be found, or a `conftest.py` that
  does not import (pytest puts it with the usage errors). That is "could not run", exit `3`.
  `test` tells the two apart with no text of pytest: with no selector, each exit `4` is exit
  `3`; with no XML report, the run stopped before pytest read the selectors, so exit `3`.
  **The limit:** with a selector and a report, a usage error of the configuration that pytest
  finds after the start of the run (for example a wrong `-k` expression in `addopts`) looks
  the same as a selector with no match. `test` reads it as a selector with no match, exit `1`:
  the safer reading, because it is never a pass. The lines of pytest above the total line give
  the cause.

## The operation `check`

`check` runs ruff on the sources of the service, with the values of this Stack only
(`checks/README.md`):

- **The sources** are the Python files (`*.py`, `*.pyi`) of the repository, from its root, except
  the folders of the default exclude list of ruff. The environment `.venv/` is never a source.
  An ignore file of the repository (`.gitignore`, `.ignore`, `.git/info/exclude`) has no
  effect: it could hide a source. `check` reads each source, not only the changed files.
- **No source is "could not run",** exit `3`, with the reason "no Python source". ruff itself
  passes when it finds no file; `check` does not.
- **The values** are `checks/ruff.toml` and the table `checks/rule-ids.txt`, which maps each
  enabled code of ruff to one rule ID. A configuration of ruff in the repository and a
  suppression comment in a source file have no effect. **A service that must deviate from a rule
  records an ADR with the rule ID.**
- **Each finding** is one line: the rule ID, two spaces, the place, the reason. A code with no
  rule ID in the table (a file that ruff cannot parse) is "could not run", not a pass.
- **`check` never builds.** With no build output or with stale build output, it exits `3` and
  names `build.sh`. A changed source file needs no new build.

## The operation `version`

A service of this Stack holds its version in two files: `version` in the table `[project]` of
`pyproject.toml`, and the version of the entry of the project in `uv.lock`.
`kit/scripts/set-version.sh` reads, sets and bumps it with `scripts/version.sh`:

- **`read`** prints the static version of `pyproject.toml`. A version in `project.dynamic`,
  or no version, is "could not run", exit `3`.
- **`set`** writes the version in `pyproject.toml` and in the entry of the project in
  `uv.lock`. It finds the entry with `PACKAGE_NAME`, normalized as `uv.lock` writes it (lower
  case, each run of `-`, `_` and `.` is one `-`). It also corrects a `uv.lock` that drifted
  from `pyproject.toml`. It changes only the version line of each file: no dependency version
  changes. When a file cannot take the version (no `uv.lock`, no entry of `PACKAGE_NAME`),
  `set` changes no file and exits `3`.
- Both acts read the files with the interpreter of the pin (`scripts/lib/version.py`), and
  they do not run uv. `uv version` locks again, and with an empty cache of uv that needs the
  network. Thus `set` needs no network, and it does not change the environment of the service.
- **After a `set`, the build output is stale:** `pyproject.toml` changed. `test` and `check`
  exit `3` until you run `build.sh` again. `build` accepts the `uv.lock` that `set` wrote.

## The choices of this Stack

The contract leaves these points to a Stack. This Stack made these choices:

- **The name is `python-uv`:** one language and one build tool. Another build tool for Python is
  another Stack.
- **The check tool belongs to the Stack, and the test tool belongs to the service.** The Stack
  pins ruff in `checks/requirements.txt`. The `uv.lock` of the service pins pytest.
- **Only `pyproject.toml` and `uv.lock` make the build output stale,** and a new `TOOLCHAIN`.
  A source change does not: the project is installed in editable mode.
- **`test` requires the build output.** It never runs `uv sync`, so a test run never changes
  the environment.
- **A suppression comment has no effect on `check`.** A deviation from a rule is an ADR with the
  rule ID.
- **No `start` and no `stop`.** A service of this Stack is a library or a command-line tool,
  with no HTTP contract.
- **Out of the shape:** a uv workspace of more than one project, a version that the build
  computes, a type check, a format check and a distribution file.

## The rules

`guidelines/python-coding-conventions.md` holds five sample rules, PY-1 to PY-5. Three have the
tag `stack-check`, and ruff checks them. Two have the tag `review`. `GUIDELINES.md` is the
routing table, and `gate-routes.txt` gives the standards gate the paths: each `.py` file,
`pyproject.toml` and `uv.lock` route to the guideline, and a test file of pytest (`test_*.py`,
`*_test.py`, `conftest.py`) also routes to the two test guidelines of the common tree.

The rules are a sample. They show the shape of the rules of a Stack and prove its check; they
are not the Python guidelines of a company. The owner of a copy replaces them with the rules of
the copy, in this folder only: the guidelines, `GUIDELINES.md`, `gate-routes.txt` and the values
in `checks/`. A missing rule is not a permission. A service that must deviate from a rule records
an ADR with the rule ID.

## The folder

| Path | What it is |
|---|---|
| `manifest.env` | The manifest (`../CONTRACT.md`, "The manifest") |
| `scripts/` | The operations; `scripts/lib/` holds the lookup of the tools, the record of the build output, the check tool, the reader of the XML report of pytest and the files of `version` |
| `GUIDELINES.md` | The routing table of the rules of this Stack |
| `guidelines/` | The sample rules of this Stack |
| `checks/` | The values of the check: `requirements.txt` pins the check tool, `ruff.toml` configures it, `rule-ids.txt` maps its codes to the rule IDs. `checks/env/` is its environment, which `build` makes and git ignores |
| `gate-routes.txt` | The routes of this Stack for the standards gate |
| `CODEBASE-NOTES.md` | The codebase map notes |
| `sample/` | `repo/`, the sample repository, a small library; `service.env`, its `service.env`; `conformance.env`, the values of the sample for the conformance test (`TEST_SELECTOR`, `CHECK_RULE`); `violation/`, the seeded violation of PY-2 |
| `tests/` | The tests of this Stack, through the entry points: `for test in tests/test-*.sh; do bash "$test"; done` |
