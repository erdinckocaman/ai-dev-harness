# Testing strategy in this Stack

Read this file with the common `standards/guidelines/testing-strategy.md` before you write, move
or delete a test. Then read the guideline of the kind of test you write: `unit-testing.md` of
this folder with the common `standards/guidelines/unit-testing.md`, or `integration-testing.md`.

Tags: see `../GUIDELINES.md`, "The checks of this Stack". Checkstyle checks TEST-8 to TEST-10
on the test sources.

## Which kind of test: the tools

| Kind | Proves | Tool | Guideline |
|---|---|---|---|
| Unit | Logic of one class in `domain` or `service` | JUnit 5, Mockito, AssertJ; no Spring | `unit-testing.md` |
| Slice | One layer with its Spring wiring: a controller, a repository query | `@WebMvcTest`, `@DataJpaTest` | `integration-testing.md` |
| Integration | A flow across layers, with the real database and stubbed neighbors | `@SpringBootTest`, Testcontainers, WireMock | `integration-testing.md` |

## Names and shape

- **TEST-4** `review` — Name a test class after what it tests: `<ClassUnderTest>Test` for a unit
  or slice test. For an integration test, follow the service's existing convention. In a new
  service, use `<Feature>IT` and run it with the Maven Failsafe plugin.
- **TEST-6** `review` — A test checks one behavior. Separate arrange, act and assert with a blank
  line. Group the tests of one method or one scenario in a `@Nested` class when a class has many.
- **TEST-7** `review` — Use `@ParameterizedTest` for one behavior over many inputs. Do not loop in
  a test body.

## Tools

- **TEST-8** `stack-check` — Use JUnit 5 only. A test imports nothing from `org.junit.` outside
  `org.junit.jupiter.` and `org.junit.platform.`.
- **TEST-9** `stack-check` — Assert with AssertJ. Do not import `org.junit.jupiter.api.Assertions`
  or `org.hamcrest.`. Use `assertThatThrownBy` or `assertThatExceptionOfType` for exceptions.
- **TEST-10** `stack-check` — Do not call `Thread.sleep` in a test. Wait for an asynchronous
  result with Awaitility and a bounded timeout.

## Independence and determinism

- **TEST-11** `review` — A test does not depend on another test or on the run order. Do not use
  `@TestMethodOrder`. A test does not change static or shared state that it does not reset.
