import CryptoKit
import Foundation

/// An agent reviews a change the way a careful colleague would: a walkthrough of what it
/// does, then comments on the lines that need something, each with a fix to apply where one
/// fits. Dante's own security rules add their findings on the added lines.
public enum AgentReview {
    /// What's reviewed.
    public enum Scope: String, Codable, CaseIterable, Sendable, Identifiable {
        /// Everything not committed yet, untracked files included.
        case uncommitted
        /// The branch since it left the main branch, plus anything not committed.
        case branch
        /// The newest commit alone.
        case lastCommit

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .uncommitted: "Uncommitted"
            case .branch: "This branch"
            case .lastCommit: "Last commit"
            }
        }
    }

    public enum Severity: String, Codable, CaseIterable, Sendable, Comparable {
        case blocker, issue, nit

        public var title: String {
            switch self {
            case .blocker: "Blocker"
            case .issue: "Issue"
            case .nit: "Nit"
            }
        }

        var rank: Int {
            switch self {
            case .blocker: 0
            case .issue: 1
            case .nit: 2
            }
        }

        /// Blockers first.
        public static func < (a: Severity, b: Severity) -> Bool { a.rank < b.rank }

        /// The words reviewers and tools use, folded into three.
        public init(loosely word: String) {
            switch word.lowercased().trimmingCharacters(in: .whitespaces) {
            case "blocker", "critical", "high", "error", "major", "bug", "must": self = .blocker
            case "nit", "nitpick", "minor", "low", "info", "style", "trivial", "suggestion", "optional": self = .nit
            default: self = .issue
            }
        }
    }

    public enum Kind: String, Codable, CaseIterable, Sendable {
        case bug, security, performance, tests, maintainability, style, docs

        public var title: String {
            switch self {
            case .bug: "Bug"
            case .security: "Security"
            case .performance: "Performance"
            case .tests: "Tests"
            case .maintainability: "Maintainability"
            case .style: "Style"
            case .docs: "Docs"
            }
        }

        public var symbol: String {
            switch self {
            case .bug: "ladybug"
            case .security: "lock.shield"
            case .performance: "gauge.with.dots.needle.67percent"
            case .tests: "testtube.2"
            case .maintainability: "wrench.and.screwdriver"
            case .style: "textformat"
            case .docs: "doc.text"
            }
        }

        public init(loosely word: String) {
            let lower = word.lowercased()
            if let exact = Kind(rawValue: lower) { self = exact; return }
            if lower.contains("secur") || lower.contains("vuln") { self = .security }
            else if lower.contains("perf") || lower.contains("speed") { self = .performance }
            else if lower.contains("test") { self = .tests }
            else if lower.contains("doc") || lower.contains("comment") { self = .docs }
            else if lower.contains("style") || lower.contains("naming") || lower.contains("format") { self = .style }
            else if lower.contains("bug") || lower.contains("correct") || lower.contains("logic") || lower.contains("error") { self = .bug }
            else { self = .maintainability }
        }
    }

    /// One changed file and its diff.
    public struct ChangedFile: Equatable, Sendable, Identifiable {
        public enum Status: String, Codable, Sendable {
            case added, modified, deleted, renamed

            public var title: String { rawValue.capitalized }
        }

        public var path: String
        public var oldPath: String?
        public var status: Status
        public var diff: UnifiedDiff
        /// Why it isn't sent to the reviewer: a lockfile, generated, binary or too large.
        public var skipped: String?
        public var id: String { path }

        public init(path: String, oldPath: String? = nil, status: Status, diff: UnifiedDiff, skipped: String? = nil) {
            self.path = path
            self.oldPath = oldPath
            self.status = status
            self.diff = diff
            self.skipped = skipped
        }

        /// Lines of the new file that the change added, for placing comments and scanning.
        public var addedLines: [(number: Int, text: String)] {
            diff.hunks.flatMap(\.lines).compactMap { line in
                line.kind == .added ? line.newNumber.map { ($0, line.text) } : nil
            }
        }

        /// Whether a line of the new file is in (or right beside) one of the change's hunks.
        public func touches(line: Int) -> Bool {
            diff.hunks.contains { hunk in
                let numbers = hunk.lines.compactMap(\.newNumber)
                guard let first = numbers.first, let last = numbers.last else { return false }
                return line >= first - 3 && line <= last + 3
            }
        }
    }

    /// What the reviewer was shown, with a fingerprint to tell when it has changed since.
    public struct Changes: Equatable, Sendable {
        public var scope: Scope
        /// "main", or the commit's subject for the last commit.
        public var base: String
        public var files: [ChangedFile]
        public var fingerprint: String

        public init(scope: Scope, base: String, files: [ChangedFile], fingerprint: String) {
            self.scope = scope
            self.base = base
            self.files = files
            self.fingerprint = fingerprint
        }

        public var reviewed: [ChangedFile] { files.filter { $0.skipped == nil } }
        public var added: Int { reviewed.reduce(0) { $0 + $1.diff.added } }
        public var removed: Int { reviewed.reduce(0) { $0 + $1.diff.removed } }
    }

    /// A comment on a line, from an agent or a scanner.
    public struct Comment: Codable, Equatable, Sendable, Identifiable {
        public enum State: String, Codable, Sendable {
            case open, resolved, applied, dismissed

            public var isOpen: Bool { self == .open }
        }

        public var id: String
        public var path: String
        public var line: Int
        public var endLine: Int?
        public var severity: Severity
        public var kind: Kind
        public var title: String
        public var body: String
        /// The exact lines the fix replaces, as they read when the review ran.
        public var original: String?
        /// What they become; nil when there's no fix small enough to apply as it stands.
        public var suggestion: String?
        /// "Codex", "Claude" or "Security scan".
        public var source: String
        public var state: State
        /// False when the line is outside what the change touched: still worth reading.
        public var onChange: Bool

        public init(id: String? = nil, path: String, line: Int, endLine: Int? = nil, severity: Severity, kind: Kind, title: String, body: String,
                    original: String? = nil, suggestion: String? = nil, source: String, state: State = .open, onChange: Bool = true) {
            self.path = path
            self.line = line
            self.endLine = endLine
            self.severity = severity
            self.kind = kind
            self.title = title
            self.body = body
            self.original = original
            self.suggestion = suggestion
            self.source = source
            self.state = state
            self.onChange = onChange
            self.id = id ?? Self.makeID(source: source, path: path, title: title, original: original ?? "\(line)")
        }

        static func makeID(source: String, path: String, title: String, original: String) -> String {
            let digest = SHA256.hash(data: Data("\(source)\n\(path)\n\(title)\n\(original)".utf8))
            return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        }

        /// Whether Apply fix can do it here, without the agent.
        public var canApply: Bool { suggestion != nil && !(original ?? "").isEmpty && state == .open }

        public var location: String { endLine.map { $0 > line ? "\(path):\(line)–\($0)" : "\(path):\(line)" } ?? "\(path):\(line)" }
    }

    /// A file in the walkthrough.
    public struct FileNote: Codable, Equatable, Sendable, Identifiable {
        public var path: String
        public var status: ChangedFile.Status
        public var added: Int
        public var removed: Int
        public var summary: String
        public var id: String { path }

        public init(path: String, status: ChangedFile.Status, added: Int, removed: Int, summary: String) {
            self.path = path
            self.status = status
            self.added = added
            self.removed = removed
            self.summary = summary
        }
    }

    /// A finished review, saved per project on this Mac.
    public struct Result: Codable, Equatable, Sendable {
        public var scope: Scope
        public var base: String
        public var date: Date
        public var reviewer: String
        public var model: String?
        public var seconds: Double
        public var summary: String
        public var files: [FileNote]
        /// A Mermaid diagram of the flow the change touches, when one helps.
        public var diagram: String?
        public var comments: [Comment]
        /// Files left out, with why.
        public var skipped: [String: String]
        public var fingerprint: String

        public init(scope: Scope, base: String, date: Date = Date(), reviewer: String, model: String? = nil, seconds: Double = 0, summary: String,
                    files: [FileNote], diagram: String? = nil, comments: [Comment], skipped: [String: String] = [:], fingerprint: String) {
            self.scope = scope
            self.base = base
            self.date = date
            self.reviewer = reviewer
            self.model = model
            self.seconds = seconds
            self.summary = summary
            self.files = files
            self.diagram = diagram
            self.comments = comments
            self.skipped = skipped
            self.fingerprint = fingerprint
        }

        public var open: [Comment] { comments.filter(\.state.isOpen) }

        /// "1 blocker, 3 issues" for the open comments; nil when none are open.
        public var tally: String? {
            let counts = Severity.allCases.compactMap { severity -> String? in
                let count = open.filter { $0.severity == severity }.count
                guard count > 0 else { return nil }
                let word = severity.title.lowercased()
                return "\(count) \(count == 1 ? word : word + "s")"
            }
            return counts.isEmpty ? nil : counts.joined(separator: ", ")
        }
    }
}

