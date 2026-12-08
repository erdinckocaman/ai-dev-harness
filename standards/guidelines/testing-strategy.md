# Testing strategy

Read this file before you write, move or delete a test. Then read `unit-testing.md` for a unit
test. The Stack of the service adds its own testing rules and the guidelines of its other kinds
of test: read the testing rows of its routing table, `stacks/<stack>/GUIDELINES.md`.

Tags: see `../GUIDELINES.md`, "How to read a rule".

## Which kind of test

| Kind | Proves | Guideline |
|---|---|---|
| Unit | Logic of one class, with no infrastructure | `unit-testing.md` |
| Integration | A flow across layers, with the real database and stubbed neighbors | The testing guidelines of the Stack |
| Acceptance | The HTTP contract of a running instance | hurl suites in `projects/<name>/acceptance-tests/`: `kit/acceptance-tests/README.md` |

- **TEST-1** `review` — Test at the lowest level that proves the behavior. Put a branch of
  business logic in a unit test. Use an integration test for what only the wiring, the database
  or the HTTP layer can show.
- **TEST-2** `review` — Test behavior through the public interface of the class or the API.
  Do not test a private method. Do not assert on internal state.
- **TEST-3** `review` — A bug fix starts with a test that fails on the bug.

## Names and shape

- **TEST-5** `review` — A test method name states the condition and the expected result:
  `rejectsOrderWhenStockIsEmpty`. Do not name a test after the method alone (`testCreate`).

## Independence and determinism

- **TEST-12** `review` — A test gives the same result every run: inject a fixed clock,
  seed every random source, and call no real external system.
- **TEST-13** `review` — Build test data with a builder or a factory method in the test sources.
  Give each test only the fields that matter to it. Use no real personal data.
- **TEST-14** `review` — There is no numeric coverage gate. Every new public behavior and every
  error path that a caller can see has a test.
