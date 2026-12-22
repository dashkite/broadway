import cors from "cors"
import express from "express"
import api from "./api"
import { state } from "./state"

makeAddress = ->
  ( Math.random().toString 36 )[ 2.. ]

sendJson = ( response, status, payload ) ->
  ( response.status status ).json payload

sendEmpty = ( response, status ) ->
  ( response.status status ).end()

filterPosts = ( query ) ->
  entries = Object.values state.posts
  if query.tag?
    entries.filter ( item ) -> item.tag == query.tag
  else
    entries

paginatePosts = ( entries, query ) ->
  start = if query.cursor? then Number query.cursor else 0
  if query.limit?
    end = start + ( Number query.limit )
    items = entries.slice start, end
    nextCursor = if end < entries.length then end else undefined
    { items, nextCursor }
  else
    { items: ( entries.slice start ), nextCursor: undefined }

buildNextLinkHeader = ( query, nextCursor ) ->
  params = new URLSearchParams
  if query.tag?
    params.set "tag", String query.tag
  if query.limit?
    params.set "limit", String query.limit
  params.set "cursor", String nextCursor
  "</posts?#{ params.toString() }>; rel=\"next\""

corsMiddleware = cors
  origin: true
  methods: [ "GET", "PUT", "POST", "PATCH", "DELETE" ]
  allowedHeaders: [ "authorization", "content-type" ]
  exposedHeaders: [ "location", "link", "www-authenticate" ]

app = express()
app.use corsMiddleware
app.use express.json()

app.get "/", ( request, response ) ->
  sendJson response, 200, api

app.get "/posts", ( request, response ) ->
  filtered = filterPosts request.query
  { items, nextCursor } = paginatePosts filtered, request.query
  if nextCursor?
    linkValue = buildNextLinkHeader request.query, nextCursor
    response.set "link", linkValue
  sendJson response, 200, items

app.post "/posts", ( request, response ) ->
  address = makeAddress()
  state.posts[ address ] = { address, request.body... }
  response.set "location", "/posts/#{ address }"
  sendJson response, 201, state.posts[ address ]

app.get "/posts/:address", ( request, response ) ->
  { address } = request.params
  post = state.posts[ address ]
  if post?
    sendJson response, 200, post
  else
    sendEmpty response, 404

app.put "/posts/:address", ( request, response ) ->
  { address } = request.params
  exists = state.posts[ address ]?
  state.posts[ address ] = { address, request.body... }
  if request.query.noContent == "true"
    sendEmpty response, 204
  else
    status = if exists then 200 else 201
    sendJson response, status, state.posts[ address ]

app.patch "/posts/:address", ( request, response ) ->
  { address } = request.params
  existing = state.posts[ address ]
  base = existing ? { address }
  updated = { base..., request.body... }
  state.posts[ address ] = updated
  if request.query.noContent == "true"
    sendEmpty response, 204
  else if existing?
    sendJson response, 200, updated
  else
    sendJson response, 201, updated

app.delete "/posts/:address", ( request, response ) ->
  { address } = request.params
  post = state.posts[ address ]
  delete state.posts[ address ]
  if request.query.noContent == "true"
    sendEmpty response, 204
  else
    sendJson response, 200, post

app.post "/events", ( request, response ) ->
  mode = request.body?.mode
  if mode == "ok"
    sendJson response, 200, { accepted: true, label: request.body?.label }
  else if mode == "empty"
    response.set "content-type", "application/json"
    sendEmpty response, 201
  else
    sendJson response, 201, { recorded: true, label: request.body?.label }

app.get "/protected", ( request, response ) ->
  authHeader = request.headers.authorization
  if authHeader?.toLowerCase() == state.requiredToken.toLowerCase()
    sendJson response, 200, { secret: "classified" }
  else
    response.set "www-authenticate", "Bearer realm=\"broadway\""
    sendJson response, 401, { error: "Authentication required" }

app.get "/failures/:code", ( request, response ) ->
  code = Number request.params.code
  if code == 200
    sendJson response, 200, { recovered: true }
  else if code == 403
    sendJson response, 403, { error: "Access denied for actor" }
  else if code == 422
    sendJson response, 422, { message: "Title must not be blank" }
  else
    sendJson response, 500, {}

Servers =

  start: ( port = 3001 ) ->
    new Promise ( resolve ) =>
      @_server = app.listen port, resolve

  stop: ->
    new Promise ( resolve ) =>
      @_server.close resolve

export default Servers
