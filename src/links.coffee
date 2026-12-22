import Generic from "@dashkite/generic"
import { Link } from "@dashkite/http-headers"
import {
  isAny
  isArray
  isFunction
  isObject
  isString
} from "@dashkite/joy/type"

hasHeaderGetter = ( value ) ->
  isFunction value?.get

readObjectLinkHeader = ( headers ) ->
  headers.data?.link ?
    headers.data?.Link ?
    headers.link ?
    headers.Link

readRawLinkHeader =
  ( Generic.make "readRawLinkHeader" )
    .define [ isAny ], -> undefined
    .define [ isObject ], readObjectLinkHeader
    .define [ hasHeaderGetter ], ( headers ) -> headers.get "link"

isParsedLinkEntry = ( entry ) ->
  ( isObject entry ) && ( isString entry.uri )

parseLinkString = ( raw ) ->
  trimmed = raw.trim()
  if trimmed.length > 0
    ( try Link.parse trimmed ) ? []
  else
    []

parseLinkArray = ( entries ) ->
  if entries.length == 0
    []
  else if entries.every isParsedLinkEntry
    entries
  else
    parseLinkString ( entries.join ", " )

parseLinkValue =
  ( Generic.make "parseLinkValue" )
    .define [ isAny ], -> []
    .define [ isString ], parseLinkString
    .define [ isArray ], parseLinkArray

readRelParameter = ( parameters ) ->
  if isObject parameters
    if isString parameters.rel
      parameters.rel
    else
      matched = ( Object.entries parameters ).find ([ key ]) ->
        key.toLowerCase() == "rel"
      matched?[ 1 ]
  else
    undefined

hasNextRelation = ( entry ) ->
  rawRel = readRelParameter entry?.parameters
  if isString rawRel
    relations = rawRel.toLowerCase().split /\s+/
    "next" in relations
  else
    false

parseLinks = ( headers ) ->
  parseLinkValue ( readRawLinkHeader headers )

parseNextLink = ( headers ) ->
  entries = parseLinks headers
  match = entries.find hasNextRelation
  match?.uri

export {
  parseLinks
  parseNextLink
}