// MARK: - Reading git's diff

extension AgentReview {
    /// Splits `git diff` output into files.
    public static func split(_ patch: String) -> [ChangedFile] {
        var files: [ChangedFile] = []
        var header: [String] = []
        var body: [String] = []
        func finish() {
            guard !header.isEmpty else { return }
            if let file = file(header: header, body: body) { files.append(file) }
            header = []
            body = []
        }
        var inBody = false
        for line in patch.components(separatedBy: "\n") {
            if line.hasPrefix("diff --git ") {
                finish()
                header = [line]
                inBody = false
                continue
            }
            guard !header.isEmpty else { continue }
            if !inBody, line.hasPrefix("@@") { inBody = true }
            if inBody { body.append(line) } else { header.append(line) }
        }
        finish()
        return files
    }

    private static func file(header: [String], body: [String]) -> ChangedFile? {
        var oldPath: String?, newPath: String?
        var status = ChangedFile.Status.modified
        var binary = false
        for line in header {
            if line.hasPrefix("--- ") { oldPath = stripPrefix(String(line.dropFirst(4))) }
            else if line.hasPrefix("+++ ") { newPath = stripPrefix(String(line.dropFirst(4))) }
            else if line.hasPrefix("rename from ") { oldPath = String(line.dropFirst(12)); status = .renamed }
            else if line.hasPrefix("rename to ") { newPath = String(line.dropFirst(10)); status = .renamed }
            else if line.hasPrefix("new file mode") { status = .added }
            else if line.hasPrefix("deleted file mode") { status = .deleted }
            else if line.hasPrefix("Binary files ") { binary = true }
        }
        // "diff --git a/x b/x" when there's no ---/+++ (binary, mode-only, pure rename).
        if newPath == nil || oldPath == nil, let first = header.first {
            let rest = first.dropFirst("diff --git ".count)
            if let range = rest.range(of: " b/") {
                oldPath = oldPath ?? stripPrefix(String(rest[..<range.lowerBound]))
                newPath = newPath ?? String(rest[range.upperBound...])
            }
        }
        let path = status == .deleted ? oldPath : (newPath ?? oldPath)
        guard let path, !path.isEmpty else { return nil }
        var diff = UnifiedDiff.parse(body.joined(separator: "\n"))
        diff.isBinary = diff.isBinary || binary
        return ChangedFile(path: path, oldPath: status == .renamed ? oldPath : nil, status: status, diff: diff)
    }

