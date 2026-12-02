import Foundation

/// Fills `{{name}}` from the variables in scope, nearest first: values typed in this session,
/// the chosen environment, then the collection's. Postman's dynamic variables (`{{$guid}}`,
/// `{{$timestamp}}`…) are made up fresh each time.
public struct APIVariables: Sendable {
    /// Highest priority first.
    public var scopes: [[String: String]]

    public init(scopes: [[String: String]]) {
        self.scopes = scopes
    }

    public init(session: [String: String] = [:], environment: [PostmanVariable] = [], collection: [PostmanVariable] = []) {
        func map(_ list: [PostmanVariable]) -> [String: String] {
            Dictionary(list.filter(\.enabled).map { ($0.key, $0.value) }, uniquingKeysWith: { first, _ in first })
        }
        scopes = [session, map(environment), map(collection)]
    }

    public func value(of name: String) -> String? {
        if name.hasPrefix("$") { return Self.dynamic(name) }
        for scope in scopes { if let value = scope[name] { return value } }
        return nil
    }

    static func dynamic(_ name: String) -> String? {
        switch name {
        case "$guid", "$randomUUID": UUID().uuidString.lowercased()
        case "$timestamp": String(Int(Date().timeIntervalSince1970))
        case "$isoTimestamp": ISO8601DateFormatter().string(from: Date())
        case "$randomInt": String(Int.random(in: 0...1000))
        case "$randomBoolean": Bool.random() ? "true" : "false"
        default: nil
        }
    }

    static let pattern = try! NSRegularExpression(pattern: #"\{\{\s*([^{}]+?)\s*\}\}"#)

    /// The names used in a piece of text.
    public static func names(in text: String) -> [String] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    /// The text with every variable filled in (several passes, since values can hold
    /// variables), and the names nothing filled.
    public func resolve(_ text: String) -> (text: String, missing: [String]) {
        var result = text
        var missing: [String] = []
        for _ in 0..<5 {
            guard result.contains("{{") else { break }
            var changed = false
            for match in Self.pattern.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
                guard let whole = Range(match.range, in: result), let nameRange = Range(match.range(at: 1), in: result) else { continue }
                let name = String(result[nameRange])
                if let value = value(of: name) {
                    result.replaceSubrange(whole, with: value)
                    changed = true
                } else if !missing.contains(name) {
                    missing.append(name)
                }
            }
            if !changed { break }
        }
        return (result, missing)
    }
}

/// A request ready to go: everything filled in.
public struct PreparedRequest: Equatable, Sendable {
    public var method: String
    public var url: URL?
    /// What the URL came to, for showing when it isn't a valid URL.
    public var urlText: String
    public var headers: [(name: String, value: String)]
    public var body: Data?
    /// Variables nothing filled.
    public var missing: [String]
    /// Why it can't be sent as it is (an auth kind Dante can't sign, a file that isn't there).
    public var problems: [String]

    public static func == (a: Self, b: Self) -> Bool {
        a.method == b.method && a.urlText == b.urlText && a.body == b.body && a.missing == b.missing
            && a.headers.map(\.name) == b.headers.map(\.name) && a.headers.map(\.value) == b.headers.map(\.value)
    }

    public func header(_ name: String) -> String? { headers.first { $0.name.lowercased() == name.lowercased() }?.value }

