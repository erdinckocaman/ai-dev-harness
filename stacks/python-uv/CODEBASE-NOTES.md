# Codebase map notes

The neutral procedure `../../kit/regenerating-codebase.md` reads this file when it writes the
`CODEBASE.md` of a service of this Stack. This file says what to inspect in the source
repository, and gives the examples for the steps of the procedure. The step numbers are the
numbers of the procedure.

## Step 1: what to inspect

Inspect the source repository: `pyproject.toml` (the project name and version, the
`requires-python` range, the dependencies, the dependency groups, the build backend, the entry
points in `[project.scripts]`, and the tool tables such as `[tool.pytest.ini_options]`), the
package tree under `src/` or at the root, the test tree, `uv.lock` for the versions that the
service really uses, and `.python-version` when it exists.

## Step 4: where the deployment pointer goes

A library has no deployment of its own. When the project has a `docs/deployment.md` (for
example, how the package is published), keep the pointer to it in the Build/test/run section.

## Step 6: what to cache and what to leave

- **Cache** the gotchas that no config states, for example an import that works only in the
  editable install, a test that needs an environment variable, or a module that a command-line
  entry point loads at import time.
- **Leave** the inventories, for example the version number, the list of dependencies and their
  versions, the module file lists and the test counts.
