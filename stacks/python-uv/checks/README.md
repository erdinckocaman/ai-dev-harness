# checks/ — the check of this Stack

The operation `check` of this Stack (`../scripts/check.sh`) runs one tool, ruff, on the sources
of the service, with the values of this folder only. The neutral entry point
`kit/scripts/check.sh` calls it after the commit check of the harness core
(`../../CONTRACT.md`, "`check`"). Run `kit/scripts/build.sh` first: `build` makes the
environment of the service and the environment of ruff, and `check` never builds.

| File | What it holds |
|---|---|
| `requirements.txt` | The pin of the check tool: `ruff==<version>`. `build` installs it in `env/` |
| `ruff.toml` | The configuration of ruff: the line limit of PY-1 and the files that ruff reads |
| `rule-ids.txt` | The table of the rule IDs: each code of ruff that the check enables, and its rule ID |
| `env/` | The environment of the check tool. `build` makes it, and git ignores it |

## The table of the rule IDs

`rule-ids.txt` maps each enabled code of ruff to exactly one rule ID of
`../guidelines/python-coding-conventions.md`. Each `stack-check` rule has one code or more:

| Code | Rule |
|---|---|
| E501 | PY-1 |
| F401, F841 | PY-2 |
| E722 | PY-3 |

The check enables exactly the codes of the table (`--select`), so the table is the one list of
the enabled codes. A finding with a code that the table does not hold is "could not run" (exit
`3`), not a silent pass. The case is a file that ruff cannot parse (`invalid-syntax`).

## What the check reads

**The sources** are the Python files (`*.py`, `*.pyi`) of the repository of the service, from its
root. ruff skips only the folders of its default exclude list, for example `.venv/`, `build/`
and `dist/`, and `ruff.toml` names `.venv/` too: the environment `.venv/` is never a source.
An ignore file of the repository (`.gitignore`, `.ignore`, `.git/info/exclude`) and the global
ignore file of git have no effect (`respect-gitignore = false`): they belong to the service,
and they could hide a source. A repository with no source is "could not run" (exit `3`), not a
silent pass: ruff itself passes when it finds no file. The check reads each source, also a file
that the branch does not change: no check of this Stack reads the changed files, and the Stack
holds no git logic.

**Only the values of this folder apply.** The check gives ruff `--config ruff.toml`, so a
configuration of ruff in the repository (`[tool.ruff]` in `pyproject.toml`, `ruff.toml`,
`.ruff.toml`, also in a subfolder) has no effect. It gives ruff `--ignore-noqa`, so a
suppression comment in a source file (`# noqa`, `# ruff: noqa`, `# ruff: disable[...]`) has no
effect. A service that must deviate from a rule records an ADR with the rule ID
(`standards/GUIDELINES.md`). ruff writes no cache into the repository (`--no-cache`).

## The output

Each finding is one line: the rule ID, two spaces, the place (`path:row:column`), the reason
with the code of ruff.

```
PY-2  src/text_tools/counting.py:3:8: `os` imported but unused (F401)
```

`../scripts/lib/check-ruff.py` runs ruff with the JSON report, and turns each finding into this
line. It runs with the interpreter of `env/`.

## The precondition comes first

With no build output, with stale build output (`pyproject.toml` or `uv.lock` changed after the
last build), or with an environment of ruff that is missing or not current, no check runs:
`check` exits `3`, and the reason names `build.sh`. A changed source file does not make the
build output stale: edit a source and run `check.sh` with no new build. ruff that ends
abnormally (exit `2`) is also exit `3`.

## Changing the check

- **A new rule** with the tag `stack-check`: add its codes to `rule-ids.txt`, in the same
  change as the rule text in `../guidelines/` (`standards/GUIDELINES.md`, "Changing the
  standards").
- **A limit:** change `ruff.toml` and the rule text.
- **A new version of ruff:** change `requirements.txt`, and run `build.sh`. A version can rename
  a code or change what it reports.
- Then run the tests in `../tests/`: `../tests/test-check.sh` seeds one violation for each
  `stack-check` rule.