    public static func build(_ request: APIRequest, auth: APIAuth?, variables: APIVariables, folder: URL? = nil) -> PreparedRequest {
        var missing: [String] = []
        var problems: [String] = []
        func fill(_ text: String) -> String {
            let resolved = variables.resolve(text)
            for name in resolved.missing where !missing.contains(name) { missing.append(name) }
            return resolved.text
        }

        // The URL: path variables, then the query, encoded the way a browser would.
        var base = fill(request.base)
        for variable in request.pathVariables where !variable.key.isEmpty {
            let value = fill(variable.value)
            base = base.replacingOccurrences(of: "/:\(variable.key)", with: "/" + (value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value))
        }
        if !base.contains("://"), !base.isEmpty { base = "http://" + base }
        var query = request.query.filter(\.enabled).map { (fill($0.key), fill($0.value)) }
        var headers: [(name: String, value: String)] = request.headers.filter { $0.enabled && !$0.key.isEmpty }.map { (fill($0.key), fill($0.value)) }
        func hasHeader(_ name: String) -> Bool { headers.contains { $0.name.lowercased() == name.lowercased() } }

        switch auth?.type {
        case "bearer":
            if let token = auth?.field("token"), !hasHeader("Authorization") { headers.append(("Authorization", "Bearer " + fill(token))) }
        case "basic":
            let pair = fill(auth?.field("username") ?? "") + ":" + fill(auth?.field("password") ?? "")
            if !hasHeader("Authorization") { headers.append(("Authorization", "Basic " + Data(pair.utf8).base64EncodedString())) }
        case "apikey":
            let key = fill(auth?.field("key") ?? ""), value = fill(auth?.field("value") ?? "")
            if auth?.field("in") == "query" { query.append((key, value)) } else if !key.isEmpty { headers.append((key, value)) }
        case nil, "noauth":
            break
        case let other?:
            problems.append("\(APIAuth(type: other).title) isn’t something Dante can sign yet, so the request goes without it. Add the header yourself under Headers.")
        }

        var body: Data?
        switch request.body.mode {
        case .none, .file:
            if request.body.mode == .file { problems.append("Binary file bodies aren’t sent yet.") }
        case .raw:
            body = Data(fill(request.body.raw).utf8)
            if !hasHeader("Content-Type") { headers.append(("Content-Type", contentType(for: request.body.language))) }
        case .urlencoded:
            let fields = request.body.fields.filter(\.enabled).map { (fill($0.key), fill($0.value)) }
            body = Data(fields.map { formEncode($0) + "=" + formEncode($1) }.joined(separator: "&").utf8)
            if !hasHeader("Content-Type") { headers.append(("Content-Type", "application/x-www-form-urlencoded")) }
        case .formdata:
            let boundary = "----DanteBoundary" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
            var data = Data()
            for field in request.body.fields where field.enabled {
                data.append(Data("--\(boundary)\r\n".utf8))
                if field.type == "file" {
                    let path = fill(field.value)
                    let url = path.hasPrefix("/") ? URL(filePath: path) : (folder ?? URL(filePath: "/")).appending(path: path)
                    guard let contents = try? Data(contentsOf: url) else {
                        problems.append("The file for “\(field.key)” isn’t at \(path).")
                        continue
                    }
                    data.append(Data("Content-Disposition: form-data; name=\"\(fill(field.key))\"; filename=\"\(url.lastPathComponent)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
                    data.append(contents)
                } else {
                    data.append(Data("Content-Disposition: form-data; name=\"\(fill(field.key))\"\r\n\r\n".utf8))
                    data.append(Data(fill(field.value).utf8))
                }
                data.append(Data("\r\n".utf8))
            }
            data.append(Data("--\(boundary)--\r\n".utf8))
            body = data
            headers.removeAll { $0.name.lowercased() == "content-type" }
            headers.append(("Content-Type", "multipart/form-data; boundary=\(boundary)"))
        case .graphql:
            var payload: [String: Any] = ["query": fill(request.body.graphQLQuery)]
            let variablesText = fill(request.body.graphQLVariables).trimmingCharacters(in: .whitespacesAndNewlines)
            if !variablesText.isEmpty, let parsed = try? JSONSerialization.jsonObject(with: Data(variablesText.utf8)) { payload["variables"] = parsed }
            body = try? JSONSerialization.data(withJSONObject: payload)
            if !hasHeader("Content-Type") { headers.append(("Content-Type", "application/json")) }
        }

        var urlText = base
        if !query.isEmpty {
            urlText += (base.contains("?") ? "&" : "?") + query.map { queryEncode($0) + ($1.isEmpty ? "" : "=" + queryEncode($1)) }.joined(separator: "&")
        }
        let url = URL(string: urlText) ?? URL(string: urlText.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "")
        if url?.host() == nil { problems.append("“\(urlText)” isn’t a full URL yet.") }
        return PreparedRequest(method: request.method, url: url, urlText: urlText, headers: headers, body: body, missing: missing, problems: problems)
    }

    static func contentType(for language: String) -> String {
        switch language.lowercased() {
        case "json": "application/json"
        case "xml": "application/xml"
        case "html": "text/html"
        case "javascript": "application/javascript"
        default: "text/plain"
        }
    }

    static let queryAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+#")
        return set
    }()

    static func queryEncode(_ text: String) -> String {
        // Already encoded text (`%20`) is left alone, as Postman does.
        if text.range(of: "%[0-9A-Fa-f]{2}", options: .regularExpression) != nil { return text }
        return text.addingPercentEncoding(withAllowedCharacters: queryAllowed) ?? text
    }

    static func formEncode(_ text: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return (text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text).replacingOccurrences(of: "%20", with: "+")
    }

    /// Headers that carry credentials, masked wherever a request is shown or handed on.
    public static func isSensitive(header name: String) -> Bool {
        ["authorization", "proxy-authorization", "cookie", "set-cookie", "x-api-key", "api-key", "apikey"].contains(name.lowercased())
            || Postman.looksSecret(name)
    }

    /// The request as a cURL command. With `masking`, credentials show as `•••`.
    public func curl(masking: Bool = false) -> String {
        var parts = ["curl", "-X", method, Shell.quote(urlText)]
        for header in headers {
            parts += ["-H", Shell.quote("\(header.name): \(masking && Self.isSensitive(header: header.name) ? "•••" : header.value)")]
        }
        if let body {
            if header("Content-Type")?.hasPrefix("multipart/") == true {
                parts += ["--data-binary", "'<\(body.count) bytes of form data>'"]
            } else {
                parts += ["--data-raw", Shell.quote(String(decoding: body, as: UTF8.self))]
            }
        }
        return parts.joined(separator: " \\\n  ")
    }
}

/// What came back.
public struct APIResponse: Equatable, Sendable {
    public var status: Int
    public var headers: [(name: String, value: String)]
    public var body: Data
    public var seconds: Double
    public var finalURL: String?
    public var date: Date

