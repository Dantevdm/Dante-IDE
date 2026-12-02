import DanteKit
import Foundation
import Observation

/// One Postman collection open in the API view. Edits go straight into the document's text
/// (through `PostmanCollection.writing`, which keeps the file's order and indent), so the tab
/// shows as edited and ⌘S, auto-save and Raw all see them. Responses, values typed for this
/// session and the chosen environment are kept here, in memory only.
@MainActor @Observable
final class APIWorkbenchModel {
    struct Exchange: Identifiable, Sendable {
        let id = UUID()
        let prepared: PreparedRequest
        var response: APIResponse?
        var error: String?
        let started = Date()
        var isWaiting: Bool { response == nil && error == nil }
    }

    /// One request of a folder run.
    struct RunStep: Identifiable {
        var id: String { item.id }
        let item: PostmanItem
        var exchange: Exchange?
    }

    struct FolderRun {
        let folder: String
        var steps: [RunStep]
        var isRunning = true
        var passed: Int { steps.filter { $0.exchange?.response?.isSuccess == true }.count }
        var failed: Int { steps.filter { ($0.exchange?.error != nil) || ($0.exchange?.response.map { !$0.isSuccess } ?? false) }.count }
    }

    enum RequestTab: String, CaseIterable { case params, headers, body, auth, docs, scripts, examples }
    enum ResponseTab: String, CaseIterable { case body, headers, request }

    let url: URL
    private weak var document: EditorDocument?
    private(set) var collection: PostmanCollection?
    private(set) var parseError: String?
    /// The collection as last saved, for Revert and the edited dots.
    private var baseline: PostmanCollection?
    /// The text `collection` was read from or written as.
    private var lastText: String?

    var selection: [Int]?
    /// The selected request as it's being edited; written into the text shortly after each change.
    var draft: APIRequest?
    private var commitTask: Task<Void, Never>?

    var filter = ""
    var collapsed: Set<String> = []
    var tab: RequestTab = .params
    var responseTab: ResponseTab = .body
    var prettyBody = true
    var showsVariables = false
    var revealsSecrets = false

    var environments: [PostmanEnvironment] = []
    var environmentID: String? {
        didSet { UserDefaults.standard.set(environmentID, forKey: environmentKey) }
    }
    /// Values typed in Dante for this session; they win over every file's.
    var sessionValues: [String: String] = [:]

    var history: [String: [Exchange]] = [:]
    /// Which of a request's exchanges is shown (nil: the newest).
    var shownExchange: [String: UUID] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    var run: FolderRun?
    private var runTask: Task<Void, Never>?

    init(url: URL) {
        self.url = url
        environmentID = UserDefaults.standard.string(forKey: "api.environment." + url.path)
    }

    private var environmentKey: String { "api.environment." + url.path }

    // MARK: Reading the document

    /// Reads the document when its text changed from elsewhere (Raw, a reload, an agent).
    func sync(with document: EditorDocument) {
        self.document = document
        if document.text != lastText {
            commitTask?.cancel()
            lastText = document.text
            do {
                let parsed = try PostmanCollection.parse(document.text)
                collection = parsed
                parseError = nil
            } catch {
                parseError = (error as? OrderedJSON.ParseError)?.description ?? error.localizedDescription
                return
            }
            if selection == nil || collection?.item(at: selection!)?.request == nil {
                selection = collection?.requests.first?.path
            }
            draft = selection.flatMap { collection?.item(at: $0)?.request }
        }
        if !document.isDirty || baseline == nil { baseline = collection }
    }

    func select(_ path: [Int]) {
        commitNow()
        selection = path
        draft = collection?.item(at: path)?.request
    }

    var selectedItem: PostmanItem? { selection.flatMap { collection?.item(at: $0) } }

    func isEdited(_ path: [Int]) -> Bool {
        guard let baseline, let collection else { return false }
        return baseline.item(at: path)?.request != collection.item(at: path)?.request
    }

    // MARK: Editing

