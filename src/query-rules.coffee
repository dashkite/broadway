import Athena from "@dashkite/athena"
import { isObject } from "@dashkite/joy/type"
import State from "@dashkite/sublime/state"

hasNonEmptyQuery = ( query ) ->
  if isObject query
    ( Object.values query ).some ( value ) -> value?
  else
    false

listQueryEntries = ( query ) ->
  if isObject query
    ( Object.entries query ).map ([ key, value ]) -> { key, value }
  else
    []

resolveBaseOrigin = ( state ) ->
  state._.api?.origin ? state.input.resource?.origin

applyExplicitUrl = ->
  base = resolveBaseOrigin @
  target = new URL ( String @input.explicitUrl ), base
  @output.url = target.toString()
  return

hasMissingQueryKey = ( state ) ->
  if state.output.url?
    url = new URL state.output.url
    !( url.searchParams.has @key )
  else
    false

appendQueryParam = ( state ) ->
  url = new URL state.output.url
  url.searchParams.set @key, String @value
  state.output.url = url.toString()
  return

createRuleSet = ->
  Athena.make
    initialize: ( state ) -> State.make state
    clone: ( state ) -> state.clone()
    equal: ( a, b ) -> a.equal b

buildQueryRequestRules = ->
  createRuleSet()
    .condition
      name: "has explicit url"
      run: -> @input.explicitUrl?
    .condition
      name: "has query map"
      run: -> hasNonEmptyQuery @input.query
    .condition
      name: "has output url"
      run: -> @output.url?
    .action
      name: "apply explicit url"
      when: [ "has output url", "has explicit url" ]
      run: applyExplicitUrl
    .each -> listQueryEntries @input.query
    .condition
      name: "has defined value"
      run: -> @value?
    .condition
      name: "missing query key"
      run: hasMissingQueryKey
    .action
      name: "append query param"
      when: [
        "has output url"
        "!has explicit url"
        "has query map"
        "has defined value"
        "missing query key"
      ]
      run: appendQueryParam
    .parent

queryRulebase =
  request: buildQueryRequestRules()
  response: createRuleSet()

export {
  hasNonEmptyQuery
  queryRulebase
}
