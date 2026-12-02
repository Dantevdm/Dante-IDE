import Foundation

/// A key and value in a Postman table: query parameters, headers, form fields, variables.
public struct APIPair: Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var key: String
    public var value: String
    public var enabled: Bool
    public var description: String?
    /// Form fields: "text" or "file" (`value` is then the file's path).
    public var type: String?

    public init(_ key: String, _ value: String, enabled: Bool = true, description: String? = nil, type: String? = nil) {
        self.key = key
        self.value = value
        self.enabled = enabled
        self.description = description
        self.type = type
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.key == b.key && a.value == b.value && a.enabled == b.enabled && a.description == b.description && a.type == b.type
    }

    static func list(_ json: OrderedJSON?, valueKey: String = "value") -> [APIPair] {
        (json?.array ?? []).compactMap { entry in
            guard let key = entry["key"]?.text else { return nil }
            return APIPair(key, entry[valueKey]?.text ?? entry["src"]?.text ?? "",
                           enabled: entry["disabled"]?.bool != true && entry["enabled"]?.bool != false,
                           description: entry["description"]?.text, type: entry["type"]?.text)
        }
    }
}

/// How a request signs itself. Postman stores each kind's fields as a key/value list.
public struct APIAuth: Equatable, Sendable {
    /// noauth, bearer, basic, apikey, oauth2, digest… (`inherit` is the absence of one).
    public var type: String
    public var fields: [APIPair]

    public init(type: String, fields: [APIPair] = []) {
        self.type = type
        self.fields = fields
    }

    public func field(_ key: String) -> String? { fields.first { $0.key == key }?.value }

    public static let supported = ["noauth", "bearer", "basic", "apikey"]
    public var isSupported: Bool { Self.supported.contains(type) }

    public var title: String {
        switch type {
        case "noauth": "No auth"
        case "bearer": "Bearer token"
        case "basic": "Basic"
        case "apikey": "API key"
        case "oauth2": "OAuth 2.0"
        case "digest": "Digest"
        case "awsv4": "AWS Signature"
        default: type
        }
    }

    static func read(_ json: OrderedJSON?) -> APIAuth? {
        guard let json, let type = json["type"]?.string else { return nil }
        return APIAuth(type: type, fields: APIPair.list(json[type]))
    }

    var json: OrderedJSON {
        var members = [OrderedJSON.Member("type", .string(type))]
        if type != "noauth" {
            members.append(.init(type, .array(fields.map { field in
                .object([.init("key", .string(field.key)), .init("value", .string(field.value)), .init("type", .string("string"))])
            })))
        }
        return .object(members)
    }
}

