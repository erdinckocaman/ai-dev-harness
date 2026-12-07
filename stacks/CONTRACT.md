# The Stack contract

Contract version: **1**. The harness core holds the version in one place:
`MS_KIT_CONTRACT_VERSION` in `kit/scripts/lib/service-env.sh`.

A **Stack** is one kind of service that the harness can build, test and check, for example one
language with one build tool. Each Stack is one self-contained folder, `stacks/<stack>/`. The
Stack supplies its operations as scripts, and a small manifest. A service names its one Stack
with the key `STACK` in its `service.env`. The neutral entry points in `kit/scripts/` read
`STACK` and call the operation of that Stack. The workflow, the skills and the tests of the
neutral parts call only the entry points, never a script in a Stack folder.

This document states the contract for the author of a Stack and for the author of an entry
point.

## The Stack folder

```
stacks/<stack>/
  manifest.env        the manifest: only what a script cannot say
  scripts/<op>.sh     one executable script for each operation of the Stack
```

- **The folder name is the Stack name:** lowercase letters, digits and hyphens.
- **The folder is self-contained.** No file outside the folder names the Stack, except the
  `STACK` value of a service. A Stack never points into the folder of another Stack. A Stack
  can call the helpers of the kit (`MS_KIT_LIB_DIR`).
- **Each file in `stacks/` that is not a folder is not a Stack.** This document is one of them.

## The operations

| Operation | Mandatory | Entry point |
|---|---|---|
| `detect` | yes | the script of the `new-project` skill |
| `build` | yes | `kit/scripts/build.sh` |
| `test` | yes | `kit/scripts/test.sh` |
| `check` | yes | `kit/scripts/check.sh` |
| `version` | yes | `kit/scripts/set-version.sh` |
| `start`, `stop` | no: a Stack supplies both or neither | `kit/scripts/run-local.sh` (`stop` through `--stop`) |

The script of an operation is `scripts/<operation>.sh` in the Stack folder. It must be
executable.

### `build`

`build` makes all that `check`, `test` and `start` need. It takes no argument.

```bash
kit/scripts/build.sh [--project <name>] [--repo <path>]
```

## The exit statuses

Each operation and each entry point uses the same four exit statuses:

| Status | Meaning |
|---|---|
| `0` | Pass. |
| `1` | A violation or a failure. |
| `2` | A usage error: a wrong argument, or a wrong `service.env`. |
| `3` | Could not run: a missing tool, a tool of the wrong version, a missing precondition, a broken Stack. The output gives the reason. |

"Could not run" is never a pass. When a Stack script exits with another status, the entry point
exits `3` and names the status.

## The manifest

`manifest.env` has one `KEY=value` per line, in the line format of `service.env`
(`kit/scripts/README.md`, section "`service.env`"). The kit parses it and never sources it.
It has four keys, and each key is mandatory:

| Key | Value |
|---|---|
| `CONTRACT_VERSION` | The contract version that the Stack fulfils. It must be the version of the harness core. |
| `OPTIONAL_OPERATIONS` | Empty, or `start stop`: the optional operations that the Stack supplies. |
| `SERVICE_ENV_KEYS` | The `service.env` keys that belong to this Stack, separated by spaces. A key has the characters `A-Z`, `0-9` and `_`. A common key is not a Stack key. |
| `TOOLCHAIN` | The tools that the operations need, as `tool:version` entries separated by spaces. Empty when the operations need no tool. |

An entry point exits `3` when the manifest is missing, has a line that is not `KEY=value`, has
an unknown or a missing key, has a value of the wrong form, or states another contract version.

## `STACK` and the keys of `service.env`

- **The key set is closed.** A key is common only when a part of the harness core reads it. The
  common keys are `STACK`, `SOURCE_REPO` and `DEFAULT_BRANCH`. Each other key is a key of a
  Stack, and its manifest lists it in `SERVICE_ENV_KEYS`.
- **`STACK` is mandatory.** Its value is the name of a Stack folder.
- **A kit script stops with exit `2`** when `STACK` is missing or names no Stack folder (the
  message lists the Stack folders that exist), on an unknown key, and on a key of another Stack
  (the message names that Stack).

## How an entry point calls an operation

An entry point sources `kit/scripts/lib/entry.sh`, the shared helper of the entry points. The
call has these steps:

1. `entry_parse` takes `--project <name>`, `--repo <path>` and `-h`/`--help`. Each other
   argument goes to the operation, in order. Without `--project`, the project is the one
   whose folder holds the working directory.
2. `entry_run <operation>` loads the `service.env` of the project through the one parser,
   `kit/scripts/lib/service-env.sh`. The parser reads `STACK`, loads the manifest of that
   Stack, compares the contract version, and checks each key.
3. The source repository is `--repo`, else `SOURCE_REPO`. When it does not exist, the entry
   point exits `2`.
4. The entry point runs `stacks/<stack>/scripts/<operation>.sh` in the source repository,
   with the arguments of step 1. When the Stack has no executable script for the operation,
   the entry point exits `3`.
5. The exit status of the script reaches the caller unchanged (see "The exit statuses").

The script gets its context in the environment:

| Variable | Value |
|---|---|
| `MS_KIT_REPO` | The source repository, an absolute path: `--repo`, else `SOURCE_REPO` |
| `MS_KIT_PROJECT`, `MS_KIT_PROJECT_DIR` | The project name and its folder |
| `MS_KIT_STACK`, `MS_KIT_STACK_DIR` | The Stack name and its folder |
| `MS_KIT_LIB_DIR` | `kit/scripts/lib`, the helpers of the kit |
| `MS_KIT_SVC_<KEY>` | The value of each common key and each Stack key of `service.env`, empty when the file does not set it. A relative `SOURCE_REPO` is resolved against the project folder |

## Tests

`MS_KIT_STACKS_DIR` moves the Stack folder for the kit tests only, as `MS_KIT_PROJECTS_DIR` moves
the projects folder. It is not a user setting. `kit/scripts/test-dispatch.sh` writes stub Stacks
in a temp folder and tests the dispatch through `build.sh`: the exit statuses, the `STACK`
errors, the key errors and the manifest errors. It needs no JDK, and it names no real Stack.
