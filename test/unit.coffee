import { test } from "@dashkite/amen"
import assert from "@dashkite/assert"
import { isError } from "@dashkite/joy/type"

import DefaultBroadway, {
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
} from "@dashkite/broadway"
import * as SubpathErrors from "@dashkite/broadway/chicago-errors"
import * as SubpathLinks from "@dashkite/broadway/links"
import * as SubpathQuery from "@dashkite/broadway/query-rules"

makeThrowingResponse = ( extra = {}) ->
  response = { status: 200, extra... }
  Object.defineProperty response, "content",
    get: -> throw new Error "Unexpected body parse"
  response

export default ->
  test "Unit & Subpath Contracts", [

    test "root and subpath exports expose identical symbols", ->
      assert.equal DefaultBroadway, Broadway
      assert.equal parseLinks, SubpathLinks.parseLinks
      assert.equal parseNextLink, SubpathLinks.parseNextLink
      assert.equal readSublimeContent, SubpathErrors.readSublimeContent
      assert.equal normalizeChicagoError, SubpathErrors.normalizeChicagoError
      assert.equal createHttpError, SubpathErrors.createHttpError
      assert.equal hasNonEmptyQuery, SubpathQuery.hasNonEmptyQuery
      assert.equal queryRulebase, SubpathQuery.queryRulebase

    test "hasNonEmptyQuery detects defined query entries", ->
      assert.equal ( hasNonEmptyQuery undefined ), false
      assert.equal ( hasNonEmptyQuery null ), false
      assert.equal ( hasNonEmptyQuery "limit=2" ), false
      assert.equal ( hasNonEmptyQuery {}), false
      assert.equal ( hasNonEmptyQuery { tag: undefined, page: null }), false
      assert.equal ( hasNonEmptyQuery { page: 0 }), true
      assert.equal ( hasNonEmptyQuery { filter: "" }), true

    test "parseLinks and parseNextLink handle RFC 8288 Link headers", ->
      prevLink = "</posts?cursor=1>; rel=\"prev\""
      nextLink = "</posts?cursor=2>; rel=\"preload next\""
      fetchHeaders = new Headers { link: "#{ prevLink }, #{ nextLink }" }
      entries = parseLinks fetchHeaders
      assert.equal entries.length, 2
      assert.equal ( parseNextLink fetchHeaders ), "/posts?cursor=2"

      upperHeaders = { Link: "</p?c=9>; REL=\"NEXT\"" }
      assert.equal ( parseNextLink upperHeaders ), "/p?c=9"

      nestedHeaders =
        data:
          link: [ "</a>; rel=\"prev\"", "</b>; rel=\"next\"" ]
      assert.equal ( parseNextLink nestedHeaders ), "/b"

      preParsed = [{ uri: "/ready", parameters: { rel: "next" }}]
      assert.deepEqual ( parseLinks { link: preParsed }), preParsed
      assert.equal ( parseNextLink { link: preParsed }), "/ready"
      assert.deepEqual ( parseLinks undefined ), []
      assert.deepEqual ( parseLinks { link: "   " }), []
      onlyPrev = { link: "</only-prev>; rel=\"prev\"" }
      assert.equal ( parseNextLink onlyPrev ), undefined

    test "readSublimeContent safely handles 204 and empty buffers", ->
      assert.equal ( readSublimeContent undefined ), undefined
      noContent = makeThrowingResponse { status: 204 }
      assert.equal ( readSublimeContent noContent ), undefined

      nullBody = makeThrowingResponse { output: { content: null }}
      assert.equal ( readSublimeContent nullBody ), undefined

      blankBody = makeThrowingResponse { output: { content: "  \n " }}
      assert.equal ( readSublimeContent blankBody ), undefined

      zeroBytes = makeThrowingResponse { output: { content: new Uint8Array 0 }}
      assert.equal ( readSublimeContent zeroBytes ), undefined

      zeroBuffer = makeThrowingResponse
        output: { content: new ArrayBuffer 0 }
      assert.equal ( readSublimeContent zeroBuffer ), undefined

      fallbackRaw = makeThrowingResponse { output: { content: "raw-text" }}
      assert.equal ( readSublimeContent fallbackRaw ), "raw-text"

      fallbackData = makeThrowingResponse { data: { content: { ok: true }}}
      assert.deepEqual ( readSublimeContent fallbackData ), { ok: true }

      directResponse = { status: 200, content: { id: 1 }}
      assert.deepEqual ( readSublimeContent directResponse ), { id: 1 }

    test "isHttpResponse and status tables classify HTTP outcomes", ->
      assert.equal ( isHttpResponse { ok: true, status: 200 }), true
      assert.equal ( isHttpResponse { ok: false, status: 404 }), true
      assert.equal ( isHttpResponse { ok: "yes", status: 200 }), false
      assert.equal ( isHttpResponse null ), false
      assert.equal DescriptionToStatus[ "not found" ], 404
      assert.equal StatusToEventName[ 422 ], "unprocessable-entity"
      assert.equal ( NonFailureProtocolNames.has "authenticate" ), true
      assert.equal ( resolveStatusFromResponse { status: 409 }), 409
      badGateway = { description: "Bad Gateway" }
      assert.equal ( resolveStatusFromResponse badGateway ), 502
      assert.equal ( resolveStatusFromResponse {}), 500
      assert.equal ( extractErrorMessage { error: "  Denied " }), "Denied"
      blankErr = { error: " ", message: "Invalid" }
      assert.equal ( extractErrorMessage blankErr ), "Invalid"
      assert.equal ( extractErrorMessage {}), undefined

    test "Chicago error normalizers emit protocol-neutral defaults", ->
      built = buildHttpChicagoEvent
        response: { status: 404, description: "Not Found" }
      assert.equal built.name, "not-found"
      assert.equal built.scope, "response"
      assert.equal built.status, 404
      assert.equal built.message, "HTTP 404 (Not Found)"

      httpErr = createHttpError
        status: 409
        description: "Conflict"
        content: { error: "Handle already taken" }
      assert ( isError httpErr )
      assert.equal httpErr.status, 409
      assert.equal httpErr.message, "Handle already taken"
      assert.equal httpErr.chicagoEvent.name, "conflict"
      assert.equal ( normalizeChicagoError httpErr ), httpErr.chicagoEvent

      plainHttp = { status: 503 }
      normalizedHttp = normalizeChicagoError plainHttp
      assert.equal normalizedHttp.name, "service-unavailable"
      assert.equal normalizedHttp.message, "HTTP 503"
      assert.equal plainHttp.chicagoEvent, normalizedHttp

      sublimeErr = new Error "sublime: ill-formed authorization"
      normalizedSublime = normalizeChicagoError sublimeErr
      assert.equal normalizedSublime.name, "ill-formed-authorization"
      assert.equal normalizedSublime.scope, "request"
      assert.equal normalizedSublime.status, undefined
      assert.equal sublimeErr.chicagoEvent, normalizedSublime

      resolvedName = resolveChicagoEventName
        explicitName: "http-error"
        status: 403
      assert.equal resolvedName, "forbidden"

    test "waitForNextDispatch validates method name preconditions", ->
      provider = Broadway.make
        url: "http://localhost:3001/posts"
        locator:
          origin: "http://localhost:3001"
          name: "posts"
          bindings: {}
      threwEmpty = false
      try
        provider.waitForNextDispatch ""
      catch error
        threwEmpty = isError error
      assert.equal threwEmpty, true

      threwCallback = false
      try
        provider.waitForNextDispatch "post", "not-a-function"
      catch error
        threwCallback = isError error
      assert.equal threwCallback, true

  ]
