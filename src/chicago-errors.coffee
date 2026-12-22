import {
  isArrayBuffer
  isBoolean
  isError
  isObject
  isString
  isSynonymousKind
} from "@dashkite/joy/type"

StatusToEventName =
  400: "bad-request"
  401: "unauthorized"
  403: "forbidden"
  404: "not-found"
  405: "method-not-allowed"
  409: "conflict"
  422: "unprocessable-entity"
  429: "too-many-requests"
  500: "internal-server-error"
  502: "bad-gateway"
  503: "service-unavailable"
  504: "gateway-timeout"

buildDescriptionToStatus = ( table ) ->
  mapping = {}
  for [ code, name ] from Object.entries table
    numeric = Number code
    mapping[ name ] = numeric
    mapping[ name.replace /-/g, " " ] = numeric
  mapping

DescriptionToStatus = buildDescriptionToStatus StatusToEventName

GenericDescriptions = new Set [
  "http error", "http-error"
  "resource error", "resource-error"
  "resource load failed", "resource-load-failed"
]

NonFailureProtocolNames = new Set [
  "cache-hit", "cache-miss", "retry", "authenticate"
  "ok", "created", "no-content"
  "value", "deleted", "success", "failure"
]

KebabIdentifierPattern = /^[a-z][a-z0-9-]*$/
SublimeErrorPattern = /^(?:Error:\s*)?sublime:\s*(.+)$/i

isEmptyBinary = ( raw ) ->
  isBinary = ( isArrayBuffer raw ) || ( ArrayBuffer.isView raw )
  isBinary && ( raw.byteLength == 0 )

isEmptyString = ( raw ) ->
  ( isString raw ) && ( raw.trim().length == 0 )

hasNonEmptyRawBody = ( raw ) ->
  ( raw? ) && !( isEmptyString raw ) && !( isEmptyBinary raw )

readOutputContent = ( response ) ->
  raw = response.output.content
  if hasNonEmptyRawBody raw
    try response.content catch then raw
  else
    undefined

readDirectContent = ( response ) ->
  try response.content catch then response.data?.content

readSublimeContent = ( response ) ->
  if ( response? ) && ( response.status != 204 )
    if response.output?
      readOutputContent response
    else
      readDirectContent response
  else
    undefined

isHttpResponse = ( candidate ) ->
  ( candidate? ) &&
    ( isBoolean candidate.ok ) &&
    ( Number.isFinite candidate.status )

nonEmptyTrimmed = ( candidate ) ->
  if isString candidate
    trimmed = candidate.trim()
    if trimmed.length > 0 then trimmed else undefined
  else
    undefined

toKebabIdentifier = ( raw ) ->
  if isString raw
    normalized =
      raw
        .trim()
        .toLowerCase()
        .replace /[^a-z0-9]+/g, "-"
        .replace /^-+|-+$/g, ""
    if KebabIdentifierPattern.test normalized then normalized else undefined
  else
    undefined

extractErrorMessage = ( content ) ->
  ( nonEmptyTrimmed content?.error ) ? ( nonEmptyTrimmed content?.message )

resolveStatusFromResponse = ( response ) ->
  if Number.isFinite response?.status
    response.status
  else if isString response?.description
    key = response.description.toLowerCase().trim()
    DescriptionToStatus[ key ] ? 500
  else
    500

resolveExplicitEventName = ( explicitName ) ->
  isCandidate = ( isString explicitName ) &&
    !( NonFailureProtocolNames.has explicitName )
  if isCandidate
    normalized = toKebabIdentifier explicitName
    if ( normalized? ) && !( GenericDescriptions.has normalized )
      normalized
    else
      undefined
  else
    undefined

resolveDescriptionEventName = ( response ) ->
  if isString response?.description
    rawDesc = response.description.trim().toLowerCase()
    if !( GenericDescriptions.has rawDesc )
      toKebabIdentifier rawDesc
    else
      undefined
  else
    undefined

resolveChicagoEventName = ({ explicitName, response, status } = {}) ->
  ( resolveExplicitEventName explicitName ) ?
    ( resolveDescriptionEventName response ) ?
    StatusToEventName[ status ] ?
    "error"

normalizeNetworkErrorName = ( error ) ->
  if isString error?.message
    matched = error.message.match SublimeErrorPattern
    if matched?
      ( toKebabIdentifier matched[ 1 ]) ? "error"
    else
      "error"
  else
    "error"

buildHttpChicagoEvent = ({
  response, status, scope, explicitName, fallbackMessage
} = {}) ->
  resolvedStatus = status ? ( resolveStatusFromResponse response )
  detail = extractErrorMessage ( readSublimeContent response )
  description = response?.description ? "http error"
  defaultMsg = "HTTP #{ resolvedStatus } (#{ description })"
  name = resolveChicagoEventName
    explicitName: explicitName
    response: response
    status: resolvedStatus
  {
    name
    scope: scope ? "response"
    status: resolvedStatus
    message: detail ? fallbackMessage ? defaultMsg
    response
  }

isAttachableTarget = ( target ) ->
  ( isError target ) ||
    ( isSynonymousKind Error, target ) ||
    ( isObject target )

attachChicagoEvent = ( target, chicagoEvent ) ->
  if isAttachableTarget target
    target.chicagoEvent = chicagoEvent
  chicagoEvent

normalizeHttpObjectError = ( error, options = {}) ->
  rawMessage = nonEmptyTrimmed error?.message
  status = error?.status ? ( resolveStatusFromResponse error?.response )
  content = error?.content ? ( readSublimeContent error?.response )
  detail = extractErrorMessage content
  name = resolveChicagoEventName
    explicitName: options.explicitName
    response: error?.response
    status: status
  chicagoEvent =
    name: name
    scope: options.scope ? error?.scope ? "response"
    status: status
    message: detail ? rawMessage ? "HTTP #{ status }"
    response: error?.response
  attachChicagoEvent error, chicagoEvent

hasHttpFailureShape = ( error ) ->
  ( error?.response? ) || ( Number.isFinite error?.status )

normalizeNetworkError = ( error, options = {}) ->
  rawMessage = ( nonEmptyTrimmed error?.message ) ? "Request failed"
  explicit = resolveExplicitEventName options.explicitName
  chicagoEvent =
    name: explicit ? ( normalizeNetworkErrorName error )
    scope: options.scope ? "request"
    status: undefined
    message: rawMessage
    response: undefined
  attachChicagoEvent error, chicagoEvent

normalizeChicagoError = ( error, options = {}) ->
  if error?.chicagoEvent?
    error.chicagoEvent
  else if hasHttpFailureShape error
    normalizeHttpObjectError error, options
  else
    normalizeNetworkError error, options

createHttpError = ( response, options = {}) ->
  chicagoEvent = buildHttpChicagoEvent
    response: response
    scope: options.scope
    explicitName: options.explicitName
    fallbackMessage: options.fallbackMessage
  content = readSublimeContent response
  error = new Error chicagoEvent.message
  error.status = chicagoEvent.status
  error.response = response
  if content?
    error.content = content
  error.chicagoEvent = chicagoEvent
  error

export {
  DescriptionToStatus, NonFailureProtocolNames, StatusToEventName
  buildHttpChicagoEvent, createHttpError, extractErrorMessage
  isHttpResponse, normalizeChicagoError, readSublimeContent
  resolveChicagoEventName, resolveStatusFromResponse
}