    private static func stripPrefix(_ path: String) -> String? {
        if path == "/dev/null" { return nil }
        if path.hasPrefix("a/") || path.hasPrefix("b/") { return String(path.dropFirst(2)) }
        return path
    }

    /// Why a file isn't worth a reviewer's reading, or nil.
    public static func skipReason(_ file: ChangedFile) -> String? {
        let name = (file.path as NSString).lastPathComponent.lowercased()
        if file.diff.isBinary { return "binary" }
        if file.status == .deleted { return "deleted" }
        if lockfiles.contains(name) { return "lockfile" }
        if name.hasSuffix(".min.js") || name.hasSuffix(".min.css") || name.hasSuffix(".map") { return "minified" }
        let parts = file.path.split(separator: "/").map { $0.lowercased() }
        if parts.contains(where: { generatedFolders.contains($0) }) { return "generated" }
        if file.diff.added + file.diff.removed > 3_000 { return "too large" }
        return nil
    }

    static let lockfiles: Set<String> = ["package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "cargo.lock", "go.sum", "package.resolved",
                                         "poetry.lock", "pipfile.lock", "gemfile.lock", "composer.lock", "uv.lock", "podfile.lock"]
    static let generatedFolders: Set<String> = ["node_modules", "dist", "build", ".build", "vendor", "target", "__generated__", "generated", "bin", "obj"]