    func edit(_ change: (inout APIRequest) -> Void) {
        guard var request = draft else { return }
        change(&request)
        guard request != draft else { return }
        draft = request
        commitTask?.cancel()
        commitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.commitNow()
        }
    }

    /// Writes the draft into the document's text now.
    func commitNow() {
        commitTask?.cancel()
        commitTask = nil
        guard let document, let collection, let selection, let draft,
              collection.item(at: selection)?.request != draft else { return }
        let text = collection.writing(draft, at: selection)
        lastText = text
        document.text = text
        self.collection = try? PostmanCollection.parse(text)
    }

    /// Puts the selected request back as it was last saved.
    func revert() {
        guard let selection, let saved = baseline?.item(at: selection)?.request else { return }
        draft = saved
        commitNow()
        // `commitNow` skips an unchanged request; reread in case the draft only differed.
        draft = collection?.item(at: selection)?.request ?? saved
    }

    // MARK: Variables

    var environment: PostmanEnvironment? { environments.first { $0.id == environmentID } }

    var variables: APIVariables {
        APIVariables(session: sessionValues, environment: environment?.values ?? [], collection: collection?.variables ?? [])
    }

    /// Every variable the collection and the chosen environment define, plus ones the
    /// requests use without a value anywhere.
    struct VariableRow: Identifiable {
        var id: String { name }
        let name: String
        let value: String?
        let source: String
        let isSecret: Bool
    }

    var variableRows: [VariableRow] {
        var rows: [String: VariableRow] = [:]
        for variable in collection?.variables ?? [] where variable.enabled {
            rows[variable.key] = VariableRow(name: variable.key, value: variable.value, source: "Collection", isSecret: variable.isSecret)
        }
        for variable in environment?.values ?? [] where variable.enabled {
            rows[variable.key] = VariableRow(name: variable.key, value: variable.value, source: environment?.name ?? "Environment", isSecret: variable.isSecret)
        }
        for (name, value) in sessionValues {
            rows[name] = VariableRow(name: name, value: value, source: "Typed here", isSecret: rows[name]?.isSecret ?? false)
        }
        for name in usedNames where rows[name] == nil {
            rows[name] = VariableRow(name: name, value: nil, source: "Not set", isSecret: false)
        }
        return rows.values.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    private var usedNames: Set<String> {
        guard let text = lastText else { return [] }
        return Set(APIVariables.names(in: text).filter { !$0.hasPrefix("$") })
    }

    func loadEnvironments(root: URL, files: [String]) {
        let found = files.filter(PostmanEnvironment.isEnvironmentFile).prefix(30).compactMap { path -> PostmanEnvironment? in
            let fileURL = root.appending(path: path)
            guard let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 2_000_000,
                  let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
            return PostmanEnvironment.parse(text, path: path)
        }
        environments = found.sorted { $0.name.lowercased() < $1.name.lowercased() }
        if let environmentID, !environments.contains(where: { $0.id == environmentID }) { self.environmentID = nil }
        if environmentID == nil, environments.count == 1 { environmentID = environments[0].id }
    }

    // MARK: Sending

    func prepared(_ request: APIRequest, at path: [Int]) -> PreparedRequest {
        let auth = collection?.effectiveAuth(for: path, request: request).auth
        return PreparedRequest.build(request, auth: auth, variables: variables, folder: url.deletingLastPathComponent())
    }

    var preparedDraft: PreparedRequest? {
        guard let draft, let selection else { return nil }
        return prepared(draft, at: selection)
    }

    func isSending(_ path: [Int]) -> Bool { history[key(path)]?.last?.isWaiting == true }

    func exchange(for path: [Int]) -> Exchange? {
        let list = history[key(path)] ?? []
        if let chosen = shownExchange[key(path)], let found = list.first(where: { $0.id == chosen }) { return found }
        return list.last
    }

    func send() {
        commitNow()
        guard let selection, let request = draft else { return }
        let prepared = prepared(request, at: selection)
        let id = key(selection)
        tasks[id]?.cancel()
        let exchange = Exchange(prepared: prepared)
        history[id, default: []].append(exchange)
        if history[id]!.count > 12 { history[id]!.removeFirst(history[id]!.count - 12) }
        shownExchange[id] = nil
        tasks[id] = Task { [weak self] in
            let finished = await Self.perform(exchange)
            self?.record(finished, under: id)
        }
    }

    func cancel() {
        guard let selection else { return }
        tasks[key(selection)]?.cancel()
    }

    private func record(_ exchange: Exchange, under id: String) {
        guard let index = history[id]?.firstIndex(where: { $0.id == exchange.id }) else { return }
        history[id]?[index] = exchange
        tasks[id] = nil
    }

    nonisolated private static func perform(_ exchange: Exchange) async -> Exchange {
        var exchange = exchange
        if exchange.prepared.url?.host() == nil {
            exchange.error = exchange.prepared.problems.last ?? "That isn’t a URL that can be sent."
            return exchange
        }
        do {
            exchange.response = try await APIClient.send(exchange.prepared)
        } catch {
            exchange.error = APIClient.explain(error)
        }
        return exchange
    }

    /// Sends every request in a folder (or the whole collection), one after another.
    func runFolder(_ folder: PostmanItem?) {
        commitNow()
        runTask?.cancel()
        let requests = folder?.requests ?? collection?.requests ?? []
        guard !requests.isEmpty else { return }
        run = FolderRun(folder: folder?.name ?? collection?.name ?? "Collection", steps: requests.map { RunStep(item: $0) })
        runTask = Task { [weak self] in
            for (index, item) in requests.enumerated() {
                guard !Task.isCancelled, let self, let request = item.request else { break }
                let exchange = Exchange(prepared: self.prepared(request, at: item.path))
                self.run?.steps[index].exchange = exchange
                let finished = await Self.perform(exchange)
                guard !Task.isCancelled else { break }
                self.run?.steps[index].exchange = finished
                self.history[self.key(item.path), default: []].append(finished)
            }
            self?.run?.isRunning = false
        }
    }

    func stopRun() {
        runTask?.cancel()
        run?.isRunning = false
    }

    func key(_ path: [Int]) -> String { path.map(String.init).joined(separator: ".") }
}
