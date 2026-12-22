import { test } from "@dashkite/amen"
import assert from "@dashkite/assert"
import Resource from "@dashkite/belmont"
import Topic from "@dashkite/reactive/topic"
import Registry from "@dashkite/registry"

import { parseLinks, parseNextLink } from "@dashkite/broadway"

collectEvents = ( resource, invoke ) ->
  subscription = resource.subscribe()
  recorded = []
  reader = do ->
    for await event from subscription
      recorded.push event
    return
  response = undefined
  try
    response = await invoke resource
  finally
    subscription.close()
    await reader
  { recorded, response }

findResourceEvent = ( recorded, name ) ->
  recorded.find ( event ) ->
    ( event.scope == "resource" ) && ( event.name == name )

findNamedEvent = ( recorded, name ) ->
  recorded.find ( event ) -> event.name == name

createTrackedPresence = ->
  topic = Topic.make()
  tracker =
    unsubscribeCount: 0
    subscribe: -> topic.subscribe()
    unsubscribe: ( subscription ) ->
      tracker.unsubscribeCount += 1
      subscription.close()
      return
    publish: ( event ) ->
      topic.publish event
      return
  tracker

createTestAuthorizers = ( readToken ) ->
  provider =
    matches: -> readToken()?
    get: ->
      token = readToken()
      if token?
        { scheme: "Bearer", token }
      else
        undefined
  supported: ( challenges ) ->
    if readToken()? then challenges else []
  query: ->
    if readToken()? then provider else undefined
  get: -> provider.get()
  authorization: ->
    token = readToken()
    if token? then { scheme: "Bearer", token } else undefined

