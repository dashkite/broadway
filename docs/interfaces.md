# Broadway Interfaces

This document defines the architectural boundaries for `@dashkite/broadway`.
For formal method signatures, constant structures, and reactive event semantics, consult [Reference](reference.md) and the package [README](../README.md).

## Public Interface

The public interface exposes the `Broadway` HTTP resource provider class for `@dashkite/belmont` alongside focused subpath modules for RFC 3986 and RFC 9110 query composition, RFC 8288 `Link` header parsing, and Chicago Event Protocol error normalization across browser and Node runtimes.
Callers at public boundaries are untrusted.
Public entry points MUST validate preconditions where strict method contracts apply (such as `waitForNextDispatch`) while safely normalizing untrusted external HTTP headers, empty `204 No Content` response buffers, hypermedia descriptions from `@dashkite/scout`, and optional `@dashkite/registry` services (`application` and `presence`).

- **Root Package Entry Point (`@dashkite/broadway`, `src/index.coffee`)**: Default-exports and named-exports [`Broadway`](reference.md#broadway), extending `@dashkite/belmont/provider` (`Provider`) for `http` and `https` schemes, and re-exports all public symbols from `./query-rules`, `./links`, and `./chicago-errors`:
  - [`get`](reference.md#get): Dispatches an HTTP `GET` request for `@locator` merged with optional `specifier` options (including `query` and `explicitUrl`) and publishes a `resource`-scoped `value` event upon `"ok"`.
  - [`post`](reference.md#post): Dispatches an HTTP `POST` request with `data` and optional `specifier` options, normalizing `content` for `@dashkite/sky-sublime`, notifying write-dispatch waiters, publishing `created` events (with or without a `Location` header, resolving child resources when `Location` decodes cleanly), and publishing `value` events upon `"ok"`.
  - [`put`](reference.md#put): Dispatches an HTTP `PUT` request with `data` and optional `specifier` options, notifying write-dispatch waiters and publishing `resource`-scoped `value` events on `"ok"` or `"no-content"` and `created` events on `"created"`.
  - [`patch`](reference.md#patch): Dispatches an RFC 5789 HTTP `PATCH` request with `data` and optional `specifier` options, notifying write-dispatch waiters and publishing `resource`-scoped `value` events on `"ok"` or `"no-content"` and `created` events on `"created"`.
  - [`delete`](reference.md#delete): Dispatches an HTTP `DELETE` request with optional `specifier` options, notifying write-dispatch waiters and publishing a `resource`-scoped `deleted` event on `"ok"` or `"no-content"`.
  - [`publish`](reference.md#publish): Tracks intermediate semantic error events, clears tracked error state on settled success events, and decorates `"failure"` events with protocol-compliant `event.chicagoEvent` metadata before delegating to `Provider::publish`.
  - [`waitForNextDispatch`](reference.md#waitfornextdispatch): Registers a one-shot callback invoked synchronously when the next matching write operation (`post`, `put`, `patch`, or `delete`) starts and returns an unsubscribe closure.
  - [`notifyOperationStarted`](reference.md#notifyoperationstarted): Notifies active dispatch waiters matching the initiated HTTP method.
  - Inherited `@dashkite/belmont/provider` interface: Exposes `Broadway.make`, `resolve`, `subscribe`, `unsubscribe`, `url`, and `locator` for integration with `@dashkite/belmont/providers` and `@dashkite/belmont`.

- **Query Rules Subpath (`@dashkite/broadway/query-rules`, `src/query-rules.coffee`)**:
  - [`hasNonEmptyQuery`](reference.md#hasnonemptyquery): Checks whether a candidate query object contains at least one defined parameter value.
  - [`queryRulebase`](reference.md#queryrulebase): Exposes the `@dashkite/athena` request and response rulebase applying `specifier.explicitUrl` cursor overrides and appending `specifier.query` parameters onto `@dashkite/sublime` requests.

- **Web Linking Subpath (`@dashkite/broadway/links`, `src/links.coffee`)**:
  - [`parseLinks`](reference.md#parselinks): Parses RFC 8288 `Link` headers from Fetch `Headers`, Sublime `Headers`, or plain header dictionaries using `@dashkite/http-headers`.
  - [`parseNextLink`](reference.md#parsenextlink): Extracts the `uri` of the first link relation entry matching `rel="next"`.

- **Chicago Error & Body Safety Subpath (`@dashkite/broadway/chicago-errors`, `src/chicago-errors.coffee`)**:
  - [`readSublimeContent`](reference.md#readsublimecontent): Reads parsed response content while returning `undefined` safely for `204 No Content`, whitespace-only strings, and zero-byte binary views.
  - [`isHttpResponse`](reference.md#ishttpresponse): Checks whether a candidate object exposes boolean `ok` and finite numeric `status` properties.
  - [`DescriptionToStatus`](reference.md#descriptiontostatus), [`StatusToEventName`](reference.md#statustoeventname), and [`NonFailureProtocolNames`](reference.md#nonfailureprotocolnames): Lookup tables and protocol event sets mapping HTTP statuses and descriptions to Chicago Event Protocol identifiers.
  - [`resolveStatusFromResponse`](reference.md#resolvestatusfromresponse), [`resolveChicagoEventName`](reference.md#resolvechicagoeventname), and [`extractErrorMessage`](reference.md#extracterrormessage): Helpers deriving numeric HTTP statuses, hyphenated Chicago event names, and human-readable error details from untrusted responses.
  - [`buildHttpChicagoEvent`](reference.md#buildhttpchicagoevent), [`normalizeChicagoError`](reference.md#normalizechicagoerror), and [`createHttpError`](reference.md#createhttperror): Normalizers constructing Chicago error event descriptors and enriched `Error` instances with protocol-neutral fallback messages.

## Internal Interfaces

Internal interfaces define the cross-module boundary between the `Broadway` provider class (`src/index.coffee`) and its reactive event coroutine combinators (`src/combinators.coffee`).
Callers at these boundaries are trusted.
Internal combinator stages assume they are bound to a valid `Broadway` instance wrapping an `@dashkite/altair` reactor and MUST NOT duplicate defensive guards on internal invariants.

- **Event Coroutine Combinators (`src/combinators.coffee`, default export `Combinators`)**:
  - `Combinators.make`: Wraps an `@dashkite/altair` reactor in an `@dashkite/reactive/event-coroutine` bound to the active `Broadway` provider and attaches the `"authenticate"` handler, returning `false` immediately when `@dashkite/registry` lacks `"application"` or `"presence"` and guaranteeing `presence.unsubscribe` cleanup inside a `finally` block when subscribed.
  - `Combinators.get`: Registers the `"ok"` coroutine branch publishing the raw HTTP event and `{ name: "value", scope: "resource", value }` via `readSublimeContent`.
  - `Combinators.post`: Registers `"created"` (decoding any `Location` response header via `@dashkite/scout`, resolving child resources via `@dashkite/belmont`, and publishing `created` on `@` even when `Location` is absent) and `"ok"` (`value`) branches.
  - `Combinators.put`: Registers `"ok"` (`value`), `"created"` (`created`), and `"no-content"` (`value: undefined`) `resource`-scoped coroutine branches.
  - `Combinators.patch`: Registers `"ok"` (`value`), `"created"` (`created`), and `"no-content"` (`value: undefined`) `resource`-scoped coroutine branches for RFC 5789 partial updates.
  - `Combinators.delete`: Registers the `"ok, no-content"` coroutine branch publishing `{ name: "deleted", scope: "resource" }` followed by the raw HTTP event.
  - `Combinators.wildcard`: Registers the `"*"` catch-all branch forwarding unhandled reactor events to `@publish`.
  - `Combinators.start`: Starts execution of the assembled `EventCoroutine` and returns its completion promise.

## Boundary Evolution

Boundaries remain fluid during active development.
Developers and agents MAY promote internal combinators to public subpath exports or consolidate public entry points provided they update the Contract Triad in lockstep:
1. Update Code: Add boundary precondition checks when promoting internal functions to the public surface, or remove redundant guards when demoting public exports to internal modules.
2. Update Tests: Add or update boundary rejection tests and Chicago Protocol conformance assertions in `test/unit.coffee` and `test/http.coffee` while keeping `test/index.coffee` as a concise coordinator.
3. Update Documentation: Update both `docs/interfaces.md` and `docs/reference.md`.