/// A request's body.
public struct APIBody: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        case none, raw, urlencoded, formdata, graphql, file
        public var title: String {
            switch self {
            case .none: "None"
            case .raw: "Raw"
            case .urlencoded: "URL-encoded"
            case .formdata: "Form data"
            case .graphql: "GraphQL"
            case .file: "File"
            }
        }
    }

    public var mode: Mode
    public var raw: String
    /// json, text, xml, html, javascript.
    public var language: String
    public var fields: [APIPair]
    public var graphQLQuery: String
    public var graphQLVariables: String

    public init(mode: Mode = .none, raw: String = "", language: String = "json", fields: [APIPair] = [],
                graphQLQuery: String = "", graphQLVariables: String = "") {
        self.mode = mode
        self.raw = raw
        self.language = language
        self.fields = fields
        self.graphQLQuery = graphQLQuery
        self.graphQLVariables = graphQLVariables
    }

    static func read(_ json: OrderedJSON?) -> APIBody {
        guard let json, let modeName = json["mode"]?.string, let mode = Mode(rawValue: modeName) else { return APIBody() }
        var body = APIBody(mode: mode)
        body.raw = json["raw"]?.string ?? ""
        body.language = json["options"]?["raw"]?["language"]?.string ?? (body.raw.trimmingCharacters(in: .whitespaces).hasPrefix("{") ? "json" : "text")
        body.fields = APIPair.list(json[mode == .formdata ? "formdata" : "urlencoded"])
        body.graphQLQuery = json["graphql"]?["query"]?.string ?? ""
        body.graphQLVariables = json["graphql"]?["variables"]?.string ?? ""
        return body
    }

    /// Writes the body into `json` (the request's `body`), keeping keys Dante doesn't edit.
    func written(over json: OrderedJSON?) -> OrderedJSON? {
        if mode == .none { return nil }
        var json = json?.members == nil ? OrderedJSON.object([]) : json!
        json["mode"] = .string(mode.rawValue)
        switch mode {
        case .raw:
            json["raw"] = .string(raw)
            var options = json["options"] ?? .object([])
            options["raw"] = .object([.init("language", .string(language))])
            json["options"] = options
        case .urlencoded, .formdata:
            json[mode.rawValue] = .array(fields.map { field in
                var members: [OrderedJSON.Member] = [.init("key", .string(field.key))]
                if field.type == "file" {
                    members.append(.init("type", .string("file")))
                    members.append(.init("src", .string(field.value)))
                } else {
                    members.append(.init("value", .string(field.value)))
                    if mode == .formdata { members.append(.init("type", .string("text"))) }
                }
                if !field.enabled { members.append(.init("disabled", .bool(true))) }
                return .object(members)
            })
        case .graphql:
            json["graphql"] = .object([.init("query", .string(graphQLQuery)), .init("variables", .string(graphQLVariables))])
        case .none, .file:
            break
        }
        return json
    }
}

/// One request as Dante edits it.
public struct APIRequest: Equatable, Sendable {
    public var method: String
    /// The URL without its query, as written (`{{baseUrl}}/orders/:id`).
    public var base: String
    public var query: [APIPair]
    /// `:id` in the path, filled in from here.
    public var pathVariables: [APIPair]
    public var headers: [APIPair]
    public var body: APIBody
    /// nil inherits from the folder or collection.
    public var auth: APIAuth?
    public var description: String

    public init(method: String = "GET", base: String = "", query: [APIPair] = [], pathVariables: [APIPair] = [], headers: [APIPair] = [],
                body: APIBody = APIBody(), auth: APIAuth? = nil, description: String = "") {
        self.method = method
        self.base = base
        self.query = query
        self.pathVariables = pathVariables
        self.headers = headers
        self.body = body
        self.auth = auth
        self.description = description
    }

    public static let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    /// The whole URL as Postman shows it: the base and the enabled query.
    public var url: String {
        let enabled = query.filter(\.enabled)
        guard !enabled.isEmpty else { return base }
        return base + "?" + enabled.map { $0.value.isEmpty && $0.key.isEmpty ? "" : "\($0.key)=\($0.value)" }.joined(separator: "&")
    }

    /// Typing a whole URL: the query is read back out of it, and disabled parameters stay.
    public mutating func setURL(_ text: String) {
        let parts = text.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        base = String(parts.first ?? "")
        var pairs: [APIPair] = []
        if parts.count > 1 {
            for piece in parts[1].split(separator: "&", omittingEmptySubsequences: false) {
                let kv = piece.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = String(kv.first ?? "")
                let value = kv.count > 1 ? String(kv[1]) : ""
                if let existing = query.first(where: { $0.enabled && $0.key == key && !pairs.contains($0) }) {
                    var kept = existing
                    kept.value = value
                    pairs.append(kept)
                } else {
                    pairs.append(APIPair(key, value))
                }
            }
        }
        // Disabled ones keep their place at the end.
        query = pairs + query.filter { !$0.enabled }
        syncPathVariables()
    }

    /// `:name` segments of the path, keeping values already typed.
    public mutating func syncPathVariables() {
        let names = Self.pathVariableNames(in: base)
        pathVariables = names.map { name in pathVariables.first { $0.key == name } ?? APIPair(name, "") }
    }

