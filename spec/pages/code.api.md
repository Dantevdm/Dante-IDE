---
id: code.api
title: API requests
phrases: [postman, postman collection, api requests, api client, send a request]
---
# API requests

Opening a Postman collection in Code shows it as a place to try the API: its folders and requests on the left, the request being edited above and its answer below, with Raw JSON a click away.

## Highlights
- Send any request with Command Return and read the answer, coloured and searchable.
- Variables say where each value comes from, and which ones are missing before you send.
- Run all sends a folder or the whole collection one request after another.

## Shows
- A collection is a `.postman_collection.json` file, or any `.json` file whose start names Postman's schema or has `_postman_id` beside `item` (v2.0 and v2.1).
- The header: the collection's name and request count, the environment picker (every `*.postman_environment.json` in the project; the only one is chosen by itself, the choice is remembered per collection on this Mac), Variables, Run all and Raw JSON.
- The sidebar: a filter (name, URL or method), folders that fold with their request counts and a Run button on hover, and requests with a method badge coloured by method, the last answer's status and a dot when edited since the file was saved.
- The request: its name, Edited and Revert when changed, the method and URL with Send, the URL with every variable filled in, a warning naming each `{{variable}}` without a value (it opens Variables), and problems such as an auth type Dante can't sign with.
- The request's tabs: Params (query and `:path` variables), Headers, Body (none, raw with a language and Beautify for JSON, URL-encoded, form data, GraphQL query and variables), Auth (inherit, none, bearer, basic, API key in a header or the query; inherited auth names the folder or collection it comes from), Docs, Scripts (shown, never run) and Examples (the collection's saved answers), the last three only when there's something in them.
- The answer: the status coloured by class, time and size, then Body (Pretty or Raw for JSON, images as pictures, other text coloured by its content type, ⌘F to find), Headers, and Request (what was sent, credentials masked, and where a redirect ended).
- A folder run: each request in order with its status, time and URL, or why it failed; counts of passed and failed.
- In Raw JSON, a bar over the editor with Open API view.

## Actions
- Choose a request; edit its method, URL, params, headers, body or auth. Each edit goes into the file's text a moment later, keeping the file's key order and indent, so the tab shows unsaved and ⌘S, auto-save, undo in Raw and Revert all work as for any file.
- Bulk edit params, headers or fields as `key: value` lines, `//` to leave one out.
- Send (⌘↩, or Return in the URL field) and Cancel; earlier answers to the same request in this session are in the clock menu.
- Variables: type a value for any variable. Typed values win over the environment, which wins over the collection, and they're kept in memory only, never written to a file. Secret values are hidden until the eye is pressed.
- Copy as cURL (credentials masked), Copy as cURL with Credentials, Copy URL, and Copy the body.
- Ask the agent about an answer: the request goes with credentials masked, the answer's headers masked too and its body cut to 6,000 characters.
- Run a folder (its Run button or right-click › Run Folder) or Run all; Stop, Run again, and click a step to open its request and answer.

## States
- No request chosen: the collection's name and description.
- Not sent yet: the answer area says Send shows it here.
- Waiting: a spinner with Cancel.
- Failed: a sentence saying why (nothing listening on that port, unknown host, timed out, untrusted certificate).
- JSON that doesn't read: the error and its position, with Open raw JSON.

## Edge cases
- Requests are sent only when you press Send or Run, from this Mac, without cookies or a cache kept between them.
- Postman scripts aren't run, so values a pre-request script would set are typed in Variables instead.
- OAuth 2.0, digest, AWS and other auth types are kept in the file but not signed; the request says so and goes without them.
- Bodies over 5 MB are shown cut short (Copy takes all of it); bodies over 300 KB aren't coloured.
- An edit in Raw JSON or a change on disk rereads the collection and keeps the chosen request when it's still there.

## Acceptance
- Opening a collection, changing one header and saving changes only that request's lines in the file.
- A request using `{{baseUrl}}` from the chosen environment goes to that address, and a missing `{{token}}` is named before sending.
- Raw JSON and Open API view switch back and forth without losing edits.
