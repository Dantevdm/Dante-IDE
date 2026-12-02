import Foundation
import Testing
@testable import DanteKit

struct PostmanTests {
    /// Written the way Postman exports: tabs, its own key order.
    static let collection = """
    {
    \t"info": {
    \t\t"_postman_id": "0b1c",
    \t\t"name": "Shop API",
    \t\t"schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json"
    \t},
    \t"item": [
    \t\t{
    \t\t\t"name": "Orders",
    \t\t\t"item": [
    \t\t\t\t{
    \t\t\t\t\t"name": "List orders",
    \t\t\t\t\t"request": {
    \t\t\t\t\t\t"method": "GET",
    \t\t\t\t\t\t"header": [
    \t\t\t\t\t\t\t{
    \t\t\t\t\t\t\t\t"key": "Accept",
    \t\t\t\t\t\t\t\t"value": "application/json"
    \t\t\t\t\t\t\t}
    \t\t\t\t\t\t],
    \t\t\t\t\t\t"url": {
    \t\t\t\t\t\t\t"raw": "{{baseUrl}}/orders?page=1",
    \t\t\t\t\t\t\t"host": [
    \t\t\t\t\t\t\t\t"{{baseUrl}}"
    \t\t\t\t\t\t\t],
    \t\t\t\t\t\t\t"path": [
    \t\t\t\t\t\t\t\t"orders"
    \t\t\t\t\t\t\t],
    \t\t\t\t\t\t\t"query": [
    \t\t\t\t\t\t\t\t{
    \t\t\t\t\t\t\t\t\t"key": "page",
    \t\t\t\t\t\t\t\t\t"value": "1"
    \t\t\t\t\t\t\t\t},
    \t\t\t\t\t\t\t\t{
    \t\t\t\t\t\t\t\t\t"key": "size",
    \t\t\t\t\t\t\t\t\t"value": "50",
    \t\t\t\t\t\t\t\t\t"disabled": true
    \t\t\t\t\t\t\t\t}
    \t\t\t\t\t\t\t]
    \t\t\t\t\t\t}
    \t\t\t\t\t},
    \t\t\t\t\t"response": [
    \t\t\t\t\t\t{
    \t\t\t\t\t\t\t"name": "Two orders",
    \t\t\t\t\t\t\t"code": 200,
    \t\t\t\t\t\t\t"status": "OK",
    \t\t\t\t\t\t\t"body": "[{\\"id\\": 1}, {\\"id\\": 2}]"
    \t\t\t\t\t\t}
    \t\t\t\t\t]
    \t\t\t\t},
    \t\t\t\t{
    \t\t\t\t\t"name": "Create order",
    \t\t\t\t\t"event": [
    \t\t\t\t\t\t{
    \t\t\t\t\t\t\t"listen": "test",
    \t\t\t\t\t\t\t"script": {
    \t\t\t\t\t\t\t\t"exec": [
    \t\t\t\t\t\t\t\t\t"pm.test(\\"created\\", () => pm.response.to.have.status(201));"
    \t\t\t\t\t\t\t\t],
    \t\t\t\t\t\t\t\t"type": "text/javascript"
    \t\t\t\t\t\t\t}
    \t\t\t\t\t\t}
    \t\t\t\t\t],
    \t\t\t\t\t"request": {
    \t\t\t\t\t\t"method": "POST",
    \t\t\t\t\t\t"header": [],
    \t\t\t\t\t\t"body": {
    \t\t\t\t\t\t\t"mode": "raw",
    \t\t\t\t\t\t\t"raw": "{\\n  \\"item\\": \\"tea\\",\\n  \\"total\\": 1.50\\n}",
    \t\t\t\t\t\t\t"options": {
    \t\t\t\t\t\t\t\t"raw": {
    \t\t\t\t\t\t\t\t\t"language": "json"
    \t\t\t\t\t\t\t\t}
    \t\t\t\t\t\t\t}
    \t\t\t\t\t\t},
    \t\t\t\t\t\t"url": "{{baseUrl}}/orders/:orderId/items"
    \t\t\t\t\t}
    \t\t\t\t}
    \t\t\t],
    \t\t\t"auth": {
    \t\t\t\t"type": "apikey",
    \t\t\t\t"apikey": [
    \t\t\t\t\t{
    \t\t\t\t\t\t"key": "key",
    \t\t\t\t\t\t"value": "X-Shop-Key",
    \t\t\t\t\t\t"type": "string"
    \t\t\t\t\t},
    \t\t\t\t\t{
    \t\t\t\t\t\t"key": "value",
    \t\t\t\t\t\t"value": "{{shopKey}}",
    \t\t\t\t\t\t"type": "string"
    \t\t\t\t\t}
    \t\t\t\t]
    \t\t\t}
    \t\t},
    \t\t{
    \t\t\t"name": "Health",
    \t\t\t"request": {
    \t\t\t\t"method": "GET",
    \t\t\t\t"header": [],
    \t\t\t\t"url": "{{baseUrl}}/health"
    \t\t\t}
    \t\t}
    \t],
    \t"auth": {
    \t\t"type": "bearer",
    \t\t"bearer": [
    \t\t\t{
    \t\t\t\t"key": "token",
    \t\t\t\t"value": "{{token}}",
    \t\t\t\t"type": "string"
    \t\t\t}
    \t\t]
    \t},
    \t"variable": [
    \t\t{
    \t\t\t"key": "baseUrl",
    \t\t\t"value": "http://localhost:8080"
    \t\t}
    \t]
    }
    """