    static func pathVariableNames(in base: String) -> [String] {
        let withoutScheme = base.components(separatedBy: "://").last ?? base
        return withoutScheme.split(separator: "/").dropFirst().compactMap { segment in
            segment.hasPrefix(":") && segment.count > 1 ? String(segment.dropFirst()) : nil
        }
    }

    static func read(_ json: OrderedJSON) -> APIRequest {
        // A request can be only its URL.
        if let url = json.string {
            var request = APIRequest()
            request.setURL(url)
            return request
        }
        var request = APIRequest(method: (json["method"]?.string ?? "GET").uppercased())
        if let raw = json["url"]?.string {
            request.setURL(raw)
        } else if let url = json["url"] {
            let raw = url["raw"]?.string ?? ""
            request.base = raw.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            request.query = APIPair.list(url["query"])
            if url["query"] == nil, raw.contains("?") { request.setURL(raw) }
            request.pathVariables = APIPair.list(url["variable"])
            if request.pathVariables.isEmpty { request.syncPathVariables() }
        }
        request.headers = APIPair.list(json["header"])
        request.body = APIBody.read(json["body"])
        request.auth = APIAuth.read(json["auth"])
        request.description = Postman.description(json["description"])
        return request
    }

    /// The request written over its old JSON: what Dante edits replaced, everything else kept.
    func written(over old: OrderedJSON) -> OrderedJSON {
        var json = old.members == nil ? OrderedJSON.object([]) : old
        json["method"] = .string(method)
        json["header"] = .array(headers.map { header in
            var members: [OrderedJSON.Member] = [.init("key", .string(header.key)), .init("value", .string(header.value))]
            if let description = header.description { members.append(.init("description", .string(description))) }
            if !header.enabled { members.append(.init("disabled", .bool(true))) }
            return .object(members)
        })
        json["body"] = body.written(over: old["body"])
        json["auth"] = auth?.json
        var url = old["url"]?.members == nil ? OrderedJSON.object([]) : old["url"]!
        url["raw"] = .string(self.url)
        let parts = PostmanURL.parts(base)
        url["protocol"] = parts.scheme.map(OrderedJSON.string)
        url["host"] = parts.host.isEmpty ? nil : .array(parts.host.map(OrderedJSON.string))
        url["port"] = parts.port.map(OrderedJSON.string)
        url["path"] = parts.path.isEmpty ? nil : .array(parts.path.map(OrderedJSON.string))
        url["query"] = query.isEmpty ? nil : .array(query.map { pair in
            var members: [OrderedJSON.Member] = [.init("key", .string(pair.key)), .init("value", .string(pair.value))]
            if let description = pair.description { members.append(.init("description", .string(description))) }
            if !pair.enabled { members.append(.init("disabled", .bool(true))) }
            return .object(members)
        })
        url["variable"] = pathVariables.isEmpty ? nil : .array(pathVariables.map {
            .object([.init("key", .string($0.key)), .init("value", .string($0.value))])
        })
        json["url"] = url
        return json
    }
}

/// Postman's split of a URL into protocol, host labels, port and path segments.
enum PostmanURL {
    static func parts(_ base: String) -> (scheme: String?, host: [String], port: String?, path: [String]) {
        var rest = base
        var scheme: String?
        if let range = rest.range(of: "://") {
            scheme = String(rest[..<range.lowerBound])
            rest = String(rest[range.upperBound...])
        }
        let segments = rest.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var hostPart = segments.first ?? ""
        var port: String?
        // `{{baseUrl}}` is a host of its own; a colon after it is a port.
        if let colon = hostPart.lastIndex(of: ":"), !hostPart[colon...].contains("}") {
            port = String(hostPart[hostPart.index(after: colon)...])
            hostPart = String(hostPart[..<colon])
        }
        let host = hostPart.hasPrefix("{{") ? [hostPart] : hostPart.split(separator: ".").map(String.init)
        return (scheme, host, port, Array(segments.dropFirst()).filter { !$0.isEmpty })
    }
}

