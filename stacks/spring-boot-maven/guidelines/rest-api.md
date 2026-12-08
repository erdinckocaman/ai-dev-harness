# REST API in this Stack

Read this file with the common `standards/guidelines/rest-api.md` before you add or change an
HTTP endpoint, a request or response type, or a status code. Review entry point: the "Review
checklist" section at the end.

Tags: see `../GUIDELINES.md`, "The checks of this Stack". ArchUnit checks REST-4 and REST-10 on
the production classes. Error bodies: `error-handling-and-logging.md` of this folder and of the
common tree. Date and time values: `time-and-time-zones.md`.

## Mappings

- **REST-4** `stack-check` — Map a handler method with `@GetMapping`, `@PostMapping`,
  `@PutMapping`, `@PatchMapping` or `@DeleteMapping`. Use `@RequestMapping` only on the class.

## Request and response types

- **REST-10** `stack-check` — A controller never takes or returns a JPA entity. The parameters and
  the return type of a public `@RestController` method are not annotated `@Entity`. The review
  also checks generic types, such as `List<Order>` and `ResponseEntity<Order>`.
- **REST-11** `review` — Request and response types are records in the `web` layer. One request
  type per operation; do not reuse a create request for an update.
- **REST-12** `review` — Validate a request body with `@Valid` and Bean Validation constraints on
  the record. Put constraints on path and query parameters too.
- **REST-13** `review` — A list endpoint pages its result: query parameters `page` (from 0) and
  `size` (default 20, maximum 100: `spring.data.web.pageable.max-page-size=100`), and
  `sort=<field>,asc|desc`. The response is the Spring Data `PagedModel`:
  `{"content": [...], "page": {"size", "number", "totalElements", "totalPages"}}`. Return
  `new PagedModel<>(page)`, or set `pageSerializationMode = VIA_DTO` on
  `@EnableSpringDataWebSupport`. Do not serialize a `PageImpl`.
- **REST-14** `review` — Leave a field that has no value out of the JSON:
  `spring.jackson.default-property-inclusion=non_null`. An empty list is `[]`, never left out.

## Compatibility

- **REST-17** `review` — Ignore unknown fields in a request. Do not enable
  `FAIL_ON_UNKNOWN_PROPERTIES`.

## Review checklist

Walk this list for every changed endpoint, after the checklist of the common `rest-api.md`. Mark
each item pass or fail in the review.

1. The mappings follow REST-4.
2. No entity in or out; request and response are web-layer records (REST-10, REST-11).
3. Input is validated with Bean Validation (REST-12).
4. A list endpoint pages and sorts as REST-13 says.
5. Date and time fields follow TIME-8.
