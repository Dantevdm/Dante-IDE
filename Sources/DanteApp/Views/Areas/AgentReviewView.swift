import DanteKit
import SwiftUI

/// Quality › Agent review: an agent reads the change and says what it does and what needs
/// fixing, comment by comment on the lines, each with a fix to apply where one fits.
struct AgentReviewView: View {
    enum Show: String, CaseIterable, Identifiable {
        case open, blockers, all, settled
        var id: String { rawValue }
        var title: String {
            switch self {
            case .open: "Open"
            case .blockers: "Blockers"
            case .all: "All"
            case .settled: "Settled"
            }
        }
    }

    @Environment(\.theme) private var theme
    let session: Session
    let workspace: Workspace
    @State private var show: Show = .open

    private var model: AgentReviewModel { session.agentReview }

    var body: some View {
        AreaPage(eyebrow: nil, title: "Agent review",
                 subtitle: "An agent reads your change before it leaves this Mac: what it does, and what to fix, on the lines themselves.") {
            actions
        } content: {
            if let message = model.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.dante(size: 12.5)).foregroundStyle(theme.amber.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let running = model.running, running.scope == model.scope {
                RunningCard(engine: running.engine, started: running.started, step: running.step,
                            files: model.current[model.scope]?.reviewed.map(\.path) ?? []) { model.cancel() }
            }
            if let result = model.result {
                if model.isStale(model.scope), model.running == nil {
                    staleNotice
                }
                walkthrough(result)
                if let diagram = result.diagram {
                    Card("Flow") { MermaidBlock(source: diagram) }
                }
                comments(result)
            } else if model.running == nil {
                emptyState
            }
        }
        .task(id: "\(workspace.revision)-\(model.scope.rawValue)") {
            model.load(root: workspace.url)
            await model.refresh(git: workspace.git)
        }
    }

    // MARK: Header