/// A response saved with a request ("examples").
public struct APIExample: Identifiable, Equatable, Sendable {
    public var id: String { name + "\(code ?? 0)" }
    public var name: String
    public var code: Int?
    public var status: String?
    public var headers: [APIPair]
    public var body: String
}

/// A folder or a request in the collection's tree. `path` is the item's place: indices into
/// each level's `item` array, which is how an edit finds its way back into the file.
public struct PostmanItem: Identifiable, Equatable, Sendable {
    public var path: [Int]
    public var name: String
    public var description: String
    public var request: APIRequest?
    public var children: [PostmanItem]
    public var auth: APIAuth?
    public var examples: [APIExample]
    /// Pre-request and test scripts, shown but never run.
    public var scripts: [(kind: String, code: String)]

    public var id: String { path.map(String.init).joined(separator: ".") }
    public var isFolder: Bool { request == nil }

    public static func == (a: Self, b: Self) -> Bool {
        a.path == b.path && a.name == b.name && a.request == b.request && a.children == b.children && a.auth == b.auth
    }

    /// Every request below, depth first.
    public var requests: [PostmanItem] { isFolder ? children.flatMap(\.requests) : [self] }
}

public struct PostmanVariable: Identifiable, Equatable, Sendable {
    public var id: String { key }
    public var key: String
    public var value: String
    public var enabled: Bool
    /// Postman marks values to hide with `"type": "secret"`.
    public var isSecret: Bool

    public init(key: String, value: String, enabled: Bool = true, isSecret: Bool = false) {
        self.key = key
        self.value = value
        self.enabled = enabled
        self.isSecret = isSecret
    }

    static func list(_ json: OrderedJSON?) -> [PostmanVariable] {
        (json?.array ?? []).compactMap { entry in
            guard let key = entry["key"]?.text else { return nil }
            let isSecret = entry["type"]?.string == "secret" || Postman.looksSecret(key)
            return PostmanVariable(key: key, value: entry["value"]?.text ?? "", enabled: entry["enabled"]?.bool != false && entry["disabled"]?.bool != true,
                                   isSecret: isSecret)
        }
    }
}

/// A Postman environment file (`*.postman_environment.json`).
public struct PostmanEnvironment: Identifiable, Equatable, Sendable {
    public var id: String { path }
    /// Relative to the project.
    public var path: String
    public var name: String
    public var values: [PostmanVariable]

    public static func parse(_ text: String, path: String) -> PostmanEnvironment? {
        guard let json = try? OrderedJSON.parse(text), let values = json["values"], values.array != nil else { return nil }
        let name = json["name"]?.string ?? ((path as NSString).lastPathComponent.components(separatedBy: ".postman_environment").first ?? path)
        return PostmanEnvironment(path: path, name: name, values: PostmanVariable.list(values))
    }

    public static func isEnvironmentFile(_ path: String) -> Bool {
        path.lowercased().hasSuffix(".postman_environment.json")
    }
}

/// A Postman collection (v2.0 and v2.1) read from its file.
public struct PostmanCollection: Equatable, Sendable {
    public var name: String
    public var description: String
    public var items: [PostmanItem]
    public var variables: [PostmanVariable]
    public var auth: APIAuth?
    /// The whole file, so edits can be written back into it.
    public var json: OrderedJSON
    public var indent: String
    public var endsWithNewline: Bool

    /// A Postman collection: by its name, or by what's inside (exported files are often renamed).
    public static func isCollection(path: String, text: String) -> Bool {
        let lower = path.lowercased()
        if lower.hasSuffix(".postman_collection.json") { return true }
        guard lower.hasSuffix(".json") else { return false }
        let head = text.prefix(4096)
        return head.contains("schema.getpostman.com") || (head.contains("\"_postman_id\"") && head.contains("\"item\""))
    }

