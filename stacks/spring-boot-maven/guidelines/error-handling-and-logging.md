# Error handling and logging in this Stack

Read this file with the common `standards/guidelines/error-handling-and-logging.md` before you
throw, catch or map an exception, add a log line, or call another service.

Tags: see `../GUIDELINES.md`, "The checks of this Stack". Checkstyle checks ERR-3 on the main and
test sources. ArchUnit checks ERR-1, ERR-7 and ERR-14 on the production classes.

## Exceptions

- **ERR-1** `stack-check` — Do not throw `Exception`, `RuntimeException`, `Throwable` or `Error`.
  Throw a type that names the failure.
- **ERR-2** `review` — Use unchecked exceptions. A domain failure is its own class in the
  `domain` layer, named after the condition: `OrderNotFoundException`,
  `InsufficientStockException`.
- **ERR-3** `stack-check` — A `catch` block is not empty. An empty block is allowed only when the
  variable is named `ignored` or `expected`.
- **ERR-6** `review` — Catch `Exception` or `Throwable` only at a boundary that must keep
  running: a scheduled job, a message listener. Log the error there.
- **ERR-7** `stack-check` — `service` and `domain` do not depend on `org.springframework.web..`.
  They do not throw `ResponseStatusException` and do not see a client exception. The `client`
  layer translates `RestClientException` and its subtypes into the service's own exceptions.

## Error responses

- **ERR-9** `review` — One `@RestControllerAdvice` maps exceptions to responses. It extends
  `ResponseEntityExceptionHandler`, so the framework's own exceptions get the same body. A
  controller has no `try`/`catch` to build an error response.

## Logging

- **ERR-14** `stack-check` — Log through SLF4J. Do not use `java.util.logging`, `System.out`,
  `System.err` or `printStackTrace()`.
- **ERR-15** `review` — Declare the logger as
  `private static final Logger log = LoggerFactory.getLogger(<Class>.class)`.
- **ERR-16** `review` — Use placeholders: `log.info("Order {} created", orderId)`. Do not
  concatenate strings. Pass the exception as the last argument, not `e.getMessage()`.
- **ERR-20** `review` — Each log line carries the trace ID of the request (Micrometer Tracing in
  the MDC). Do not invent a second correlation mechanism.