    @ViewBuilder private var actions: some View {
        Picker("Review", selection: Bindable(model).scope) {
            ForEach(AgentReview.Scope.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("What to review: changes not committed yet, the branch since it left the main branch, or the last commit")
        if session.reviewEngines.count > 1, let engine = session.reviewEngine {
            Menu {
                ForEach(session.reviewEngines, id: \.self) { option in
                    Button {
                        model.reviewer = option
                    } label: {
                        if option == engine { Label(option.title, systemImage: "checkmark") } else { Text(option.title) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    AgentIcon(engine: engine, size: 12)
                    Text(engine.title)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Who reviews. By default the agent that isn’t in charge, so the code gets a second pair of eyes.")
        }
        if model.running != nil {
            Button("Stop") { model.cancel() }
                .buttonStyle(DanteButtonStyle())
        } else {
            Button(model.result == nil ? "Review" : "Review again") { session.startReview() }
                .buttonStyle(DanteButtonStyle(primary: true))
                .disabled(session.reviewEngine == nil || model.current[model.scope]?.reviewed.isEmpty == true)
                .help(session.reviewEngine.map { "\($0.title) reads the change and comments on it. Nothing is changed until you apply a fix." }
                      ?? "Install Claude Code or Codex to have changes reviewed")
        }
    }

    private var staleNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath").foregroundStyle(theme.amber.color)
            Text("The change has moved on since this review.")
                .font(.dante(size: 12.5)).foregroundStyle(theme.text2.color)
            Spacer()
            LinkButton("Review again") { session.startReview() }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.amber.color.opacity(0.08)))
    }

    @ViewBuilder private var emptyState: some View {
        let changes = model.current[model.scope]
        if let changes, !changes.reviewed.isEmpty {
            EmptyState(symbol: "text.bubble", title: "Review \(count(changes.reviewed.count, "changed file"))",
                       message: "\(changes.reviewed.prefix(4).map(\.path).joined(separator: ", "))\(changes.reviewed.count > 4 ? " and \(changes.reviewed.count - 4) more" : ""). +\(changes.added) −\(changes.removed) lines.\(session.reviewEngine.map { " \($0.title) reads them, and the project around them, without changing anything." } ?? "")") {
                Button("Review") { session.startReview() }
                    .buttonStyle(DanteButtonStyle(primary: true))
                    .disabled(session.reviewEngine == nil)
            }
        } else if changes != nil {
            EmptyState(symbol: "checkmark.circle", title: "Nothing to review",
                       message: model.scope == .uncommitted ? "Everything is committed. Review the branch or the last commit instead." : "This has no changes a reviewer reads.") { EmptyView() }
        } else if model.errorMessage == nil {
            ProgressView().frame(maxWidth: .infinity, minHeight: 160)
        }
    }

    // MARK: Walkthrough

    private func walkthrough(_ result: AgentReview.Result) -> some View {
        Card("Walkthrough", trailing: {
            HStack(spacing: 6) {
                Text("\(result.reviewer)\(result.model.map { " · \($0)" } ?? "") · \(result.date.formatted(.relative(presentation: .named)))")
                    .font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
            }
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(AgentReview.Severity.allCases, id: \.self) { severity in
                        let count = result.open.filter { $0.severity == severity }.count
                        if count > 0 {
                            Chip(text: "\(count) \(severity.title.lowercased())\(count == 1 ? "" : "s")", symbol: Self.symbol(severity), color: Self.color(severity, theme))
                        }
                    }
                    if result.open.isEmpty {
                        Chip(text: result.comments.isEmpty ? "No comments" : "All settled", symbol: "checkmark.seal.fill", color: theme.green.color)
                    }
                }
                if !result.summary.isEmpty { MarkdownText(text: result.summary) }
                VStack(spacing: 0) {
                    ForEach(result.files) { file in
                        FileRow(file: file, comments: result.open.filter { $0.path == file.path }.count) {
                            session.open(file: workspace.url.appending(path: file.path))
                        }
                        if file.id != result.files.last?.id { Rectangle().fill(theme.line.color).frame(height: 1) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.ground.color))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.line.color))
                if !result.skipped.isEmpty {
                    Text("Not reviewed: " + result.skipped.sorted { $0.key < $1.key }.map { "\(($0.key as NSString).lastPathComponent) (\($0.value))" }.joined(separator: ", "))
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
                }
            }
        }
    }

    // MARK: Comments

    private func shown(_ result: AgentReview.Result) -> [AgentReview.Comment] {
        switch show {
        case .open: result.open
        case .blockers: result.open.filter { $0.severity == .blocker }
        case .all: result.comments
        case .settled: result.comments.filter { !$0.state.isOpen }
        }
    }

    @ViewBuilder private func comments(_ result: AgentReview.Result) -> some View {
        if !result.comments.isEmpty {
            let list = shown(result)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("Comments").font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color)
                    ForEach(Show.allCases) { option in
                        Button { show = option } label: { Chip(text: option.title, selected: show == option) }
                            .buttonStyle(.plain)
                    }
                    Spacer()
                    let fixable = result.open.filter { $0.severity != .nit }
                    if !fixable.isEmpty {
                        Button {
                            session.fixReviewComments(fixable)
                        } label: {
                            Label("Fix \(fixable.count == 1 ? "it" : "all \(fixable.count)") with \(session.agentName)", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(DanteButtonStyle())
                        .help("Hands the open blockers and issues to the agent in charge, which changes the code with your approval as usual")
                    }
                }
                if list.isEmpty {
                    Text(show == .open ? "Nothing open. Settled comments are under Settled." : "None here.")
                        .font(.dante(size: 12.5)).foregroundStyle(theme.text3.color)
                }
                ForEach(groups(list), id: \.path) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            session.open(file: workspace.url.appending(path: group.path))
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.text").foregroundStyle(theme.text3.color)
                                Text(group.path).font(.dante(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(theme.text.color)
                                Text("\(group.comments.count)").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                            }
                        }
                        .buttonStyle(.plain)
                        ForEach(group.comments) { comment in
                            CommentCard(comment: comment, agent: session.agentName,
                                        open: { session.openReviewComment(comment) },
                                        apply: { session.applyReviewFix(comment) },
                                        fix: { session.fixReviewComments([comment]) },
                                        set: { model.set(comment, to: $0) })
                        }
                    }
                }
            }
            .animation(.snappy(duration: 0.25), value: list.map(\.id))
        }
    }

    private func groups(_ comments: [AgentReview.Comment]) -> [(path: String, comments: [AgentReview.Comment])] {
        var order: [String] = []
        var byPath: [String: [AgentReview.Comment]] = [:]
        for comment in comments {
            if byPath[comment.path] == nil { order.append(comment.path) }
            byPath[comment.path, default: []].append(comment)
        }
        return order.map { ($0, byPath[$0] ?? []) }
    }

    private func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    static func color(_ severity: AgentReview.Severity, _ theme: Theme) -> Color {
        switch severity {
        case .blocker: theme.red.color
        case .issue: theme.amber.color
        case .nit: theme.text3.color
        }
    }

    static func symbol(_ severity: AgentReview.Severity) -> String {
        switch severity {
        case .blocker: "exclamationmark.octagon.fill"
        case .issue: "exclamationmark.triangle.fill"
        case .nit: "circle.fill"
        }
    }
}