    public static func parse(_ text: String) throws -> PostmanCollection {
        let json = try OrderedJSON.parse(text)
        guard json["item"]?.array != nil || json["info"] != nil else {
            throw OrderedJSON.ParseError(offset: 0, reason: "This JSON isn’t a Postman collection")
        }
        let info = json["info"]
        return PostmanCollection(
            name: info?["name"]?.string ?? "Collection",
            description: Postman.description(info?["description"]),
            items: items(json["item"], under: []),
            variables: PostmanVariable.list(json["variable"]),
            auth: APIAuth.read(json["auth"]),
            json: json,
            indent: OrderedJSON.indent(of: text),
            endsWithNewline: text.hasSuffix("\n"))
    }

    static func items(_ json: OrderedJSON?, under path: [Int]) -> [PostmanItem] {
        (json?.array ?? []).enumerated().map { index, entry in
            let path = path + [index]
            let scripts: [(String, String)] = (entry["event"]?.array ?? []).compactMap { event in
                guard let kind = event["listen"]?.string, let lines = event["script"]?["exec"] else { return nil }
                let code = lines.array?.compactMap(\.string).joined(separator: "\n") ?? lines.string ?? ""
                return code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (kind, code)
            }
            let examples = (entry["response"]?.array ?? []).map { response in
                APIExample(name: response["name"]?.string ?? "Example", code: response["code"]?.text.flatMap { Int($0) },
                           status: response["status"]?.string, headers: APIPair.list(response["header"]), body: response["body"]?.string ?? "")
            }
            return PostmanItem(
                path: path,
                name: entry["name"]?.text ?? "Untitled",
                description: Postman.description(entry["description"]),
                request: entry["request"].map(APIRequest.read),
                children: entry["request"] == nil ? items(entry["item"], under: path) : [],
                auth: entry["request"] == nil ? APIAuth.read(entry["auth"]) : nil,
                examples: examples,
                scripts: scripts)
        }
    }

    public var requests: [PostmanItem] { items.flatMap(\.requests) }

    public func item(at path: [Int]) -> PostmanItem? {
        var level = items
        var found: PostmanItem?
        for index in path {
            guard index < level.count else { return nil }
            found = level[index]
            level = level[index].children
        }
        return found
    }

    /// The auth a request ends up with: its own, else the nearest folder's, else the collection's.
    public func effectiveAuth(for path: [Int], request: APIRequest) -> (auth: APIAuth?, from: String) {
        if let own = request.auth { return (own, "this request") }
        for depth in stride(from: path.count - 1, through: 1, by: -1) {
            if let folder = item(at: Array(path.prefix(depth))), let auth = folder.auth { return (auth, folder.name) }
        }
        return (auth, auth == nil ? "nothing" : "the collection")
    }

    /// The file's text with one request replaced.
    public func writing(_ request: APIRequest, at path: [Int]) -> String {
        var json = self.json
        json = Self.replacing(in: json, path: path[...]) { item in
            var item = item
            item["request"] = request.written(over: item["request"] ?? .object([]))
            return item
        }
        return json.written(indent: indent) + (endsWithNewline ? "\n" : "")
    }

    static func replacing(in json: OrderedJSON, path: ArraySlice<Int>, change: (OrderedJSON) -> OrderedJSON) -> OrderedJSON {
        guard let index = path.first, var items = json["item"]?.array, index < items.count else { return json }
        items[index] = path.count == 1 ? change(items[index]) : replacing(in: items[index], path: path.dropFirst(), change: change)
        var json = json
        json["item"] = .array(items)
        return json
    }
}

public enum Postman {
    /// Postman descriptions are a string or `{ content, type }`.
    static func description(_ json: OrderedJSON?) -> String {
        json?.string ?? json?["content"]?.string ?? ""
    }

    static func looksSecret(_ key: String) -> Bool {
        let lower = key.lowercased()
        return ["token", "secret", "password", "apikey", "api_key", "api-key", "passwd", "credential", "private"].contains { lower.contains($0) }
    }

    /// Postman colours for each method's badge, by name.
    public static func methodHue(_ method: String) -> String {
        switch method {
        case "GET": "green"
        case "POST": "amber"
        case "PUT", "PATCH": "accent"
        case "DELETE": "red"
        default: "text2"
        }
    }
}
