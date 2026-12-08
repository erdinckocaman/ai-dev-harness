# Codebase map notes

The neutral procedure `../../kit/regenerating-codebase.md` reads this file when it writes the
`CODEBASE.md` of a service of this Stack. This file says what to inspect in the source
repository, and gives the examples for the steps of the procedure. The step numbers are the
numbers of the procedure. The container module is `CONTAINER_MODULE` in the project's
`service.env`.

## Step 1: what to inspect

Inspect the source repository: the root `pom.xml` (its modules and properties), the `pom.xml`
and the `src` package tree of each module, the bootstrap class and the `resources` of the
container module (the profiles, i18n and logback), the `Dockerfile`, and `k8s/`.

## Step 4: where the deployment pointer goes

Keep the pointer to the project's `docs/deployment.md` in the Kubernetes bullet.

## Step 6: what to cache and what to leave

- **Cache** the gotchas that no config states, for example the JDK pin, a database account that
  the deploy needs, the stale-jar reactor trap, and a pom gap.
- **Leave** the inventories, for example the version number, the workflow names, the Helm files,
  the migration file lists and the env-var counts.