    public static func fingerprint(_ patch: String) -> String {
        SHA256.hash(data: Data(patch.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - The brief and the reply

extension AgentReview {
    /// The diff as the reviewer reads it: each line with its number in the new file, so
    /// comments land on the right line.
    public static func numbered(_ file: ChangedFile) -> String {
        var out = "### \(file.path) (\(file.status.rawValue)\(file.oldPath.map { ", was \($0)" } ?? ""))\n"
        for hunk in file.diff.hunks {
            out += hunk.header + "\n"
            for line in hunk.lines {
                switch line.kind {
                case .added: out += "+\(pad(line.newNumber)) | \(line.text)\n"
                case .removed: out += "-\(pad(nil)) | \(line.text)\n"
                case .context: out += " \(pad(line.newNumber)) | \(line.text)\n"
                }
            }
        }
        return out
    }

    private static func pad(_ number: Int?) -> String {
        let text = number.map(String.init) ?? ""
        return String(repeating: " ", count: max(0, 5 - text.count)) + text
    }

    public static let system = """
        You review code changes for a colleague, carefully and kindly. You may read any file in the \
        project to check how the changed code is used, but you never change files and never run \
        commands that change anything.
        """

    /// What the reviewer is asked. Diffs past `limit` characters are cut, naming the files left out.
    public static func brief(_ changes: Changes, project: String, instructions: String? = nil, limit: Int = 160_000) -> String {
        var diff = ""
        var cut: [String] = []
        for file in changes.reviewed {
            let text = numbered(file)
            if diff.count + text.count > limit { cut.append(file.path); continue }
            diff += text + "\n"
        }
        let what: String
        switch changes.scope {
        case .uncommitted: what = "the changes not committed yet"
        case .branch: what = "this branch's changes since it left \(changes.base), including anything not committed yet"
        case .lastCommit: what = "the last commit (\(changes.base))"
        }
        var parts = ["Review \(what) in \(project). Lines are shown with their number in the new file; `+` lines were added, `-` lines removed."]
        parts.append("""
            Look for what a strong reviewer would catch: bugs and wrong logic, edge cases (empty, nil, \
            errors, concurrency), security problems, data loss, performance traps, missing or outdated \
            tests, and code that will confuse the next person. Read the surrounding code when you need to. \
            Say nothing about what's fine, and don't repeat the same point on every line it applies to.
            """)
        if let instructions, !instructions.isEmpty { parts.append("The project asks reviewers to keep in mind:\n" + instructions) }
        parts.append("""
            Reply with one JSON object and nothing else:
            {
              "summary": "two to four sentences on what the change does and whether it's ready",
              "files": [{"path": "path/in/repo", "summary": "one short line on what changed in it"}],
              "diagram": "a small Mermaid flowchart or sequenceDiagram of the flow the change touches, or empty when it wouldn't help",
              "comments": [{
                "path": "path/in/repo", "line": 12, "endLine": 14,
                "severity": "blocker | issue | nit",
                "kind": "bug | security | performance | tests | maintainability | style | docs",
                "title": "the problem in a few words",
                "body": "what's wrong, why it matters and what to do, in plain sentences (Markdown allowed)",
                "original": "the exact current lines from line to endLine, copied character for character",
                "suggestion": "those lines as they should read, or empty when the fix is bigger than these lines"
              }]
            }
            Blocker is for bugs, security holes and data loss; issue for things to fix before merging; \
            nit for small things. Use the new file's line numbers. Every file in the change goes in \
            "files". When nothing needs changing, "comments" is empty.
            """)
        if !cut.isEmpty { parts.append("Left out for length (read them yourself if they matter): " + cut.joined(separator: ", ")) }
        parts.append("The change:\n\n" + diff)
        return parts.joined(separator: "\n\n")
    }

    /// The reviewer's reply, read leniently: a JSON object anywhere in the text, any field missing.
    public static func read(_ reply: String, changes: Changes, reviewer: String) -> Result? {
        guard let json = jsonObject(in: reply), let data = json.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawReply.self, from: data) else { return nil }
        let byPath = Dictionary(changes.files.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let summaries = Dictionary((raw.files ?? []).compactMap { note in note.path.map { (clean($0), note.summary ?? "") } }, uniquingKeysWith: { a, _ in a })
        let files = changes.reviewed.map { file in
            FileNote(path: file.path, status: file.status, added: file.diff.added, removed: file.diff.removed, summary: summaries[file.path] ?? "")
        }
        var seen = Set<String>()
        let comments: [Comment] = (raw.comments ?? []).compactMap { item in
            guard let rawPath = item.path, let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
            let path = clean(rawPath)
            guard let file = byPath[path] ?? byPath.first(where: { path.hasSuffix("/" + $0.key) || $0.key.hasSuffix("/" + path) })?.value else { return nil }
            let line = max(item.line ?? 1, 1)
            let end = item.endLine.flatMap { $0 >= line ? $0 : nil }
            let original = item.original.flatMap { $0.isEmpty ? nil : $0 }
            let suggestion = item.suggestion.flatMap { $0.isEmpty || $0 == original ? nil : $0 }
            let comment = Comment(path: file.path, line: line, endLine: end, severity: Severity(loosely: item.severity ?? "issue"),
                                  kind: Kind(loosely: item.kind ?? ""), title: title, body: item.body ?? "",
                                  original: original, suggestion: original == nil ? nil : suggestion, source: reviewer,
                                  onChange: file.touches(line: line))
            return seen.insert(comment.id).inserted ? comment : nil
        }
        let diagram = raw.diagram.map(cleanDiagram).flatMap { $0.isEmpty ? nil : $0 }
        return Result(scope: changes.scope, base: changes.base, reviewer: reviewer, summary: raw.summary ?? "", files: files, diagram: diagram,
                      comments: sorted(comments), skipped: skipped(changes), fingerprint: changes.fingerprint)
    }

    public static func skipped(_ changes: Changes) -> [String: String] {
        Dictionary(changes.files.compactMap { file in file.skipped.map { (file.path, $0) } }, uniquingKeysWith: { a, _ in a })
    }

    /// Blockers first, then by file and line.
    public static func sorted(_ comments: [Comment]) -> [Comment] {
        comments.sorted { ($0.severity, $0.path, $0.line) < ($1.severity, $1.path, $1.line) }
    }

    private struct RawReply: Decodable {
        var summary: String?
        var files: [RawFile]?
        var diagram: String?
        var comments: [RawComment]?
    }

    private struct RawFile: Decodable {
        var path: String?
        var summary: String?
    }

    private struct RawComment: Decodable {
        var path: String?
        var line: Int?
        var endLine: Int?
        var severity: String?
        var kind: String?
        var title: String?
        var body: String?
        var original: String?
        var suggestion: String?

        enum CodingKeys: String, CodingKey { case path, file, line, endLine, end_line, severity, kind, category, title, body, original, suggestion }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            path = try? c.decodeIfPresent(String.self, forKey: .path) ?? c.decodeIfPresent(String.self, forKey: .file)
            line = Self.number(c, .line)
            endLine = Self.number(c, .endLine) ?? Self.number(c, .end_line)
            severity = try? c.decodeIfPresent(String.self, forKey: .severity)
            kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? (try? c.decodeIfPresent(String.self, forKey: .category))
            title = try? c.decodeIfPresent(String.self, forKey: .title)
            body = try? c.decodeIfPresent(String.self, forKey: .body)
            original = try? c.decodeIfPresent(String.self, forKey: .original)
            suggestion = try? c.decodeIfPresent(String.self, forKey: .suggestion)
        }

        /// 12 or "12".
        static func number(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
            if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return value }
            if let text = try? c.decodeIfPresent(String.self, forKey: key) { return Int(text.split(separator: "-").first ?? "") }
            return nil
        }
    }

    private static func clean(_ path: String) -> String {
        var path = path.trimmingCharacters(in: CharacterSet(charactersIn: "` ")).replacingOccurrences(of: "\\", with: "/")
        for prefix in ["./", "a/", "b/"] where path.hasPrefix(prefix) { path.removeFirst(prefix.count) }
        return path
    }

    private static func cleanDiagram(_ text: String) -> String {
        var lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if lines.first?.hasPrefix("```") == true { lines.removeFirst() }
        if lines.last?.hasPrefix("```") == true { lines.removeLast() }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The outermost `{…}` in the text, past any fence or preamble; braces inside strings count right.
    static func jsonObject(in text: String) -> String? {
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            if characters[index] == "{", let end = matchingBrace(characters, from: index) {
                let candidate = String(characters[index...end])
                if let data = candidate.data(using: .utf8), (try? JSONSerialization.jsonObject(with: data)) is [String: Any] { return candidate }
            }
            index += 1
        }
        return nil
    }

    private static func matchingBrace(_ characters: [Character], from start: Int) -> Int? {
        var depth = 0
        var inString = false
        var escaped = false
        for index in start..<characters.count {
            let character = characters[index]
            if inString {
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                continue
            }
            switch character {
            case "\"": inString = true
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
        }
        return nil
    }
}

// MARK: - Scanners and fixes

extension AgentReview {
    /// Dante's security rules on the change's added lines, as comments.
    public static func scanned(_ changes: Changes) -> [Comment] {
        var comments: [Comment] = []
        for file in changes.reviewed {
            for (number, text) in file.addedLines where !text.trimmingCharacters(in: .whitespaces).isEmpty {
                for finding in SecurityScanner.scan(text: text, path: file.path) where !SecurityReview.wholeFileRules.contains(finding.rule) {
                    let severity: Severity = finding.severity >= .high ? .blocker : finding.severity >= .medium ? .issue : .nit
                    comments.append(Comment(path: file.path, line: number, severity: severity, kind: .security, title: finding.title,
                                            body: finding.fix, original: text, source: "Security scan"))
                }
            }
        }
        var seen = Set<String>()
        return comments.filter { seen.insert($0.id).inserted }
    }

    /// The file with the comment's fix applied, or nil when the lines it replaces aren't there
    /// any more. The copy nearest the comment's line wins; trailing spaces don't count.
    public static func applying(_ comment: Comment, to text: String) -> String? {
        guard let original = comment.original, !original.isEmpty, let suggestion = comment.suggestion else { return nil }
        let newline = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.components(separatedBy: newline)
        let wanted = trimmedLines(original)
        guard !wanted.isEmpty, wanted.count <= lines.count else { return nil }
        let normal = lines.map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        var best: Int?
        for start in 0...(lines.count - wanted.count) where Array(normal[start..<start + wanted.count]) == wanted {
            if best.map({ abs(start + 1 - comment.line) < abs($0 + 1 - comment.line) }) ?? true { best = start }
        }
        guard let start = best else { return nil }
        var replacement = suggestion.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        if replacement.last == "", replacement.count > 1 { replacement.removeLast() }
        lines.replaceSubrange(start..<start + wanted.count, with: replacement)
        return lines.joined(separator: newline)
    }

    private static func trimmedLines(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n").map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        while lines.last == "" { lines.removeLast() }
        while lines.first == "", lines.count > 1 { lines.removeFirst() }
        return lines
    }

    /// The brief for the agent in charge when a fix is bigger than a few lines.
    public static func fixBrief(_ comments: [Comment]) -> String {
        var parts = ["A code review raised \(comments.count == 1 ? "this" : "these"). Fix \(comments.count == 1 ? "it" : "them") in the code, keeping each change small, and say briefly what you did. If one is wrong, say why instead of changing the code."]
        for comment in comments {
            var item = "- [\(comment.severity.rawValue)] \(comment.location) — \(comment.title)"
            if !comment.body.isEmpty { item += "\n  " + comment.body.replacingOccurrences(of: "\n", with: "\n  ") }
            if let suggestion = comment.suggestion { item += "\n  Suggested:\n  ```\n  " + suggestion.replacingOccurrences(of: "\n", with: "\n  ") + "\n  ```" }
            parts.append(item)
        }
        return parts.joined(separator: "\n\n")
    }

    /// Comments as editor diagnostics for one file: open ones only.
    public static func diagnostics(_ comments: [Comment], path: String, lineCount: Int) -> [LSPDiagnostic] {
        comments.filter { $0.path == path && $0.state.isOpen && $0.line <= max(lineCount, 1) }.map { comment in
            let start = LSPPosition(line: comment.line - 1, character: 0)
            let endLine = min(comment.endLine ?? comment.line, max(lineCount, 1)) - 1
            let end = LSPPosition(line: endLine, character: 10_000)
            return LSPDiagnostic(range: LSPRange(start: start, end: end), severity: comment.severity == .nit ? .information : .warning,
                                 message: "\(comment.title) (\(comment.source) review)", source: "Review")
        }
    }
}
