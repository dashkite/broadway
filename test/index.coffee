import "@dashkite/altair/install"
import { test } from "@dashkite/amen"
import print from "@dashkite/amen-console"

import Resource from "@dashkite/belmont"
import Providers from "@dashkite/belmont/providers"
import conformance from "@dashkite/belmont/test/conformance"

import Broadway from "../src"
import configuration from "./configuration"
import httpTests from "./http"
import Servers from "./server"
import unitTests from "./unit"

{ origin } = configuration

Providers.add "https", Broadway
Providers.add "http", Broadway

factory =

  existing: ->
    resource: await Resource.resolve
      origin: origin
      name: "post"
      bindings: { address: "123" }

  missing: ->
    resource: await Resource.resolve
      origin: origin
      name: "post"
      bindings: { address: "missing" }

  creatable: ->
    resource: await Resource.resolve
      origin: origin
      name: "posts"
      bindings: {}
    data: { title: "New Post", body: "I'm a teapot" }

  unsupported: ->
    resource: await Resource.resolve
      origin: origin
      name: "post"
      bindings: { address: "123" }
    method: "post"

do ->
  await Servers.start()
  try
    result = await test "Broadway", [
      conformance factory
      unitTests()
      httpTests { origin }
    ]
    print result
  finally
    await Servers.stop()
  return
