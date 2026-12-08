# Python coding conventions

Read this file for any `.py` file, for `pyproject.toml` and for `uv.lock`.

**These rules are a sample.** They show the shape of the rules of a Stack: a rule ID, one check
tag, one rule. They are not the Python guidelines of a company. The owner of a copy replaces them
with the rules of the copy. A missing rule is not a permission: for a case that no rule covers,
follow `standards/guidelines/core-principles.md` and the code that is already in the service.

Tags: see `../GUIDELINES.md`, "The checks of this Stack". The `stack-check` rules apply to the
files that `check.sh` scans. ruff checks PY-1 to PY-3, with the values of this Stack only:
a configuration of ruff in the service repository and a suppression comment in a source file have
no effect. A service that must deviate from a rule records an ADR with the rule ID.

## Code

- **PY-1** `stack-check` — A line has 88 characters or fewer. Exempt: a line that is one word with
  no space in it, and a line that ends with a URL that starts before the limit.
- **PY-2** `stack-check` — A module imports only the names that it uses, and a function uses each
  local variable that it assigns. A name that the `__init__.py` of a package imports for the
  callers of the package is listed in `__all__`.
- **PY-3** `stack-check` — Do not write a bare `except:`. Name the exception class that the code
  handles.

## Interfaces

- **PY-4** `review` — Each public function and each public method of the package has a type hint
  on each parameter and on its return value. A test function is exempt.

## Dependencies

- **PY-5** `review` — Each dependency enters through `pyproject.toml` and `uv.lock`. Add, remove
  or upgrade it with uv (`uv add`, `uv remove`, `uv lock --upgrade-package <name>`), and commit
  the two files together. Do not install a package into the environment by hand (`pip install`,
  `uv pip install`), and do not edit `uv.lock` by hand.