    @Test func orderedJSONRoundTrips() throws {
        let text = Self.collection
        #expect(try OrderedJSON.parse(text).written(indent: OrderedJSON.indent(of: text)) == text)
        let tricky = #"{"a": "é \"q\" \\ é 😀 \/", "n": 1.50, "e": [], "o": {}, "z": null}"#
        let parsed = try OrderedJSON.parse(tricky)
        #expect(parsed["a"]?.string == "é \"q\" \\ é 😀 /")
        #expect(parsed["n"] == .number("1.50"))
        #expect(parsed.members?.map(\.key) == ["a", "n", "e", "o", "z"])
        #expect(parsed.written(indent: "  ") == "{\n  \"a\": \"é \\\"q\\\" \\\\ é 😀 /\",\n  \"n\": 1.50,\n  \"e\": [],\n  \"o\": {},\n  \"z\": null\n}")
        #expect(throws: OrderedJSON.ParseError.self) { try OrderedJSON.parse("{\"a\": }") }
        #expect(OrderedJSON.indent(of: "{\n  \"a\": 1\n}") == "  ")
    }

    @Test func readsTheCollection() throws {
        #expect(PostmanCollection.isCollection(path: "api/shop.postman_collection.json", text: ""))
        #expect(PostmanCollection.isCollection(path: "api/shop.json", text: Self.collection))
        #expect(!PostmanCollection.isCollection(path: "package.json", text: "{\"name\": \"shop\"}"))

        let collection = try PostmanCollection.parse(Self.collection)
        #expect(collection.name == "Shop API")
        #expect(collection.items.map(\.name) == ["Orders", "Health"])
        #expect(collection.requests.map(\.name) == ["List orders", "Create order", "Health"])
        let list = try #require(collection.item(at: [0, 0])?.request)
        #expect(list.base == "{{baseUrl}}/orders")
        #expect(list.query.map(\.key) == ["page", "size"])
        #expect(list.query.map(\.enabled) == [true, false])
        #expect(list.url == "{{baseUrl}}/orders?page=1")
        #expect(collection.item(at: [0, 0])?.examples.first?.code == 200)

        let create = try #require(collection.item(at: [0, 1]))
        #expect(create.request?.body.mode == .raw)
        #expect(create.request?.body.language == "json")
        #expect(create.request?.pathVariables.map(\.key) == ["orderId"])
        #expect(create.scripts.first?.kind == "test")

        // The folder's API key wins over the collection's token; Health gets the token.
        #expect(collection.effectiveAuth(for: [0, 1], request: create.request!).auth?.type == "apikey")
        #expect(collection.effectiveAuth(for: [0, 1], request: create.request!).from == "Orders")
        #expect(collection.effectiveAuth(for: [1], request: collection.item(at: [1])!.request!).auth?.type == "bearer")
    }

