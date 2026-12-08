# Database and Flyway migrations in this Stack

Read this file with the common `standards/guidelines/database-and-migrations.md` before you write
SQL, a Flyway migration, a JPA entity or a repository query.

The examples use PostgreSQL. For another engine, use its equivalent type. Tags: see
`../GUIDELINES.md`, "The checks of this Stack". The migration check checks DB-11 and DB-12, with
the values of `../checks/migration.conf`. ArchUnit checks DB-21 on the production classes.

## Flyway migrations

- **DB-11** `stack-check` — A migration file is
  `src/main/resources/db/migration/V<yyyyMMddHHmm>__<description>.sql`. The version is the UTC
  time of creation; it does not collide between branches. `<description>` is lowercase
  `snake_case`. Set `spring.flyway.out-of-order=true`, so that a migration from a branch that
  merges later than a newer one still runs.
- **DB-12** `stack-check` — Never change, rename or delete a migration that the default branch
  has. Fix a mistake with a new migration.
- **DB-16** `review` — Create an index on a large existing table with
  `CREATE INDEX CONCURRENTLY`, alone in its own migration that Flyway runs outside a transaction.
- **DB-17** `review` — Use a repeatable migration (`R__`) only for views and functions. Do not use
  undo migrations; roll back with a new forward migration.

## JPA and queries

- **DB-18** `review` — Hibernate never changes the schema: `spring.jpa.hibernate.ddl-auto` is
  `validate` or `none`.
- **DB-19** `review` — Set `spring.jpa.open-in-view=false`.
- **DB-20** `review` — Map every `@ManyToOne` and `@OneToOne` with `fetch = FetchType.LAZY`. Load
  what a list needs in one query (a fetch join or an entity graph). Do not load in a loop.
- **DB-21** `stack-check` — Put `@Transactional` only on classes and methods in the `service`
  layer. Mark a read-only use case `@Transactional(readOnly = true)`.
- **DB-24** `review` — An entity that two users can update at the same time has a
  `version bigint NOT NULL` column mapped with `@Version`. A version conflict returns `409`.
