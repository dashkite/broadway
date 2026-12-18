# Broadway Interfaces

This document defines the architectural boundaries for `@dashkite/broadway`.
For method signatures and reactive event semantics, consult [Reference](reference.md) and the package [README](../README.md).

## Public Interface

The public interface exposes the `Broadway` HTTP resource provider class for `@dashkite/belmont` via the root `@dashkite/broadway` entry point (`src/index.coffee`).
Callers at this boundary are untrusted.
Public entry points MUST validate preconditions on locators, request payloads, and Altair request specifiers, failing fast on contract violations.
Remote HTTP responses (including `Location` headers and response bodies), discovered hypermedia descriptions from `@dashkite/scout`, and external `@dashkite/registry` services (`application` and `presence`) produce untrusted external outputs that MUST be validated at the protocol adapter or caller boundary.

- **Root Package Entry Point (`@dashkite/broadway`, `src/index.coffee`)**: Default-exports [`Broadway`](reference.md#broadway), extending `@dashkite/belmont/provider` (`Provider`) for `http` and `https` schemes across browser and Node runtimes:
  - [`get`](reference.md#get): Dispatches an HTTP `GET` request for `@locator` merged with optional `specifier` options and publishes a `resource`-scoped `value` event alongside the raw response event upon `"ok"`.
  - [`post`](reference.md#post): Dispatches an HTTP `POST` request submitting `data` and optional `specifier` options, publishing `"created"` events and resolving any returned `Location` header into a child Belmont resource.
  - [`put`](reference.md#put): Dispatches an HTTP `PUT` request submitting `data` and optional `specifier` options, publishing a `resource`-scoped `value` event on `"ok"` or a `created` event on `"created"`.
  - [`delete`](reference.md#delete): Dispatches an HTTP `DELETE` request with optional `specifier` options, publishing a `resource`-scoped `deleted` event on `"ok"` or `"no-content"`.
  - Inherited `@dashkite/belmont/provider` interface: Exposes `Broadway.make`, `publish`, `resolve`, `subscribe`, `url`, and `locator` for integration with `@dashkite/belmont/providers` and `@dashkite/belmont`.

## Internal Interfaces

Internal interfaces define the cross-module boundary between the `Broadway` provider class (`src/index.coffee`) and its reactive event coroutine combinators (`src/combinators.coffee`).
Callers at these boundaries are trusted.
Internal combinator stages assume they are bound to a valid `Broadway` instance wrapping an `@dashkite/altair` reactor and MUST NOT duplicate defensive guards.

- **Event Coroutine Combinators (`src/combinators.coffee`, default export `Combinators`)**:
  - `Combinators.make`: Wraps an `@dashkite/altair` reactor in an `@dashkite/reactive/event-coroutine` bound to the active `Broadway` provider and attaches the `"authenticate"` workflow handler via `@dashkite/registry` (`application` navigation and `presence` subscription).
  - `Combinators.get`: Registers the `"ok"` coroutine branch publishing the raw HTTP event and `{ name: "value", scope: "resource", value }`.
  - `Combinators.post`: Registers the `"created"` coroutine branch publishing the raw event, decoding any `Location` response header via `@dashkite/scout`, resolving the child resource via `@dashkite/belmont`, and publishing `resource`-scoped `created` events to both child and parent resources.
  - `Combinators.put`: Registers `"ok"` (`value`) and `"created"` (`created`) `resource`-scoped event handlers on the coroutine.
  - `Combinators.delete`: Registers the `"ok, no-content"` coroutine branch publishing `{ name: "deleted", scope: "resource" }` followed by the raw HTTP event.
  - `Combinators.wildcard`: Registers the `"*"` catch-all branch forwarding unhandled reactor events to `@publish`.
  - `Combinators.start`: Starts execution of the assembled `EventCoroutine`.

## Boundary Evolution

Boundaries remain fluid during active development.
Developers and agents MAY promote internal combinators to public subpath exports or consolidate public entry points provided they update the Contract Triad in lockstep:
1. Update Code: Add boundary precondition checks when promoting internal functions to the public surface, or remove redundant guards when demoting public exports to internal modules.
2. Update Tests: Add or update boundary rejection tests and Chicago Protocol conformance assertions in the corresponding test module while keeping `test/index.coffee` as a concise coordinator.
3. Update Documentation: Update both `docs/interfaces.md` and `docs/reference.md`.
