# Reference

This document details the public API for `@dashkite/broadway` and its subpath exports (`./query-rules`, `./links`, and `./chicago-errors`).
For architectural boundary classifications, consult [Interfaces](interfaces.md).

## Reactive Provider Concepts

Broadway is the HTTP resource provider for the Chicago System within the RMVC+R architecture. Operations on a `Broadway` instance (`get`, `post`, `put`, `patch`, and `delete`) execute `@dashkite/altair` reactors composed with `@dashkite/sublime`, `@dashkite/sky-sublime`, and `queryRulebase`, publishing lifecycle and `resource`-scoped Chicago Protocol events (`value`, `created`, `deleted`) onto the resource's reactive topic.

All HTTP operation methods retain reactive Chicago coroutine semantics: they return the coroutine's completion promise (resolving to the final Sublime response or `undefined`) without throwing unhandled exceptions on HTTP `4xx` or `5xx` status responses, while automatically decorating terminal `"failure"` events with semantic `event.chicagoEvent` metadata.

Every operation accepts an optional `specifier` object forwarded to Altair and Sublime, supporting `specifier.query` key-value query parameters, `specifier.explicitUrl` cursor URL overrides, `specifier.headers`, and `specifier.content`.

## Broadway

The `Broadway` class extends `@dashkite/belmont/provider` (`Provider`) and is exported as both the default export and named export `Broadway` from `@dashkite/broadway`.

### get

$get: specifier \dashrightarrow response$

Initiates an HTTP `GET` request for `@locator` merged with optional `specifier` options (`query`, `explicitUrl`, `headers`). On `200 OK`, publishes the raw response event followed by `{ name: "value", scope: "resource", value }` read safely via `readSublimeContent`.

<example>
This illustrates initiating a reactive GET request with query parameters.
```coffeescript
await resource.get { query: { tag: "featured", limit: 10 }}
```
</example>

### post

$post: data, specifier \dashrightarrow response$

Initiates an HTTP `POST` request submitting `data` (normalized alongside `specifier.content` for `@dashkite/sky-sublime`) and notifies any registered `"post"` dispatch waiters synchronously. On `201 Created`, publishes the raw event, resolves and publishes to the child Belmont resource if a decodable `Location` header is present, and always publishes a `resource`-scoped `created` event on the target resource (including `locator` when resolved). On `200 OK`, publishes a `resource`-scoped `value` event.

<example>
This illustrates creating a resource via POST.
```coffeescript
await collection.post { title: "New Entry" }
```
</example>

### put

$put: data, specifier \dashrightarrow response$

Initiates an HTTP `PUT` request submitting `data` (normalized with `specifier.content`) and notifies `"put"` dispatch waiters synchronously. Publishes a `resource`-scoped `value` event on `"ok"`, a `created` event on `"created"`, or `{ name: "value", scope: "resource", value: undefined }` on `"no-content"`.

<example>
This illustrates replacing resource state via PUT.
```coffeescript
await resource.put { title: "Updated Entry", published: true }
```
</example>

### patch

$patch: data, specifier \dashrightarrow response$

Initiates an RFC 5789 HTTP `PATCH` request submitting partial modification `data` (normalized with `specifier.content`) and notifies `"patch"` dispatch waiters synchronously. Publishes a `resource`-scoped `value` event on `"ok"`, a `created` event on `"created"`, or `{ name: "value", scope: "resource", value: undefined }` on `"no-content"`.

<example>
This illustrates partially updating resource state via PATCH.
```coffeescript
await resource.patch { title: "Revised Headline" }
```
</example>

### delete

$delete: specifier \dashrightarrow response$

Initiates an HTTP `DELETE` request with optional `specifier` options and notifies `"delete"` dispatch waiters synchronously. On `"ok"` or `"no-content"`, publishes `{ name: "deleted", scope: "resource" }` followed by the raw response event.

<example>
This illustrates removing a resource via DELETE.
```coffeescript
await resource.delete()
```
</example>

### publish

$publish: event \to \emptyset$

Publishes a Chicago Protocol event onto the provider's reactive topic. Records intermediate semantic error names (events outside `NonFailureProtocolNames`), clears recorded error state on `"ok"`, `"created"`, `"no-content"`, or `"success"`, and attaches `event.chicagoEvent` onto `"failure"` events when absent before delegating to `Provider::publish`.

### waitForNextDispatch

$waitForNextDispatch: method, callback \to unsubscribe$

Registers a one-shot `callback` invoked synchronously when the next write operation matching `method` (`"post"`, `"put"`, `"patch"`, or `"delete"`, matched case-insensitively) begins dispatch on this provider. Throws a `TypeError` if `method` is not a non-empty string or if `callback` is defined and not a function. Returns an `unsubscribe` function that cancels the waiter prior to dispatch.

<example>
This illustrates registering and cancelling a write-dispatch barrier.
```coffeescript
cancel = resource.waitForNextDispatch "patch", ->
  console.log "PATCH dispatched"
cancel()
```
</example>

### notifyOperationStarted

$notifyOperationStarted: method \to \emptyset$