/// While the reviewer works: who, for how long, and what it's reading.
private struct RunningCard: View {
    @Environment(\.theme) private var theme
    let engine: AgentEngine
    let started: Date
    let step: String
    let files: [String]
    let stop: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AgentIcon(engine: engine, size: 22, isWorking: true).frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 5) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = Int(context.date.timeIntervalSince(started))
                    Text("\(step)… \(seconds / 60 > 0 ? "\(seconds / 60) min " : "")\(seconds % 60) s")
                        .font(.dante(size: 13, weight: .medium)).foregroundStyle(theme.text.color)
                        .monospacedDigit()
                }
                Text("It reads the change and the code around it, read-only. A review takes a minute or a few, longer for big changes.")
                    .font(.dante(size: 12)).foregroundStyle(theme.text2.color)
                    .fixedSize(horizontal: false, vertical: true)
                if !files.isEmpty {
                    Text(files.prefix(6).joined(separator: " · ") + (files.count > 6 ? " · \(files.count - 6) more" : ""))
                        .font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color)
                        .lineLimit(2)
                }
            }
            Spacer()
            Button("Stop", action: stop).buttonStyle(DanteButtonStyle())
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.card.color))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.accent.color.opacity(0.5)))
    }
}

private struct FileRow: View {
    @Environment(\.theme) private var theme
    let file: AgentReview.FileNote
    let comments: Int
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(String(file.status.rawValue.prefix(1)).uppercased())
                    .font(.dante(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(file.status == .added ? theme.green.color : file.status == .deleted ? theme.red.color : theme.accent.color)
                    .frame(width: 12)
                    .help(file.status.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.path).font(.dante(size: 12, design: .monospaced)).foregroundStyle(theme.text.color)
                        .lineLimit(1).truncationMode(.middle)
                    if !file.summary.isEmpty {
                        Text(file.summary).font(.dante(size: 12)).foregroundStyle(theme.text2.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if comments > 0 {
                    Label("\(comments)", systemImage: "text.bubble").font(.dante(size: 11)).foregroundStyle(theme.amber.color)
                }
                Text("+\(file.added)").font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.green.color)
                Text("−\(file.removed)").font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.red.color)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(hovering ? theme.raised.color : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(file.path)")
    }
}

/// One comment: what's wrong, where, and the fix as a small diff.
private struct CommentCard: View {
    @Environment(\.theme) private var theme
    let comment: AgentReview.Comment
    let agent: String
    let open: () -> Void
    let apply: () -> Void
    let fix: () -> Void
    let set: (AgentReview.Comment.State) -> Void

    var body: some View {
        let tint = AgentReviewView.color(comment.severity, theme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: AgentReviewView.symbol(comment.severity))
                    .font(.dante(size: comment.severity == .nit ? 6 : 12)).foregroundStyle(tint)
                    .frame(width: 14)
                Text(comment.title).font(.dante(size: 13, weight: .semibold)).foregroundStyle(theme.text.color)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !comment.state.isOpen {
                    Text(comment.state.rawValue.capitalized).font(.dante(size: 11)).foregroundStyle(theme.green.color)
                }
            }
            HStack(spacing: 6) {
                Chip(text: comment.severity.title, color: tint)
                Chip(text: comment.kind.title, symbol: comment.kind.symbol)
                Button(action: open) {
                    Chip(text: "line \(comment.endLine.map { $0 > comment.line ? "\(comment.line)–\($0)" : "\(comment.line)" } ?? "\(comment.line)")", symbol: "arrow.up.forward.square", mono: true)
                }
                .buttonStyle(.plain)
                .help("Open \(comment.location)")
                Text(comment.source + (comment.onChange ? "" : " · outside the change"))
                    .font(.dante(size: 11)).foregroundStyle(theme.text3.color)
            }
            .padding(.leading, 22)
            if !comment.body.isEmpty {
                MarkdownText(text: comment.body).padding(.leading, 22)
            }
            if let original = comment.original, comment.suggestion != nil || comment.source == "Security scan" {
                SuggestionDiff(original: original, suggestion: comment.suggestion).padding(.leading, 22)
            }
            if comment.state.isOpen {
                HStack(spacing: 8) {
                    if comment.canApply {
                        Button("Apply fix", action: apply)
                            .buttonStyle(DanteButtonStyle(primary: true))
                            .help("Replaces these lines with the suggestion. The editor's undo takes it back.")
                    }
                    Button("Fix with \(agent)", action: fix)
                        .buttonStyle(DanteButtonStyle(primary: !comment.canApply))
                        .help("Hands this comment to the agent in charge")
                    Button("Resolve") { set(.resolved) }
                        .buttonStyle(DanteButtonStyle())
                        .help("You've dealt with it")
                    Button("Dismiss") { set(.dismissed) }
                        .buttonStyle(DanteButtonStyle())
                        .help("Not worth changing")
                }
                .controlSize(.small)
                .padding(.leading, 22)
            } else {
                LinkButton("Reopen") { set(.open) }.padding(.leading, 22)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.card.color))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10, style: .continuous).fill(tint).frame(width: 3)
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.line.color))
        .opacity(comment.state.isOpen ? 1 : 0.65)
    }
}

/// The lines as they are and as the review suggests, red over green.
private struct SuggestionDiff: View {
    @Environment(\.theme) private var theme
    let original: String
    let suggestion: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines(original).enumerated()), id: \.offset) { _, line in
                row(suggestion == nil ? " " : "−", line, suggestion == nil ? nil : theme.red.color)
            }
            if let suggestion {
                ForEach(Array(lines(suggestion).enumerated()), id: \.offset) { _, line in
                    row("+", line, theme.green.color)
                }
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.ground.color))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.line.color))
        .textSelection(.enabled)
    }

    private func lines(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n")
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        return Array(lines.prefix(40))
    }

    private func row(_ sign: String, _ text: String, _ tint: Color?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(sign).foregroundStyle(tint ?? theme.text3.color).frame(width: 10)
            Text(text.isEmpty ? " " : text).foregroundStyle(theme.text.color)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.dante(size: 11.5, design: .monospaced))
        .padding(.horizontal, 10).padding(.vertical, 1)
        .background(tint?.opacity(0.1) ?? Color.clear)
    }
}
