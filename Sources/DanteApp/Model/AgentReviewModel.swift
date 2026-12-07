import DanteKit
import Foundation

/// Quality › Agent review: one agent reviews a change (uncommitted, the branch, or the last
/// commit) read-only, Dante's security rules add theirs, and the comments can be applied,
/// handed to the agent in charge, resolved or dismissed. Reviews are kept per project on this Mac.
@MainActor
@Observable
final class AgentReviewModel {
    var scope: AgentReview.Scope = .uncommitted
    private(set) var results: [AgentReview.Scope: AgentReview.Result] = [:]
    /// What the scope looks like now, to say whether the review is out of date.
    private(set) var current: [AgentReview.Scope: AgentReview.Changes] = [:]
    private(set) var running: (engine: AgentEngine, scope: AgentReview.Scope, started: Date, step: String)?
    var errorMessage: String?
    /// Who reviews; nil picks the agent not in charge when it's here.
    var reviewer: AgentEngine? {
        get { UserDefaults.standard.string(forKey: "agentReview.reviewer").flatMap(AgentEngine.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "agentReview.reviewer") }
    }
    @ObservationIgnored private var root: URL?
    @ObservationIgnored private var task: Task<Void, Never>?

    var result: AgentReview.Result? { results[scope] }

    /// True when the change has moved on since the review.
    func isStale(_ scope: AgentReview.Scope) -> Bool {
        guard let result = results[scope], let now = current[scope] else { return false }
        return result.fingerprint != now.fingerprint
    }

    func load(root: URL) {
        guard self.root != root else { return }
        self.root = root
        results = AgentReviewStore.load(for: root)
        if let latest = results.values.max(by: { $0.date < $1.date }) { scope = latest.scope }
    }

    /// Reads the scope's change without reviewing it, for the file list and staleness.
    func refresh(git: GitLocation) async {
        let scope = scope
        do {
            current[scope] = try await AgentReview.gather(scope, git: git)
            if self.scope == scope { errorMessage = nil }
        } catch {
            current[scope] = nil
            if self.scope == scope, running == nil { errorMessage = error.localizedDescription }
        }
    }

