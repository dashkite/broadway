import Altair from "@dashkite/altair"
import Provider from "@dashkite/belmont/provider"
import { isFunction, isString } from "@dashkite/joy/type"
import sky from "@dashkite/sky-sublime"
import Sublime from "@dashkite/sublime"

import {
  DescriptionToStatus
  NonFailureProtocolNames
  StatusToEventName
  buildHttpChicagoEvent
  createHttpError
  extractErrorMessage
  isHttpResponse
  normalizeChicagoError
  readSublimeContent
  resolveChicagoEventName
  resolveStatusFromResponse
} from "./chicago-errors"
import C from "./combinators"
import { parseLinks, parseNextLink } from "./links"
import { hasNonEmptyQuery, queryRulebase } from "./query-rules"

HTTP =
  Altair
    .make()
    .use Sublime.make [ sky, queryRulebase ]

SettledSuccessNames = new Set [
  "ok"
  "created"
  "no-content"
  "success"
]

normalizeBodySpecifier = ( data, specifier = {}) ->
  if ( data? ) && !( specifier.content? )
    { specifier..., data, content: data }
  else if data?
    { specifier..., data }
  else
    specifier

startCoroutine = ( provider, applyCombinator, reactor ) ->
  co = C.make.call provider, reactor
  applyCombinator co
  C.wildcard co
  C.start co

resolveFailureChicagoEvent = ( event, prior ) ->
  scope = event.scope ? prior?.scope
  if event.response?
    buildHttpChicagoEvent
      response: event.response
      scope: scope ? "response"
      explicitName: prior?.name
  else
    normalizeChicagoError event.error,
      scope: scope ? "request"
      explicitName: prior?.name

isValidDispatchWait = ( targetMethod, callback ) ->
  validMethod = ( isString targetMethod ) && ( targetMethod.trim().length > 0 )
  validCallback = ( !callback? ) || ( isFunction callback )
  validMethod && validCallback

class Broadway extends Provider

  decorateFailureEvent: ( event ) ->
    prior = @_lastSemanticError
    @_lastSemanticError = null
    if !( event.chicagoEvent? )
      event.chicagoEvent = resolveFailureChicagoEvent event, prior
    return

  publish: ( event ) ->
    if ( event?.name? ) && !( NonFailureProtocolNames.has event.name )
      @_lastSemanticError = { name: event.name, scope: event.scope }
    else if SettledSuccessNames.has event?.name
      @_lastSemanticError = null
    else if event?.name == "failure"
      @decorateFailureEvent event
    super event

  notifyOperationStarted: ( method ) ->
    if @_dispatchWaiters?.size > 0
      for waiter from Array.from @_dispatchWaiters
        waiter method
    return

  waitForNextDispatch: ( targetMethod, callback ) ->
    if isValidDispatchWait targetMethod, callback
      normalizedTarget = targetMethod.trim().toLowerCase()
      waiters = ( @_dispatchWaiters ?= new Set )
      waiter = ( method ) ->
        if method == normalizedTarget
          waiters.delete waiter
          callback?()
        return
      waiters.add waiter
      ->
        waiters.delete waiter
        return
    else
      throw new TypeError "Broadway.waitForNextDispatch requires a method name"

  get: ( specifier = {}) ->
    reactor = HTTP.get { resource: @locator, specifier... }
    startCoroutine @, C.get, reactor

  post: ( data, specifier = {}) ->
    bodySpecifier = normalizeBodySpecifier data, specifier
    reactor = HTTP.post { resource: @locator, bodySpecifier... }
    pending = startCoroutine @, C.post, reactor
    @notifyOperationStarted "post"
    pending

  put: ( data, specifier = {}) ->
    bodySpecifier = normalizeBodySpecifier data, specifier
    reactor = HTTP.put { resource: @locator, bodySpecifier... }
    pending = startCoroutine @, C.put, reactor
    @notifyOperationStarted "put"
    pending

  patch: ( data, specifier = {}) ->
    bodySpecifier = normalizeBodySpecifier data, specifier
    reactor = HTTP.patch { resource: @locator, bodySpecifier... }
    pending = startCoroutine @, C.patch, reactor
    @notifyOperationStarted "patch"
    pending

  delete: ( specifier = {}) ->
    reactor = HTTP.delete { resource: @locator, specifier... }
    pending = startCoroutine @, C.delete, reactor
    @notifyOperationStarted "delete"
    pending

export default Broadway

export {
  Broadway
  DescriptionToStatus
  NonFailureProtocolNames
  StatusToEventName
  buildHttpChicagoEvent
  createHttpError
  extractErrorMessage
  hasNonEmptyQuery
  isHttpResponse
  normalizeChicagoError
  parseLinks
  parseNextLink
  queryRulebase
  readSublimeContent
  resolveChicagoEventName
  resolveStatusFromResponse
}
