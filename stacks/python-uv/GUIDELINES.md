# Coding standards of this Stack — routing table

This file is the routing table of the rules of the Stack `python-uv`: Python libraries and
command-line tools, built with uv. Read it after the common routing table,
`standards/GUIDELINES.md`. The common table holds the rules for every service, the meaning of
the check tags, and the `Status:` line, which is also the status of the rules of this Stack.
This file does not hold rules.

**The rules of this Stack are a sample.** They show the shape of the rules of a Stack, and they
prove the check of the Stack. They are not the Python guidelines of a company. The owner of a
copy replaces them with the rules of the copy: the guidelines, this table, `gate-routes.txt` and
the values in `checks/`, all in this folder. A missing rule is not a permission.

- **Paths.** A guideline path in the table below starts at this Stack folder:
  `guidelines/python-coding-conventions.md` is the file
  `stacks/python-uv/guidelines/python-coding-conventions.md`. A path that starts with
  `standards/` is a file of the common tree.
- **The gate.** `gate-routes.txt` in this folder lists the routes of this Stack. The standards
  gate applies them, with the common routes, to each edit in a service of this Stack.

## The checks of this Stack

A rule of this Stack has the tag `stack-check` or `review`. The check of this Stack runs one tool
for the `stack-check` rules.

| Tool | What it reads | Values in |
|---|---|---|
| ruff | The Python sources of the service | `checks/ruff.toml`; the rule ID of each code: `checks/rule-ids.txt` |

Run `kit/scripts/build.sh`, then `kit/scripts/check.sh`. The check never builds.

## When → Read

| When | Read |
|---|---|
| Writing or reviewing any Python code; editing `pyproject.toml` | `guidelines/python-coding-conventions.md` |
| Adding, removing or upgrading a dependency; editing `uv.lock` | `guidelines/python-coding-conventions.md`, section "Dependencies" |
| Writing, moving or deleting a test | `standards/guidelines/testing-strategy.md`, then `standards/guidelines/unit-testing.md`. This Stack adds no test rule |

A row of this table adds to the row of the common table with the same trigger: read the files of
both layers. When a row names a file, read the whole file.

## Changing the rules of this Stack

Follow `standards/GUIDELINES.md`, "Changing the standards". The values of the check of this
Stack live in `checks/`. Run the tests in `tests/` after a change there, and
`bash standards/check-routes.sh` after a change of a guideline, of this table or of
`gate-routes.txt`.
