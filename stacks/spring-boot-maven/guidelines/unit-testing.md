# Unit testing in this Stack

Read this file with `testing-strategy.md` of this folder and the common
`standards/guidelines/unit-testing.md` when you write a unit test.

Tags: see `../GUIDELINES.md`, "The checks of this Stack".

- **UNIT-1** `review` — A unit test starts no Spring context. It has no `@SpringBootTest`, no
  slice annotation, and no `@ExtendWith(SpringExtension.class)`.
- **UNIT-2** `review` — Create the class under test with `new` in the test, and pass its
  collaborators through the constructor.
- **UNIT-6** `review` — Use Mockito through `@ExtendWith(MockitoExtension.class)`, which fails on
  an unused stub. Do not use `@MockitoBean` in a unit test.
