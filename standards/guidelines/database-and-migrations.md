# Database and migrations

Read this file before you write SQL, a schema migration, a persistent entity or a
repository query. The Stack of the service adds the rules of its migration tool and of its data
access: read the database row of its routing table, `stacks/<stack>/GUIDELINES.md`.

The examples use PostgreSQL. For another engine, use its equivalent type. Tags: see
`../GUIDELINES.md`, "How to read a rule".

## Names

- **DB-1** `review` — Tables and columns are lowercase `snake_case`. A table name is a plural
  noun (`orders`, `order_items`); the plural also avoids reserved words such as `order` and
  `user`.
- **DB-2** `review` — The primary key column is `id`. A foreign key column is
  `<referenced entity>_id`, for example `order_id`.
- **DB-3** `review` — Name every constraint and index yourself: `pk_<table>`,
  `fk_<table>_<column>`, `uq_<table>_<columns>`, `ck_<table>_<rule>`, `ix_<table>_<columns>`.

## Keys and types

- **DB-4** `review` — Every table has a primary key. The key is a `uuid` that the application
  sets, time-ordered (version 7) where the library supports it.
- **DB-5** `review` — Every foreign key column has an index, unless it is the first column of
  another index.
- **DB-6** `review` — A column is `NOT NULL` unless "no value" has a meaning in the domain.
- **DB-7** `review` — Use `text` for a string. Add a length limit (`varchar(n)` or a `CHECK`) only
  when the domain has a real limit, and name its source in the migration.
- **DB-8** `review` — Money and other exact numbers are `numeric(p, s)`, never `real` or
  `double precision`. A fixed set of values is `text` with a `CHECK` constraint, not a database
  enum type.
- **DB-9** `review` — A moment is `timestamptz`; a date is `date`. A table that the
  service updates has `created_at` and `updated_at`, both `timestamptz NOT NULL`.
- **DB-10** `review` — Use `jsonb` only for data that the service stores and returns whole, and
  does not query by its fields.

## Migrations

- **DB-13** `review` — One migration makes one logical change. Do not mix a schema change with a
  large data change.
- **DB-14** `review` — A migration is compatible with the version of the service that runs while
  it is applied. To rename or remove a column: add the new one, write both, move the readers,
  then drop the old one in a later release.
- **DB-15** `review` — A migration that changes an existing table starts with
  `SET lock_timeout = '10s';`, so that a blocked migration fails fast and does not block traffic.

## Queries

- **DB-22** `review` — Bind every value as a parameter. Never build SQL, or a query of another
  query language, by string concatenation with input.
- **DB-23** `review` — A query that can return many rows is paged. Its order ends with a unique
  column, so that pages are stable.