    @Test func fillsInAndBuildsRequests() throws {
        let collection = try PostmanCollection.parse(Self.collection)
        let variables = APIVariables(session: ["shopKey": "k-123"], environment: [PostmanVariable(key: "baseUrl", value: "http://127.0.0.1:9000")],
                                     collection: collection.variables)
        var create = try #require(collection.item(at: [0, 1])?.request)
        create.pathVariables[0].value = "42"
        let auth = collection.effectiveAuth(for: [0, 1], request: create).auth
        let prepared = PreparedRequest.build(create, auth: auth, variables: variables)
        // The environment wins over the collection's own value.
        #expect(prepared.urlText == "http://127.0.0.1:9000/orders/42/items")
        #expect(prepared.header("X-Shop-Key") == "k-123")
        #expect(prepared.header("Content-Type") == "application/json")
        #expect(prepared.missing.isEmpty && prepared.problems.isEmpty)
        #expect(String(decoding: prepared.body ?? Data(), as: UTF8.self).contains("\"tea\""))

        let health = try #require(collection.item(at: [1])?.request)
        let bare = PreparedRequest.build(health, auth: collection.auth, variables: APIVariables(collection: collection.variables))
        #expect(bare.missing == ["token"])
        #expect(bare.header("Authorization") == "Bearer {{token}}")
        #expect(bare.curl(masking: true).contains("Authorization: •••"))
        #expect(!bare.curl(masking: true).contains("{{token}}"))

        var search = APIRequest(method: "GET", base: "{{baseUrl}}/search")
        search.setURL("{{baseUrl}}/search?q=green tea&tag=a&b")
        #expect(search.query.map(\.key) == ["q", "tag", "b"])
        let built = PreparedRequest.build(search, auth: APIAuth(type: "basic", fields: [APIPair("username", "ana"), APIPair("password", "pw")]),
                                          variables: APIVariables(collection: collection.variables))
        #expect(built.urlText == "http://localhost:8080/search?q=green%20tea&tag=a&b")
        #expect(built.header("Authorization") == "Basic " + Data("ana:pw".utf8).base64EncodedString())

        var form = APIRequest(method: "POST", base: "http://localhost/form")
        form.body = APIBody(mode: .urlencoded, fields: [APIPair("name", "Ana Smith"), APIPair("off", "x", enabled: false)])
        #expect(String(decoding: PreparedRequest.build(form, auth: nil, variables: APIVariables()).body ?? Data(), as: UTF8.self) == "name=Ana+Smith")
        let unsigned = PreparedRequest.build(APIRequest(base: "{{nowhere}}/x"), auth: APIAuth(type: "oauth2"), variables: APIVariables())
        #expect(unsigned.missing == ["nowhere"])
        #expect(unsigned.problems.count == 1)
        #expect(PreparedRequest.build(APIRequest(base: "/x"), auth: nil, variables: APIVariables()).problems.count == 1)
    }

    @Test func writesAnEditBackKeepingTheRest() throws {
        let collection = try PostmanCollection.parse(Self.collection)
        var list = try #require(collection.item(at: [0, 0])?.request)
        list.setURL("{{baseUrl}}/orders?page=2")
        list.headers.append(APIPair("X-Trace", "on"))
        let written = collection.writing(list, at: [0, 0])
        let again = try PostmanCollection.parse(written)
        let read = try #require(again.item(at: [0, 0])?.request)
        #expect(read.url == "{{baseUrl}}/orders?page=2")
        #expect(read.query.map(\.key) == ["page", "size"])
        #expect(read.headers.map(\.key) == ["Accept", "X-Trace"])
        // Untouched parts stay exactly as they were: examples, the other requests, the order.
        #expect(again.item(at: [0, 0])?.examples == collection.item(at: [0, 0])?.examples)
        #expect(again.item(at: [0, 1]) == collection.item(at: [0, 1]))
        #expect(written.hasPrefix("{\n\t\"info\": {\n\t\t\"_postman_id\": \"0b1c\""))
        // Writing back what was read changes nothing that matters.
        let unchanged = try PostmanCollection.parse(collection.writing(collection.item(at: [1])!.request!, at: [1]))
        #expect(unchanged.item(at: [1])?.request == collection.item(at: [1])?.request)
    }

    @Test func readsEnvironments() {
        let text = #"{"name": "Local", "values": [{"key": "baseUrl", "value": "http://localhost:8080", "enabled": true}, {"key": "token", "value": "", "type": "secret", "enabled": true}, {"key": "old", "value": "x", "enabled": false}]}"#
        let environment = PostmanEnvironment.parse(text, path: "api/local.postman_environment.json")
        #expect(environment?.name == "Local")
        #expect(environment?.values.map(\.isSecret) == [false, true, false])
        let variables = APIVariables(environment: environment?.values ?? [])
        #expect(variables.value(of: "old") == nil)
        #expect(variables.resolve("{{ baseUrl }}/x").text == "http://localhost:8080/x")
        #expect(UUID(uuidString: variables.resolve("{{$guid}}").text) != nil)
        #expect(PostmanEnvironment.isEnvironmentFile("x/Local.postman_environment.json"))
    }

    @Test func briefsTheAgentWithoutSecrets() {
        var request = APIRequest(method: "GET", base: "http://localhost:8080/me")
        request.headers = [APIPair("Authorization", "Bearer " + "abc" + "123")]
        let prepared = PreparedRequest.build(request, auth: nil, variables: APIVariables())
        let response = APIResponse(status: 500, headers: [("Set-Cookie", "sid=" + "xyz"), ("Content-Type", "application/json")],
                                   body: Data(("{\"error\": \"" + String(repeating: "x", count: 7_000) + "\"}").utf8), seconds: 0.25)
        let brief = APIBrief.explain(name: "Me", collection: "Shop API", request: prepared, response: response, error: nil)
        #expect(!brief.contains("abc123") && !brief.contains("xyz"))
        #expect(brief.contains("500 Internal Server Error") && brief.contains("first 6000 characters"))
        #expect(brief.contains("why this call failed"))
    }
}
