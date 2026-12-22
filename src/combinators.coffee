import Belmont from "@dashkite/belmont"
import { isFunction, isString } from "@dashkite/joy/type"
import EventCoroutine from "@dashkite/reactive/event-coroutine"
import Registry from "@dashkite/registry"
import Scout from "@dashkite/scout"
import { readSublimeContent } from "./chicago-errors"

unsubscribePresence = ( presence, subscription ) ->
  if isFunction presence?.unsubscribe
    try
      presence.unsubscribe subscription
    catch
      undefined
  else if isFunction subscription?.close
    try
      subscription.close()
    catch
      undefined
  return

waitForPresence = ->
  application = await Registry.get "application"
  presence = await Registry.get "presence"
  subscription = presence.subscribe()
  outcome = false
  try
    application.navigate name: "connect"
    for await event from subscription
      if event.name == "connect"
        outcome = true
        break
      else if event.name == "rejected"
        outcome = false
        break
  finally
    unsubscribePresence presence, subscription
  outcome

handleAuthenticate = ->
  hasApplication = Registry.hasValue "application"
  hasPresence = Registry.hasValue "presence"
  if hasApplication && hasPresence
    await waitForPresence()
  else
    false

readLocationHeader = ( response ) ->
  headers = response?.headers
  raw =
    if isFunction headers?.get
      headers.get "location"
    else
      headers?.location ? headers?.Location
  if ( isString raw ) && ( raw.trim().length > 0 )
    raw.trim()
  else
    undefined

resolveLocationLocator = ( origin, location ) ->
  url = new URL location, origin
  api = await Scout.discover url.origin
  locator = Scout.decode url.pathname, api
  if locator?
    locator.origin = url.origin
    locator
  else
    undefined

publishCreatedWithLocation = ( provider, value, location ) ->
  locator = await resolveLocationLocator provider.locator.origin, location
  if locator?
    child = await Belmont.resolve locator
    child.publish
      name: "created"
      scope: "resource"
      value: value
    provider.publish
      name: "created"
      scope: "resource"
      value: value
      locator: locator
  else
    provider.publish
      name: "created"
      scope: "resource"
      value: value
  return

publishValueOnOk = ( event ) ->
  @publish event
  @publish
    name: "value"
    scope: "resource"
    value: readSublimeContent event.response
  return

publishCreatedOnResponse = ( event ) ->
  @publish event
  @publish
    name: "created"
    scope: "resource"
    value: readSublimeContent event.response
  return

publishEmptyValueOnNoContent = ( event ) ->
  @publish event
  @publish
    name: "value"
    scope: "resource"
    value: undefined
  return

publishPostCreated = ( event ) ->
  @publish event
  value = readSublimeContent event.response
  location = readLocationHeader event.response
  if location?
    await publishCreatedWithLocation @, value, location
  else
    @publish
      name: "created"
      scope: "resource"
      value: value
  return

attachMutationHandlers = ( co ) ->
  co
    .when "ok", publishValueOnOk
    .when "created", publishCreatedOnResponse
    .when "no-content", publishEmptyValueOnNoContent

Combinators =

  make: ( reactor ) ->
    ( EventCoroutine.make reactor )
      .bind @
      .when "authenticate", handleAuthenticate

  get: ( co ) ->
    co.when "ok", publishValueOnOk

  post: ( co ) ->
    co
      .when "created", publishPostCreated
      .when "ok", publishValueOnOk

  put: attachMutationHandlers

  patch: attachMutationHandlers

  delete: ( co ) ->
    co.when "ok, no-content", ( event ) ->
      @publish name: "deleted", scope: "resource"
      @publish event
      return

  wildcard: ( co ) ->
    co.when "*", ( event ) ->
      @publish event
      return

  start: ( co ) ->
    co.start()

export default Combinators