    func review(with engine: AgentEngine, root: URL, git: GitLocation, claudeExecutable: String?, customInstructions: String?) {
        guard running == nil else { return }
        let scope = scope
        errorMessage = nil
        running = (engine, scope, Date(), "Reading the change")
        task = Task { [weak self] in
            await self?.run(engine: engine, scope: scope, root: root, git: git, claudeExecutable: claudeExecutable, customInstructions: customInstructions)
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        running = nil
    }

    private func run(engine: AgentEngine, scope: AgentReview.Scope, root: URL, git: GitLocation, claudeExecutable: String?, customInstructions: String?) async {
        defer { running = nil; task = nil }
        let started = Date()
        let ledger = AgentLedger.standard
        do {
            let changes = try await AgentReview.gather(scope, git: git)
            current[scope] = changes
            guard !changes.reviewed.isEmpty else {
                errorMessage = changes.files.isEmpty ? "Nothing to review: \(emptyMessage(scope))" : "Only files a reviewer skips changed (\(changes.files.map(\.path).joined(separator: ", ")))."
                return
            }
            running?.step = "\(engine.title) is reading \(changes.reviewed.count == 1 ? "1 file" : "\(changes.reviewed.count) files")"
            let prompt = AgentReview.system + "\n\n" + AgentReview.brief(changes, project: root.lastPathComponent, instructions: customInstructions)
            let text: String
            let model: String
            var tokens = (input: 0, output: 0)
            switch engine {
            case .codex:
                guard let path = Session.codexPath else { throw GatherFailure("Codex isn’t installed.") }
                let chosen = Preferences.shared.codexModel.isEmpty ? nil : Preferences.shared.codexModel
                let reply = try await Codex(executable: path).ask(prompt, in: root.path, model: chosen, timeout: 1200)
                (text, model, tokens) = (reply.text, chosen ?? "codex", (reply.inputTokens, reply.outputTokens))
            case .claude:
                guard let executable = claudeExecutable else { throw GatherFailure("Claude Code isn’t installed.") }
                let chosen = Preferences.shared.claudeModel.argument
                let reply = try await ClaudeOpinion(executable: executable).ask(prompt, in: root.path, model: chosen, timeout: 1200)
                (text, model, tokens) = (reply.text, chosen ?? "claude", (reply.inputTokens, reply.outputTokens))
            }
            try Task.checkCancellation()
            guard var result = AgentReview.read(text, changes: changes, reviewer: engine.title) else {
                throw GatherFailure("\(engine.title)’s answer couldn’t be read as a review. Try again, or ask the other agent.")
            }
            result.model = model
            result.seconds = Date().timeIntervalSince(started)
            // The scanners' findings join in, unless the agent already said the same on that line.
            let agentLines = Set(result.comments.filter { $0.kind == .security }.map { "\($0.path):\($0.line)" })
            result.comments = AgentReview.sorted(result.comments + AgentReview.scanned(changes).filter { !agentLines.contains("\($0.path):\($0.line)") })
            // Comments already settled in the last review of this scope stay settled.
            if let earlier = results[scope] {
                let settled = Dictionary(earlier.comments.filter { !$0.state.isOpen }.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
                for index in result.comments.indices { if let state = settled[result.comments[index].id] { result.comments[index].state = state } }
            }
            results[scope] = result
            AgentReviewStore.save(results, for: root)
            ledger.append(AgentJob(kind: "review", provider: engine == .codex ? .codex : .claude, model: model, project: root.lastPathComponent,
                                   promptTokens: tokens.input, outputTokens: tokens.output, seconds: result.seconds,
                                   requestedBy: "you", title: "Review: \(scope.title.lowercased())", why: "Catch problems before they're committed or merged",
                                   gist: result.tally ?? "No comments"))
        } catch is CancellationError {
        } catch {
            if Task.isCancelled { return }
            errorMessage = error.localizedDescription
            ledger.append(AgentJob(kind: "review", provider: engine == .codex ? .codex : .claude, model: engine.title.lowercased(),
                                   project: root.lastPathComponent, seconds: Date().timeIntervalSince(started), outcome: .failed,
                                   requestedBy: "you", title: "Review: \(scope.title.lowercased())", gist: AgentJob.gist(of: error.localizedDescription)))
        }
    }

    private func emptyMessage(_ scope: AgentReview.Scope) -> String {
        switch scope {
        case .uncommitted: "everything is committed."
        case .branch: "this branch has no changes of its own."
        case .lastCommit: "the last commit changes no files."
        }
    }

    struct GatherFailure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    func set(_ comment: AgentReview.Comment, to state: AgentReview.Comment.State) {
        guard var result = results[scope], let index = result.comments.firstIndex(where: { $0.id == comment.id }) else { return }
        result.comments[index].state = state
        results[scope] = result
        if let root { AgentReviewStore.save(results, for: root) }
    }

    /// Open comments for a file, from the newest review of any scope that has them.
    func openComments(path: String) -> [AgentReview.Comment] {
        guard let latest = results.values.filter({ $0.comments.contains { $0.path == path && $0.state.isOpen } }).max(by: { $0.date < $1.date }) else { return [] }
        return latest.comments.filter { $0.path == path && $0.state.isOpen }
    }
}

extension Session {
    /// The reviewer a review uses: the one picked, else the agent not in charge, else the one in charge.
    var reviewEngine: AgentEngine? {
        let available = reviewEngines
        if let chosen = agentReview.reviewer, available.contains(chosen) { return chosen }
        let lead = claude?.engine ?? Preferences.shared.agentEngine
        if available.contains(lead.partner) { return lead.partner }
        return available.first
    }

    var reviewEngines: [AgentEngine] {
        var engines: [AgentEngine] = []
        if claude?.executable != nil { engines.append(.claude) }
        if Self.codexPath != nil, remoteSync == nil { engines.append(.codex) }
        return engines
    }

    func startReview(_ scope: AgentReview.Scope? = nil) {
        guard let workspace else { return }
        if let scope { agentReview.scope = scope }
        guard let engine = reviewEngine else {
            agentReview.errorMessage = "Neither Claude Code nor Codex is on this Mac. The agent panel shows how to install one."
            return
        }
        let instructions = CodeReview.Policy.load(projectRoot: workspace.url).instructions
        agentReview.review(with: engine, root: workspace.url, git: workspace.git, claudeExecutable: claude?.executable, customInstructions: instructions)
    }

    /// Applies a comment's fix: in the editor when the file is open (one undoable edit), else on disk.
    func applyReviewFix(_ comment: AgentReview.Comment) {
        guard let workspace else { return }
        let url = workspace.url.appending(path: comment.path)
        if let document = workspace.documents.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
            guard let fixed = AgentReview.applying(comment, to: document.text) else { return reviewFixFailed() }
            document.text = fixed
            save(document, tidy: false)
        } else {
            guard let text = try? String(contentsOf: url, encoding: .utf8), let fixed = AgentReview.applying(comment, to: text) else { return reviewFixFailed() }
            do { try fixed.write(to: url, atomically: true, encoding: .utf8) } catch { return agentReview.errorMessage = error.localizedDescription }
        }
        agentReview.set(comment, to: .applied)
    }

    private func reviewFixFailed() {
        agentReview.errorMessage = "Those lines have changed since the review, so the fix can’t be applied as it stands. Fix with agent can still do it."
    }

    /// Hands comments to the agent in charge, which changes the code (with approvals and undo as usual).
    func fixReviewComments(_ comments: [AgentReview.Comment]) {
        guard !comments.isEmpty else { return }
        let title = comments.count == 1 ? "Fix: \(comments[0].title)" : "Fix \(comments.count) review comments"
        askClaude(title, instructions: AgentReview.fixBrief(comments))
    }

    func openReviewComment(_ comment: AgentReview.Comment) {
        guard let workspace else { return }
        open(file: workspace.url.appending(path: comment.path), line: comment.line)
    }

    /// Open review comments on a document, drawn in the editor like a language server's.
    func reviewDiagnostics(for document: EditorDocument) -> [LSPDiagnostic] {
        guard let workspace else { return [] }
        let path = ProposedChange.relativePath(of: document.url, in: workspace.url)
        let comments = agentReview.openComments(path: path)
        guard !comments.isEmpty else { return [] }
        let lineCount = document.text.reduce(into: 1) { if $1 == "\n" { $0 += 1 } }
        return AgentReview.diagnostics(comments, path: path, lineCount: lineCount)
    }
}