    public static func == (a: Self, b: Self) -> Bool { a.status == b.status && a.body == b.body && a.date == b.date }

    public var statusText: String { HTTPURLResponse.localizedString(forStatusCode: status).capitalized }
    public var isSuccess: Bool { (200..<300).contains(status) }
    public var contentType: String { headers.first { $0.name.lowercased() == "content-type" }?.value ?? "" }
    public var isJSON: Bool {
        contentType.contains("json") || ["{", "["].contains(String(decoding: body.prefix(64), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).prefix(1))
    }
    public var isImage: Bool { contentType.hasPrefix("image/") }
    public var text: String { String(decoding: body, as: UTF8.self) }

    /// The body laid out for reading: JSON indented in its own key order, anything else as it came.
    public var pretty: String {
        guard isJSON, body.count < 20_000_000, let json = try? OrderedJSON.parse(text) else { return text }
        return json.written(indent: "  ")
    }

    public init(status: Int, headers: [(name: String, value: String)], body: Data, seconds: Double, finalURL: String? = nil, date: Date = Date()) {
        self.status = status
        self.headers = headers
        self.body = body
        self.seconds = seconds
        self.finalURL = finalURL
        self.date = date
    }
}

/// Sends requests from the API view. Only what you send, when you press Send: nothing goes
/// out on its own, and nothing is kept between sessions (an ephemeral session: no cookies
/// or cache on disk).
public enum APIClient {
    public static func send(_ request: PreparedRequest, timeout: TimeInterval = 60) async throws -> APIResponse {
        guard let url = request.url else { throw URLError(.badURL) }
        var urlRequest = URLRequest(url: url, timeoutInterval: timeout)
        urlRequest.httpMethod = request.method
        for header in request.headers { urlRequest.addValue(header.value, forHTTPHeaderField: header.name) }
        urlRequest.httpBody = request.body
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let start = Date()
        let (data, response) = try await session.data(for: urlRequest)
        let http = response as? HTTPURLResponse
        let headers = (http?.allHeaderFields ?? [:]).compactMap { key, value -> (name: String, value: String)? in
            guard let name = key as? String else { return nil }
            return (name, "\(value)")
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
        return APIResponse(status: http?.statusCode ?? 0, headers: headers, body: data, seconds: Date().timeIntervalSince(start),
                           finalURL: response.url?.absoluteString)
    }

    /// A sentence for a failed send.
    public static func explain(_ error: Error) -> String {
        guard let error = error as? URLError else { return error.localizedDescription }
        switch error.code {
        case .cannotConnectToHost: return "Nothing answered there. Is the server running, and on that port?"
        case .cannotFindHost, .dnsLookupFailed: return "That host name couldn’t be found."
        case .timedOut: return "No answer within the time allowed."
        case .notConnectedToInternet: return "This Mac isn’t online."
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot, .secureConnectionFailed:
            return "The server’s certificate wasn’t trusted (\(error.localizedDescription))."
        case .badURL, .unsupportedURL: return "That isn’t a URL that can be sent."
        case .cancelled: return "Cancelled."
        default: return error.localizedDescription
        }
    }
}

/// What the agent is told when asked about a call: the request with credentials masked, and
/// the answer cut short, so a large or private body isn't sent whole.
public enum APIBrief {
    public static let bodyLimit = 6_000

    public static func explain(name: String, collection: String, request: PreparedRequest, response: APIResponse?, error: String?) -> String {
        var lines = ["Here is an API call from the Postman collection “\(collection)” (request “\(name)”), sent from Dante. Credentials are masked.", "", "```sh", request.curl(masking: true), "```", ""]
        if let response {
            lines.append("It answered \(response.status) \(response.statusText) in \(Int(response.seconds * 1000)) ms.")
            let headers = response.headers.map { "\($0.name): \(PreparedRequest.isSensitive(header: $0.name) ? "•••" : $0.value)" }
            lines += ["", "Headers:", "```", headers.joined(separator: "\n"), "```"]
            let body = response.isJSON ? response.pretty : response.text
            if response.isImage {
                lines.append("The body is an image (\(response.body.count) bytes).")
            } else if !body.isEmpty {
                let cut = body.count > bodyLimit
                lines += ["", cut ? "Body (first \(bodyLimit) characters of \(body.count)):" : "Body:", "```", String(body.prefix(bodyLimit)), "```"]
            }
        } else if let error {
            lines.append("It failed: \(error)")
        }
        lines += ["", response?.isSuccess == true
            ? "Explain what this answer means, and point out anything odd in it or in the request."
            : "Explain why this call failed and what to change, in the request or in the code that serves it."]
        return lines.joined(separator: "\n")
    }
}