Invokes and removes any one-shot waiters registered via `waitForNextDispatch` for `method`.

## Query Rules (`@dashkite/broadway/query-rules`)

Also re-exported from `@dashkite/broadway`.

### hasNonEmptyQuery

$hasNonEmptyQuery: query \to boolean$

Returns `true` when `query` is a plain object containing at least one non-nullish property value, and `false` otherwise.

### queryRulebase

$queryRulebase \to rulebase$

An `@dashkite/athena` rulebase object (`{ request, response }`) for `@dashkite/sublime`. When `input.explicitUrl` is provided, resolves it relative to the API or resource origin onto `output.url`. Otherwise, when `input.query` satisfies `hasNonEmptyQuery`, appends each defined key-value pair missing from `output.url` onto `output.url`'s `URLSearchParams`.

## Web Linking (`@dashkite/broadway/links`)

Also re-exported from `@dashkite/broadway`.

### parseLinks

$parseLinks: headers \to entries$

Parses RFC 8288 `Link` header entries from a Fetch `Headers` instance, a Sublime `Headers` container, a plain header object (`link`, `Link`, or `data.link`), or pre-parsed link arrays. Returns an array of `{ uri, parameters }` objects, or `[]` when missing or malformed.

### parseNextLink

$parseNextLink: headers \to uri$

Inspects `parseLinks(headers)` for the first entry whose `rel` parameter (matched case-insensitively across whitespace-delimited relation tokens) includes `"next"`, returning its `uri` string or `undefined`.

<example>
This illustrates extracting a pagination cursor from response headers.
```coffeescript
nextUrl = parseNextLink response.headers
```
</example>

## Chicago Errors & Body Safety (`@dashkite/broadway/chicago-errors`)

Also re-exported from `@dashkite/broadway`.

### readSublimeContent

$readSublimeContent: response \to content$

Safely extracts parsed payload content from a Sublime or HTTP `response` object. Returns `undefined` without invoking throwing body parsers when `response` is nullish, `response.status` is `204`, or `response.output.content` is nullish, whitespace-only text, or a zero-byte `ArrayBuffer` or `ArrayBufferView`.

### isHttpResponse

$isHttpResponse: candidate \to boolean$

Returns `true` when `candidate` is non-nullish with a boolean `ok` property and a finite numeric `status` property.

### DescriptionToStatus

$DescriptionToStatus \to mapping$

Maps lowercase space-separated and hyphenated HTTP error status descriptions (`"bad-request"`, `"unauthorized"`, `"forbidden"`, `"not-found"`, `"method-not-allowed"`, `"conflict"`, `"unprocessable-entity"`, `"too-many-requests"`, `"internal-server-error"`, `"bad-gateway"`, `"service-unavailable"`, `"gateway-timeout"`) to their numeric HTTP status codes.

### StatusToEventName

$StatusToEventName \to mapping$

Maps numeric HTTP error status codes (`400`, `401`, `403`, `404`, `405`, `409`, `422`, `429`, `500`, `502`, `503`, `504`) to canonical hyphenated Chicago Event Protocol names.

### NonFailureProtocolNames

$NonFailureProtocolNames \to names$

A `Set` containing non-error protocol lifecycle event names (`"cache-hit"`, `"cache-miss"`, `"retry"`, `"authenticate"`, `"ok"`, `"created"`, `"no-content"`, `"value"`, `"deleted"`, `"success"`, `"failure"`).

### resolveStatusFromResponse

$resolveStatusFromResponse: response \to status$

Returns `response.status` when finite, otherwise resolves `response.description` through `DescriptionToStatus`, defaulting to `500`.

### resolveChicagoEventName

$resolveChicagoEventName: options \to name$

Resolves a canonical lowercase hyphenated Chicago event name from `{ explicitName, response, status }`, prioritizing non-generic `explicitName`, then non-generic `response.description`, then `StatusToEventName[status]`, and falling back to `"error"`.

### extractErrorMessage

$extractErrorMessage: content \to message$

Returns the trimmed `content.error` or `content.message` string when non-empty, or `undefined`.

### buildHttpChicagoEvent

$buildHttpChicagoEvent: options \to event$

Constructs a semantic Chicago error descriptor `{ name, scope, status, message, response }` from `{ response, status, scope, explicitName, fallbackMessage }`, extracting structured `{ error }` or `{ message }` details when available and defaulting to protocol-neutral `"HTTP <status> (<description>)"`.

### normalizeChicagoError

$normalizeChicagoError: error, options \to event$

Normalizes an `Error` instance, HTTP failure object, Sublime validation error (`"sublime: <reason>"`), or network failure into a `{ name, scope, status, message, response }` Chicago event descriptor (defaulting HTTP status messages to `"HTTP <status>"` and request errors to `"Request failed"`) and attaches it as `error.chicagoEvent` when `error` is an `Error` or plain object.

### createHttpError

$createHttpError: response, options \to error$

Constructs an `Error` instance from an HTTP `response` and optional `{ scope, explicitName, fallbackMessage }`, attaching `error.status`, `error.response`, `error.chicagoEvent`, and (when defined) `error.content`.
