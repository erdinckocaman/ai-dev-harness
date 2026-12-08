# Error handling and logging

Read this file before you throw, catch or map an exception, add a log line, or
call another service. The Stack of the service adds its own rules for the same change: read the
matching row of its routing table, `stacks/<stack>/GUIDELINES.md`.

Tags: see `../GUIDELINES.md`, "How to read a rule".

## Exceptions

- **ERR-4** `review` — Catch an exception only to recover, to add context, or to translate it at
  a layer boundary. Otherwise let it propagate.
- **ERR-5** `review` — When you translate or wrap an exception, pass the original as the cause.

## Error responses

- **ERR-8** `review` — Every `4xx` and `5xx` response has an RFC 9457 Problem Details body
  (`application/problem+json`) with `type`, `title`, `status`, `detail` and `instance`, plus:
  - `errorCode` — a stable, `UPPER_SNAKE_CASE` code for the failure, for example
    `ORDER_NOT_FOUND`. A released code never changes its meaning.
  - `errors` — for a validation failure only: a list of `{"field", "message"}`.
- **ERR-10** `review` — A `500` response says only that an unexpected error happened. It carries
  no exception message, no stack trace, no SQL and no class name.

## Calls to other services

- **ERR-11** `review` — Every outbound call sets a connect timeout and a read timeout. Do not
  rely on a library default.
- **ERR-12** `review` — Retry only an idempotent call, with a bounded number of attempts and a
  backoff. Do not retry a `4xx` response, except `429`.
- **ERR-13** `review` — When a dependency fails, return `503` or a documented fallback. Do not
  return `500` for a failure that you expected.

## Logging

- **ERR-17** `review` — Use the levels this way:

  | Level | When |
  |---|---|
  | `ERROR` | An unexpected failure that a person must look at. Include the stack trace. |
  | `WARN` | A handled problem that can become a failure: a retry, a fallback, a rejected input that should not happen |
  | `INFO` | A business event or a lifecycle event: an order is placed, a job starts and ends |
  | `DEBUG` | Detail for diagnosis. Off in production by default. |

- **ERR-18** `review` — Log an exception once, where it is handled. Do not log and rethrow. A
  `4xx` caused by the client is logged at `INFO` or `WARN`, without a stack trace.
- **ERR-19** `review` — Never log a secret, a token, a password, a full request or response body,
  or personal data (name, e-mail address, phone number, card number, address).
- **ERR-21** `review` — Do not log at `INFO` or above inside a loop over the items of a request.