export default ({ origin }) ->
  test "HTTP RFC & Chicago Protocol Extensions", [

    test "authenticate handles missing services, retry, and cleanup", ->
      activeToken = null
      allowConnect = false
      Registry.set "authorizers", ( createTestAuthorizers -> activeToken )

      protectedResource = await Resource.resolve
        origin: origin
        name: "protected"
        bindings: {}

      initial = await collectEvents protectedResource, ( res ) -> res.get()
      initialFail = findNamedEvent initial.recorded, "failure"
      assert initialFail?
      assert.equal initialFail.chicagoEvent?.name, "unauthorized"
      assert.equal initialFail.chicagoEvent?.status, 401
      assert.equal initialFail.chicagoEvent?.message, "Authentication required"

      navigations = []
      presence = createTrackedPresence()
      application =
        navigate: ( destination ) ->
          navigations.push destination
          if allowConnect
            activeToken = "valid-token"
            queueMicrotask -> presence.publish { name: "connect" }
          else
            queueMicrotask -> presence.publish { name: "rejected" }
          return

      Registry.set "application", application

      partial = await collectEvents protectedResource, ( res ) -> res.get()
      assert.equal navigations.length, 0
      assert ( findNamedEvent partial.recorded, "failure" )?

      Registry.set "presence", presence

      rejected = await collectEvents protectedResource, ( res ) -> res.get()
      assert.equal navigations.length, 1
      assert.equal navigations[ 0 ].name, "connect"
      assert.equal presence.unsubscribeCount, 1
      rejectedFailure = findNamedEvent rejected.recorded, "failure"
      assert.equal rejectedFailure?.chicagoEvent?.name, "unauthorized"

      allowConnect = true
      connected = await collectEvents protectedResource, ( res ) -> res.get()
      assert.equal navigations.length, 2
      assert.equal presence.unsubscribeCount, 2
      valueEvent = findResourceEvent connected.recorded, "value"
      assert valueEvent?
      assert.deepEqual valueEvent.value, { secret: "classified" }

    test "query, Link rel=next, and explicitUrl paginate collections", ->
      posts = await Resource.resolve { origin, name: "posts", bindings: {}}

      featured = await collectEvents posts, ( res ) ->
        res.get { query: { tag: "featured" }}
      featuredValue = findResourceEvent featured.recorded, "value"
      assert.equal featuredValue.value.length, 1
      assert.equal featuredValue.value[ 0 ].address, "f1"

      pageOne = await collectEvents posts, ( res ) ->
        res.get { query: { tag: "paged", limit: 2 }}
      okEvent = findNamedEvent pageOne.recorded, "ok"
      pageOneValue = findResourceEvent pageOne.recorded, "value"
      assert.equal pageOneValue.value.length, 2
      links = parseLinks okEvent.response.headers
      assert.equal links.length, 1
      nextUrl = parseNextLink okEvent.response.headers
      assert.equal nextUrl, "/posts?tag=paged&limit=2&cursor=2"

      pageTwo = await collectEvents posts, ( res ) ->
        res.get { explicitUrl: nextUrl }
      pageTwoValue = findResourceEvent pageTwo.recorded, "value"
      assert.equal pageTwoValue.value.length, 1
      assert.equal pageTwoValue.value[ 0 ].address, "p3"

    test "PATCH and PUT support 200 OK payloads and 204 empty bodies", ->
      item = await Resource.resolve
        origin: origin
        name: "post"
        bindings: { address: "patchable" }

      patched = await collectEvents item, ( res ) ->
        res.patch { title: "Patched Title" }
      patchedValue = findResourceEvent patched.recorded, "value"
      assert.equal patchedValue.value.title, "Patched Title"
      assert.equal patchedValue.value.summary, "Original Summary"

      silentPatch = await collectEvents item, ( res ) ->
        res.patch undefined,
          content: { summary: "Silent Update" }
          query: { noContent: "true" }
      silentPatchValue = findResourceEvent silentPatch.recorded, "value"
      assert silentPatchValue?
      assert.equal silentPatchValue.value, undefined

      silentPut = await collectEvents item, ( res ) ->
        res.put { title: "Put 204" }, { query: { noContent: "true" }}
      silentPutValue = findResourceEvent silentPut.recorded, "value"
      assert silentPutValue?
      assert.equal silentPutValue.value, undefined

    test "POST handles 201 with or without Location and 200 OK", ->
      posts = await Resource.resolve { origin, name: "posts", bindings: {}}
      located = await collectEvents posts, ( res ) ->
        res.post { title: "Located Child", tag: "new" }
      createdParent = findResourceEvent located.recorded, "created"
      assert createdParent?.locator?
      assert.equal createdParent.locator.name, "post"
      assert.equal createdParent.value.title, "Located Child"

      eventsResource = await Resource.resolve
        origin: origin
        name: "events"
        bindings: {}
      noLoc = await collectEvents eventsResource, ( res ) ->
        res.post { label: "audit-entry" }
      noLocCreated = findResourceEvent noLoc.recorded, "created"
      assert noLocCreated?
      assert.equal noLocCreated.locator, undefined
      expectedAudit = { recorded: true, label: "audit-entry" }
      assert.deepEqual noLocCreated.value, expectedAudit

      emptyCreated = await collectEvents eventsResource, ( res ) ->
        res.post { mode: "empty" }
      emptyEvent = findResourceEvent emptyCreated.recorded, "created"
      assert emptyEvent?
      assert.equal emptyEvent.value, undefined

      postOk = await collectEvents eventsResource, ( res ) ->
        res.post { mode: "ok", label: "command" }
      postOkValue = findResourceEvent postOk.recorded, "value"
      expectedOk = { accepted: true, label: "command" }
      assert.deepEqual postOkValue.value, expectedOk

    test "failure events attach semantic chicagoEvent metadata", ->
      forbiddenRes = await Resource.resolve
        origin: origin
        name: "failure"
        bindings: { code: "403" }
      forbidden = await collectEvents forbiddenRes, ( res ) -> res.get()
      forbiddenFail = findNamedEvent forbidden.recorded, "failure"
      assert.equal forbiddenFail?.chicagoEvent?.name, "forbidden"
      assert.equal forbiddenFail?.chicagoEvent?.scope, "response"
      assert.equal forbiddenFail?.chicagoEvent?.status, 403
      expectedMsg = "Access denied for actor"
      assert.equal forbiddenFail?.chicagoEvent?.message, expectedMsg

      invalidRes = await Resource.resolve
        origin: origin
        name: "failure"
        bindings: { code: "422" }
      invalid = await collectEvents invalidRes, ( res ) -> res.get()
      invalidFail = findNamedEvent invalid.recorded, "failure"
      assert.equal invalidFail?.chicagoEvent?.name, "unprocessable-entity"
      expectedInvalid = "Title must not be blank"
      assert.equal invalidFail?.chicagoEvent?.message, expectedInvalid

      okRes = await Resource.resolve
        origin: origin
        name: "failure"
        bindings: { code: "200" }
      await okRes.get()
      assert.equal okRes._lastSemanticError, null

    test "waitForNextDispatch fires once and honors unsubscribe", ->
      item = await Resource.resolve
        origin: origin
        name: "post"
        bindings: { address: "dispatchable" }
      dispatched = []
      item.waitForNextDispatch "PATCH", -> dispatched.push "patch"
      cancelDelete = item.waitForNextDispatch "delete", ->
        dispatched.push "delete"
      cancelDelete()

      await item.patch { title: "First Patch" }
      await item.patch { title: "Second Patch" }
      await item.delete { query: { noContent: "true" }}
      assert.deepEqual dispatched, [ "patch" ]

  ]
