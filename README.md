# Broadway

*Chicago System HTTP Provider*

[![Hippocratic License HL3-CORE](https://img.shields.io/static/v1?label=Hippocratic%20License&message=HL3-CORE&labelColor=5e2751&color=bc8c3d)](https://firstdonoharm.dev/version/3/0/core.html)

Broadway is the HTTP resource provider for `@dashkite/belmont` in the Chicago System. It composes `@dashkite/altair`, `@dashkite/sublime`, and `@dashkite/sky-sublime` to execute HTTP operations and publish semantic Chicago Event Protocol streams.

## Features

- Translates `GET`, `POST`, `PUT`, `PATCH` (RFC 5789), and `DELETE` operations into reactive Chicago Protocol events (`value`, `created`, `deleted`).
- Supports RFC 3986 and RFC 9110 `specifier.query` parameters and `specifier.explicitUrl` cursor pagination via `@dashkite/broadway/query-rules`.
- Parses RFC 8288 `Link` headers (`parseLinks`, `parseNextLink`) via `@dashkite/broadway/links`.
- Guards `204 No Content` and empty-body responses (`readSublimeContent`) and normalizes HTTP and network failures into `event.chicagoEvent` descriptors via `@dashkite/broadway/chicago-errors`.
- Handles `401` `"authenticate"` challenges safely across interactive and headless runtimes, automatically cleaning up `presence` subscriptions, and exposes `waitForNextDispatch` write-queue barriers.

## Installation

```bash
pnpm install @dashkite/broadway
```

## Usage

```coffee
import Providers from "@dashkite/belmont/providers"
import Broadway, { parseNextLink } from "@dashkite/broadway"
import Resource from "@dashkite/belmont"

# Register Broadway for http and https
Providers.add "http", Broadway
Providers.add "https", Broadway

# Resolve and query an HTTP resource
posts = await Resource.resolve
  origin: "https://api.example.com"
  name: "posts"
  bindings: {}

posts.subscribe ( event ) ->
  if ( event.scope == "resource" ) && ( event.name == "value" )
    console.log "Posts:", event.value
  else if event.name == "ok"
    nextUrl = parseNextLink event.response.headers
    console.log "Next cursor:", nextUrl if nextUrl?

posts.get { query: { tag: "featured", limit: 10 }}
```

## Other Resources

- [Interfaces](docs/interfaces.md)
- [Reference](docs/reference.md)
- [Usage Guides](docs/recipes.md)
- [Technical Notes](docs/technical-notes.md)
- [Testing](docs/testing.md)

## Status

Not suitable for production use. Please report bugs and feature requests via the issue tracker.
