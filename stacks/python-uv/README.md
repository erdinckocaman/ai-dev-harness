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
the test tool (pytest) are not in the list: the Stack pins ruff in its `checks/` folder, and the
lock file of the service pins pytest. `build` installs both.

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
| `scripts/` | The operations |
| `GUIDELINES.md` | The routing table of the rules of this Stack |
| `guidelines/` | The sample rules of this Stack |
| `gate-routes.txt` | The routes of this Stack for the standards gate |
| `CODEBASE-NOTES.md` | The codebase map notes |
| `sample/` | The sample repository, a small library, and its `service.env` |
| `tests/` | The tests of this Stack, through the entry points: `for test in tests/test-*.sh; do bash "$test"; done` |
