import DanteKit
import SwiftUI

/// The Claude pair panel: the conversation, proposed changes to approve, and the composer.
struct ClaudePanel: View {
    @Environment(\.theme) private var theme
    let session: Session
    let workspace: Workspace
    let claude: ClaudeSession

    var body: some View {
        VStack(spacing: 0) {
            header
            if !session.jobs.open.isEmpty || session.jobs.starting != nil {
                JobStrip(session: session)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            ContextChips(session: session, workspace: workspace)
            Rectangle().fill(theme.line.color).frame(height: 1)
            if !claude.engineAvailable, !claude.items.isEmpty {
                providerUnavailable("\(claude.engine == .claude ? "Claude Code" : "Codex") isn’t on this Mac. Clear the conversation to see how to install it\(otherAvailable ? ", or switch to \(claude.engine.partner.title) above" : "").")
            }
            if let id = session.shownJob, let job = session.jobs.record(id) {
                JobBanner(session: session, job: job)
                Rectangle().fill(theme.line.color).frame(height: 1)
            }
            Transcript(session: session, claude: claude)
                .id(session.shownJob ?? "main")
            if claude.needsLogin {
                SignInBanner(session: session)
            }
            ApplyAllBar(claude: claude)
            CarryOnBar(claude: claude)
            Composer(session: session, claude: claude)
        }
        .background(theme.panel.color)
        .modifier(AcceptsAttachments(session: session))
        .animation(.snappy(duration: 0.3), value: session.jobs.open.isEmpty && session.jobs.starting == nil)
    }

    private var otherAvailable: Bool {
        claude.engine == .claude ? Session.codexPath != nil && claude.remote == nil : claude.executable != nil || claude.remote != nil
    }

    private func providerUnavailable(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.dante(size: 11.5))
            .foregroundStyle(theme.amber.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.amber.color.opacity(0.08))
    }

    private var header: some View {
        HStack(spacing: 8) {
            AgentIcon(engine: claude.engine, size: 22, isWorking: claude.state == .working)
                .frame(width: 26, height: 26)
                .animation(.snappy(duration: 0.25), value: claude.engine)
            VStack(alignment: .leading, spacing: 1) {
                EngineSwitch(session: session, claude: claude)
                if let subtitle {
                    Text(subtitle).font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .layoutPriority(-1)
            Spacer(minLength: 4)
            // Icons only when the panel is too narrow for the labels.
            ViewThatFits(in: .horizontal) {
                controls()
                controls().labelStyle(.iconOnly)
                controls(compact: true).labelStyle(.iconOnly)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }

    /// `compact` leaves out what's also in Settings and the composer's commands.
    private func controls(compact: Bool = false) -> some View {
        HStack(spacing: compact ? 4 : 8) {
            InboxButton(session: session)
            ApprovalMenu(session: session)
            if !compact {
                Button {
                    Preferences.shared.claudeAsksFirst.toggle()
                } label: {
                    Label("Questions", systemImage: Preferences.shared.claudeAsksFirst ? "questionmark.bubble.fill" : "questionmark.bubble")
                        .font(.dante(size: 11, weight: .medium))
                        .foregroundStyle(Preferences.shared.claudeAsksFirst ? theme.accent.color : theme.text3.color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Preferences.shared.claudeAsksFirst ? theme.accentTint.color : .clear))
                        .overlay(Capsule().strokeBorder(Preferences.shared.claudeAsksFirst ? theme.accentLine.color : theme.line2.color))
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .help(Preferences.shared.claudeAsksFirst
                      ? "On: Claude asks clarifying questions before starting anything ambiguous. Click to let it go straight ahead. (Approvals are the menu beside this.)"
                      : "Off: Claude goes straight ahead without clarifying questions. (Approvals are the menu beside this.)")
            }
            NewJobButton(session: session)
            if !compact, claude.engine == .claude, session.shownJob == nil {
                IconButton(symbol: "clock.arrow.circlepath", label: "Earlier conversations") { session.claudeShowsHistory.toggle() }
                    .popover(isPresented: Bindable(session).claudeShowsHistory, arrowEdge: .bottom) {
                        ConversationHistory(session: session) { session.claudeShowsHistory = false }
                    }
            }
            IconButton(symbol: "square.and.pencil", label: "New conversation (the current one stays in Earlier conversations)") { claude.reset() }
                .disabled(claude.items.isEmpty || session.shownJob != nil)
            IconButton(symbol: "sidebar.right", label: Shortcuts.label("Hide \(session.agentName)", "toggleClaude")) {
                withAnimation(.snappy(duration: 0.22)) { session.showsClaude = false }
            }
        }
    }

    /// Only while there's something to say; at rest the approval menu says how Claude works.
    private var subtitle: String? {
        switch claude.state {
        case .unavailable: "Not available"
        case .working where !claude.pendingApprovals.isEmpty: "Waiting for you"
        case .working: "Working…"
        case .idle: nil
        }
    }
}

/// Who's in charge of this window's conversation: Claude or Codex. Switching hands the
/// conversation over with a summary; the choice is also the default for new windows.
private struct EngineSwitch: View {
    @Environment(\.theme) private var theme
    let session: Session
    let claude: ClaudeSession

    var body: some View {
        HStack(spacing: 1) {
            ForEach(AgentEngine.allCases) { engine in
                let selected = claude.engine == engine
                Button {
                    choose(engine)
                } label: {
                    Text(engine.title)
                        .font(.dante(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? theme.text.color : theme.text3.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(selected ? theme.raised.color : .clear))
                        .overlay(Capsule().strokeBorder(selected ? theme.line2.color : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!available(engine) || claude.state == .working)
                .help(help(engine))
            }
        }
        .padding(1)
        .background(Capsule().fill(theme.line.color.opacity(0.5)))
        .fixedSize()
        .animation(.snappy(duration: 0.2), value: claude.engine)
    }

    private func available(_ engine: AgentEngine) -> Bool {
        if engine == .claude { return claude.executable != nil || claude.remote != nil }
        return Session.codexPath != nil && claude.remote == nil
    }

    private func help(_ engine: AgentEngine) -> String {
        if engine == .codex, Session.codexPath == nil { return "Codex isn’t installed: get the Codex CLI or the ChatGPT app." }
        if engine == .codex, claude.remote != nil { return "Codex runs on this Mac only for now." }
        if engine == .claude, claude.executable == nil, claude.remote == nil { return "Claude Code isn’t installed on this Mac." }
        if claude.engine == engine { return "\(engine.title) is in charge; it can ask \(engine.partner.title) for a second opinion." }
        return "Put \(engine.title) in charge. It picks up this conversation from a summary."
    }

    private func choose(_ engine: AgentEngine) {
        guard engine != claude.engine else { return }
        if engine == .claude { claude.keepClaude() }
        claude.engine = engine
        Preferences.shared.agentEngine = engine
        session.applyClaudePreferences()
    }
}

/// Over the composer while file edits wait: which files, Apply all, and the option to apply
/// the rest of the turn's edits as they come (Undo this turn still puts them back).
private struct ApplyAllBar: View {
    @Environment(\.theme) private var theme
    let claude: ClaudeSession

    var body: some View {
        let edits = claude.pendingApprovals.filter { $0.change != nil }
        if claude.appliesRestOfTurn, claude.state == .working {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle").foregroundStyle(theme.green.color)
                Text("Applying this turn’s edits as they come").foregroundStyle(theme.text2.color)
                Spacer()
                Button("Stop") { claude.stopApplyingRestOfTurn() }.buttonStyle(.plain).foregroundStyle(theme.accent.color)
            }
            .font(.dante(size: 11.5))
            .padding(.horizontal, 14)
            .padding(.top, 8)
        } else if !edits.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(edits.count == 1 ? "1 edit waiting" : "\(edits.count) edits waiting")
                        .font(.dante(size: 11.5, weight: .semibold)).foregroundStyle(theme.text.color)
                    Text(files(edits)).font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                }
                HStack(spacing: 6) {
                    Button(edits.count == 1 ? "Apply" : "Apply all") { claude.applyAll() }
                        .buttonStyle(DanteButtonStyle(primary: true))
                    Button("Apply the rest of this turn") { claude.applyAll(restOfTurn: true) }
                        .buttonStyle(DanteButtonStyle())
                        .help("Applies these and every edit Claude makes until the turn ends. Undo this turn puts them all back.")
                    Spacer()
                    Button("Decline all") { for edit in edits { claude.decline(edit.id) } }
                        .buttonStyle(.plain).font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.card.color))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.accentLine.color))
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
    }

    private func files(_ edits: [ToolActivity]) -> String {
        var names: [String] = []
        for edit in edits { if let name = edit.change?.url.lastPathComponent, !names.contains(name) { names.append(name) } }
        return names.joined(separator: ", ")
    }
}

/// A turn stopped at the usage limit waits to carry on by itself when the limit resets.
private struct CarryOnBar: View {
    @Environment(\.theme) private var theme
    let claude: ClaudeSession

    var body: some View {
        if let at = claude.continuesAt {
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(theme.accent.color)
                Text("Carries on by itself at \(at.formatted(date: .omitted, time: .shortened)), when the limit resets")
                    .foregroundStyle(theme.text2.color)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Now") { claude.continueNow() }
                    .buttonStyle(.plain).foregroundStyle(theme.accent.color)
                    .help("Try straight away, in case the limit has already lifted")
                Button("Cancel") { claude.cancelContinue() }
                    .buttonStyle(.plain).foregroundStyle(theme.text3.color)
            }
            .font(.dante(size: 11.5))
            .padding(.horizontal, 14)
            .padding(.top, 8)
        }
    }
}

/// What Claude can see: the open file.
private struct ContextChips: View {
    @Environment(\.theme) private var theme
    let session: Session
    let workspace: Workspace

    var body: some View {
        HStack(spacing: 6) {
            if let document = workspace.activeDocument {
                chip(document.name, symbol: "doc.text")
                    .help("Claude sees which file is open and where the cursor is")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.dante(size: 11))
            .foregroundStyle(theme.text2.color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.card.color))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.line.color))
    }
}

private struct Transcript: View {
    @Environment(\.theme) private var theme
    let session: Session
    let claude: ClaudeSession
    /// How many of your messages, and what followed each, are drawn. A long conversation
    /// drawn whole made every streamed word cost as much as the whole transcript.
    @State private var shownTurns = Transcript.turnsShown

    static let turnsShown = 6

    var body: some View {
        if claude.items.isEmpty {
            EmptyConversation(session: session, claude: claude)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                // Not lazy: a lazy stack re-estimates row heights as text streams in, which
                // makes the conversation jump up and down.
                VStack(alignment: .leading, spacing: 14) {
                    let window = Self.window(claude.items, turns: shownTurns)
                    if window.hiddenTurns > 0 {
                        EarlierButton(turns: window.hiddenTurns) { shownTurns += Self.turnsShown }
                    }
                    let working = claude.state == .working
                    ForEach(Self.segments(window.items)) { segment in
                        switch segment {
                        case .item(let item):
                            TranscriptRow(item: item, claude: claude, checkpoint: claude.checkpoints[item.id], isWorking: working)
                                .equatable()
                        case .tools(let items):
                            ToolGroup(items: items, claude: claude).equatable()
                        }
                    }
                    if claude.state == .working, claude.pendingApprovals.isEmpty {
                        ThinkingDots().padding(.leading, 2)
                    }
                    if claude.state == .idle, claude.queued.isEmpty, case .assistant(let text)? = claude.items.last?.content,
                       let choices = ReplyChoices.parse(text) {
                        ChoiceChips(choices: choices) { session.askClaude($0, in: claude) }
                            .id(claude.items.last?.id)
                    }
                    ForEach(claude.queued) { message in
                        QueuedRow(message: message) { claude.cancelQueued(message.id) }
                    }
                }
                .padding(14)
            }
            .defaultScrollAnchor(.bottom)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            // A new conversation starts with only its latest turns drawn again.
            .onChange(of: claude.items.first?.id) { shownTurns = Self.turnsShown }
        }
    }

    /// The items of the last `turns` turns, and how many turns are left out before them.
    static func window(_ items: [TranscriptItem], turns: Int) -> (items: ArraySlice<TranscriptItem>, hiddenTurns: Int) {
        let starts = TranscriptTrim.turnStarts(items)
        guard starts.count > turns, let first = items.firstIndex(where: { $0.id == starts[starts.count - turns] }) else {
            return (items[...], 0)
        }
        return (items[first...], starts.count - turns)
    }
}

/// "Show 12 earlier messages" above the turns drawn.
private struct EarlierButton: View {
    @Environment(\.theme) private var theme
    let turns: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Show earlier messages (\(turns) more)", systemImage: "arrow.up")
                .font(.dante(size: 11.5, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.card.color))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.line.color))
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.text2.color)
        .help("Only the latest messages are drawn, which keeps a long conversation quick. The agent still has all of it.")
    }
}

extension Transcript {
    enum Segment: Identifiable {
        case item(TranscriptItem)
        /// Two or more routine steps in a row (reads, searches, commands, and the short notes
        /// between them), shown as one line.
        case tools([TranscriptItem])

        var id: String {
            switch self {
            case .item(let item): item.id
            case .tools(let items): "group-" + (items.first?.id ?? "")
            }
        }
    }

    /// Tools that only look around or run something, with nothing to review or decide.
    static func isRoutine(_ tool: ToolActivity) -> Bool {
        guard tool.change == nil, tool.ruleNote == nil, tool.securityNote == nil, !tool.isAwaitingApproval,
              !["AskUserQuestion", "ExitPlanMode", "EnterPlanMode"].contains(tool.name), !isDelegation(tool) else { return false }
        switch tool.status {
        case .done, .running: return true
        case .failed(let message): return ToolRow.routineFailure(message) != nil
        default: return false
        }
    }

    static func isDelegation(_ tool: ToolActivity) -> Bool {
        ["Task", "Agent", "mcp__dante__delegate", "mcp__dante__ask_codex", "mcp__dante__ask_claude",
         "mcp__dante__ask_grok", "mcp__dante__decide", "mcp__dante__team"].contains(tool.name)
    }

    static func segments<Items: Collection<TranscriptItem>>(_ items: Items) -> [Segment] {
        var segments: [Segment] = []
        var run: [TranscriptItem] = []
        func flush() {
            // Notes at the end of a run aren't between steps: they stay as they are.
            var trailing: [TranscriptItem] = []
            while let last = run.last, !isTool(last) { trailing.insert(run.removeLast(), at: 0) }
            if run.filter(isTool).count >= 2 {
                segments.append(.tools(run))
            } else {
                segments += run.map(Segment.item)
            }
            segments += trailing.map(Segment.item)
            run = []
        }
        for item in items {
            if case .tool(let tool) = item.content, isRoutine(tool) {
                run.append(item)
            } else if !run.isEmpty, case .assistant(let text) = item.content, text.count < 240 {
                // "Now let me look at…" between steps belongs with them.
                run.append(item)
            } else {
                flush()
                segments.append(.item(item))
            }
        }
        flush()
        return segments
    }

    static func isTool(_ item: TranscriptItem) -> Bool {
        if case .tool = item.content { true } else { false }
    }
}

/// Routine steps folded into one line: "Read 4 files, ran 2 commands", or what's happening
/// now while the last one runs. Click to list them.
private struct ToolGroup: View, Equatable {
    @Environment(\.theme) private var theme
    let items: [TranscriptItem]
    let claude: ClaudeSession
    @State private var expanded = false

    nonisolated static func == (a: Self, b: Self) -> Bool { a.items == b.items && a.claude === b.claude }

    private var tools: [ToolActivity] { items.compactMap { if case .tool(let tool) = $0.content { tool } else { nil } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy(duration: 0.18)) { expanded.toggle() } } label: {
                HStack(spacing: 7) {
                    if let running {
                        ProgressView().controlSize(.mini).frame(width: 14)
                        Text(running.verb).font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text2.color)
                        Text(running.target(in: claude.root))
                            .font(.dante(size: 11.5, design: .monospaced)).foregroundStyle(theme.text3.color)
                            .lineLimit(1).truncationMode(.middle)
                        Text("· \(tools.count - 1) done").font(.dante(size: 11.5)).foregroundStyle(theme.text3.color).fixedSize()
                    } else {
                        Image(systemName: "checkmark").font(.dante(size: 10, weight: .bold)).foregroundStyle(theme.green.color).frame(width: 14)
                        Text(summary).font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text2.color).lineLimit(1)
                    }
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.dante(size: 9, weight: .semibold)).foregroundStyle(theme.text3.color)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(expanded ? "Hide the steps" : "Show each step")
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items) { item in
                        switch item.content {
                        case .tool(let tool): ToolRow(tool: tool, claude: claude)
                        case .assistant(let text):
                            Text(text).font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
                                .fixedSize(horizontal: false, vertical: true).padding(.leading, 21)
                        default: EmptyView()
                        }
                    }
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(theme.line.color).frame(width: 1) }
            }
        }
    }

    private var running: ToolActivity? { tools.last { $0.status == .running } }

    private var summary: String {
        var counts: [(String, Int)] = []
        func add(_ label: String) {
            if let index = counts.firstIndex(where: { $0.0 == label }) { counts[index].1 += 1 } else { counts.append((label, 1)) }
        }
        for tool in tools {
            switch tool.name {
            case "Read": add("file read")
            case "Bash": add("command")
            case "Grep", "Glob", "mcp__dante__search_code": add("search")
            case "WebFetch", "WebSearch": add("web lookup")
            default: add("step")
            }
        }
        let text = counts.prefix(3).map { "\($0.1) \($0.0)\($0.1 == 1 ? "" : "s")" }.joined(separator: ", ")
            .replacingOccurrences(of: "searchs", with: "searches")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Work handed to a team member or another agent: who has it, on what model, and their report.
private struct DelegationRow: View {
    @Environment(\.theme) private var theme
    let tool: ToolActivity
    let claude: ClaudeSession
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { if result != nil { withAnimation(.snappy(duration: 0.18)) { expanded.toggle() } } } label: {
                HStack(spacing: 8) {
                    Image(systemName: role?.symbol ?? "person.2")
                        .font(.dante(size: 11, weight: .medium))
                        .foregroundStyle(theme.accent.color)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(theme.accentTint.color))
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(tool.verb).font(.dante(size: 12, weight: .semibold)).foregroundStyle(theme.text.color)
                            if let model { Text(model).font(.dante(size: 10.5)).foregroundStyle(theme.text3.color) }
                            if tool.status == .running { ProgressView().controlSize(.mini) }
                        }
                        Text(tool.target(in: claude.root)).font(.dante(size: 11.5)).foregroundStyle(theme.text2.color).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if result != nil {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.dante(size: 9, weight: .semibold)).foregroundStyle(theme.text3.color)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 9).fill(theme.card.color))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(theme.line.color))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delegated: the lead handed this to another agent and checks the report")
            if expanded, let result {
                MarkdownText(text: result).padding(.leading, 30)
            }
        }
    }

    private var role: TeamRole? { tool.input["subagent_type"]?.string.flatMap(TeamRole.init(agentID:)) }

    private var model: String? {
        if let role { return Preferences.shared.teamModel(role) == .lead ? nil : Preferences.shared.teamModel(role).title }
        return tool.input["kind"]?.string.flatMap(DelegateKind.init(rawValue:)).map { _ in "local model" }
    }

    private var result: String? { tool.report.flatMap { $0.isEmpty ? nil : $0 } }
}

private struct EmptyConversation: View {
    @Environment(\.theme) private var theme
    let session: Session
    let claude: ClaudeSession

    var body: some View {
        VStack(spacing: 14) {
            if case .unavailable = claude.state {
                AgentSetupGuide(session: session, claude: claude)
            } else {
                VStack(spacing: 6) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button(suggestion) { session.askClaude(suggestion, in: claude) }
                            .buttonStyle(SuggestionButtonStyle())
                    }
                }
            }
        }
        .padding(24)
    }

    private var suggestions: [String] {
        var list = ["Explain how this project is put together"]
        if let workspace = session.workspace {
            if let document = workspace.activeDocument {
                list.append(document.kind.opensAsText ? "Write tests for \(document.name)" : "Summarise \(document.name)")
            }
        }
        return list
    }
}

/// When the agent in charge isn't on this Mac: what it is, how to install it (typed into the
/// terminal, never run), and the other agent when that one is here.
private struct AgentSetupGuide: View {
    @Environment(\.theme) private var theme
    let session: Session
    let claude: ClaudeSession

    private var engine: AgentEngine { claude.engine }
    private var remoteCodex: Bool { engine == .codex && claude.remote != nil }
    private var partnerHere: Bool {
        engine == .claude ? Session.codexPath != nil && claude.remote == nil : claude.executable != nil || claude.remote != nil
    }
    private var command: String {
        engine == .claude ? "curl -fsSL https://claude.ai/install.sh | bash" : "npm install -g @openai/codex"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                AgentIcon(engine: engine, size: 22, isWorking: false).frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(remoteCodex ? "Codex works on this Mac only" : "Set up \(engine == .claude ? "Claude Code" : "Codex")")
                        .font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color)
                    Text(remoteCodex ? "This project lives on another host, where Claude runs instead."
                         : engine == .claude ? "Claude Code is the agent that reads, writes and runs code here. You sign in with your Claude plan."
                         : "Codex is OpenAI’s coding agent. You sign in with your ChatGPT plan.")
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text2.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !remoteCodex {
                VStack(alignment: .leading, spacing: 8) {
                    step(1, "Install it. The button types the command into the terminal below; press Return there to run it.")
                    Text(command)
                        .font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text.color)
                        .textSelection(.enabled)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.card.color))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.line.color))
                    if engine == .codex {
                        Text("Needs Node.js. The ChatGPT app for Mac includes Codex too, and Dante finds it there.")
                            .font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                    }
                    step(2, engine == .claude ? "Sign in: type claude in the terminal and follow the steps in your browser."
                                              : "Sign in: type codex in the terminal and choose Sign in with ChatGPT.")
                    step(3, "Quit and reopen Dante, so it finds the new agent.")
                }
                HStack(spacing: 8) {
                    Button("Type the install command") { session.typeInTerminal(command) }
                        .buttonStyle(.borderedProminent)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                    }
                }
                .controlSize(.small)
            }
            if partnerHere {
                Divider()
                HStack(spacing: 8) {
                    Text("\(engine.partner.title) is already on this Mac.")
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text2.color)
                    Spacer(minLength: 4)
                    Button("Use \(engine.partner.title)") {
                        if engine.partner == .claude { claude.keepClaude() }
                        claude.engine = engine.partner
                        Preferences.shared.agentEngine = engine.partner
                        session.applyClaudePreferences()
                    }
                    .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: 360)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)").font(.dante(size: 11, weight: .semibold)).foregroundStyle(theme.accent.color)
                .frame(width: 14, alignment: .trailing)
            Text(text).font(.dante(size: 11.5)).foregroundStyle(theme.text2.color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SuggestionButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dante(size: 12))
            .foregroundStyle(theme.text.color)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? theme.raised.color : theme.card.color))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.line.color))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

private struct ThinkingDots: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3) { index in
                    Circle()
                        .fill(theme.accent.color)
                        .frame(width: 5, height: 5)
                        .opacity(reduceMotion ? 0.6 : 0.3 + 0.7 * max(0, sin(time * 4 - Double(index) * 0.7)))
                }
            }
        }
        .accessibilityLabel("Working")
    }
}

private struct TranscriptRow: View, Equatable {
    @Environment(\.theme) private var theme
    let item: TranscriptItem
    let claude: ClaudeSession
    /// Passed in rather than read from `claude`, so a row is only redrawn when its own
    /// item, checkpoint or the working state changes.
    let checkpoint: TurnCheckpoint?
    let isWorking: Bool

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.item == b.item && a.checkpoint == b.checkpoint && a.isWorking == b.isWorking && a.claude === b.claude
    }

    /// Under a message whose turn changed files: undo all of them at once.
    @ViewBuilder
    private var undoControl: some View {
        if let checkpoint, !checkpoint.files.isEmpty {
            let count = checkpoint.files.count
            if checkpoint.undone {
                Label("Changes undone", systemImage: "arrow.uturn.backward")
                    .font(.dante(size: 11)).foregroundStyle(theme.text3.color)
            } else {
                Button {
                    claude.undoTurn(item.id)
                } label: {
                    Label("Undo this turn (\(count) file\(count == 1 ? "" : "s"))", systemImage: "arrow.uturn.backward")
                        .font(.dante(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(isWorking ? theme.text3.color : theme.accent.color)
                .disabled(isWorking)
                .help(checkpoint.files.map { ProposedChange.relativePath(of: URL(filePath: $0), in: claude.root) }.joined(separator: "\n")
                      + (checkpoint.ranCommands ? "\nCommands Claude ran aren’t undone." : ""))
            }
        }
    }

    var body: some View {
        switch item.content {
        case .user(let text, let attachments):
            VStack(alignment: .leading, spacing: 6) {
                if !attachments.isEmpty {
                    FlowLayout(spacing: 5) {
                        ForEach(attachments, id: \.self) { name in
                            Label(name, systemImage: AttachmentChip.symbol(for: name))
                                .font(.dante(size: 11))
                                .foregroundStyle(theme.text2.color)
                                .lineLimit(1)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(theme.card.color))
                                .overlay(Capsule().strokeBorder(theme.line.color))
                        }
                    }
                }
                if !text.isEmpty {
                    Text(text)
                        .font(.dante(size: 12.5))
                        .foregroundStyle(theme.text.color)
                        .textSelection(.enabled)
                }
            }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.raised.color))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.line.color))
                .overlay(alignment: .bottomTrailing) { undoControl.offset(y: 22) }
                .padding(.bottom, checkpoint?.files.isEmpty == false ? 22 : 0)
        case .assistant(let text):
            if !text.isEmpty { MarkdownText(text: text) }
        case .tool(let tool):
            if Transcript.isDelegation(tool), !tool.isAwaitingApproval {
                DelegationRow(tool: tool, claude: claude)
            } else {
                ToolRow(tool: tool, claude: claude)
            }
        case .notice(let text, let isError):
            Label(text, systemImage: isError ? "exclamationmark.circle" : "info.circle")
                .font(.dante(size: 11.5))
                .foregroundStyle(isError ? theme.red.color : theme.text3.color)
                .textSelection(.enabled)
        }
    }
}

/// How much Claude may do without asking: ask, apply edits, or don't ask.
private struct ApprovalMenu: View {
    @Environment(\.theme) private var theme
    let session: Session

    var body: some View {
        let level = session.claude?.approvalLevel ?? Preferences.shared.approvalLevel
        Menu {
            Picker("Approvals", selection: Binding(get: { session.claude?.approvalLevel ?? Preferences.shared.approvalLevel }, set: { level in
                Preferences.shared.approvalLevel = level
                Sessions.all.forEach { $0.applyClaudePreferences() }
            })) {
                ForEach(ApprovalLevel.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(level.short, systemImage: level.symbol)
                .font(.dante(size: 11, weight: .medium))
                .foregroundStyle(level == .everything ? theme.amber.color : level == .edits ? theme.accent.color : theme.text3.color)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(level == .everything ? theme.amber.color.opacity(0.6) : theme.line2.color))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Approvals: \(level.title). Never-paths are always refused, flagged edits always ask, and each turn can be undone.")
    }
}

/// The options of a reply that ended by asking which one, as chips: tick one or more and send.
private struct ChoiceChips: View {
    @Environment(\.theme) private var theme
    let choices: ReplyChoices
    let send: (String) -> Void
    @State private var picked: [Int] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                ForEach(choices.options) { option in
                    let on = picked.contains(option.number)
                    Button {
                        if on { picked.removeAll { $0 == option.number } } else { picked.append(option.number) }
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(option.number)")
                                .font(.dante(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(on ? theme.onAccent.color : theme.text3.color)
                                .frame(width: 17, height: 17)
                                .background(Circle().fill(on ? theme.accent.color : theme.raised.color))
                            Text(option.title)
                                .font(.dante(size: 12, weight: on ? .medium : .regular))
                                .foregroundStyle(on ? theme.text.color : theme.text2.color)
                                .lineLimit(1)
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(on ? theme.accentTint.color : theme.card.color))
                        .overlay(Capsule().strokeBorder(on ? theme.accentLine.color : theme.line.color))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Click to pick; pick several if you like, then Send")
                }
            }
            if !picked.isEmpty {
                HStack(spacing: 8) {
                    Button(picked.count == 1 ? "Send" : "Send \(picked.count)") {
                        send(choices.reply(choosing: picked.sorted()))
                        picked = []
                    }
                    .buttonStyle(DanteButtonStyle(primary: true))
                    .keyboardShortcut(.return, modifiers: .command)
                    Button("Clear") { picked = [] }.buttonStyle(DanteButtonStyle())
                }
                .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.18), value: picked)
    }
}

/// Shown when Claude Code reports it isn't signed in.
private struct SignInBanner: View {
    @Environment(\.theme) private var theme
    let session: Session

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.dante(size: 15))
                .foregroundStyle(theme.amber.color)
            VStack(alignment: .leading, spacing: 8) {
                Text("Claude Code isn’t signed in")
                    .font(.dante(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.text.color)
                Text("Sign in once in the terminal below, then ask again.")
                    .font(.dante(size: 11.5))
                    .foregroundStyle(theme.text2.color)
                Button("Sign in") { session.signInToClaude() }
                    .buttonStyle(DanteButtonStyle(primary: true))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.card.color))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.line.color))
        .padding(.horizontal, 12)
    }
}

/// A message waiting for Claude to finish the current turn.
private struct QueuedRow: View {
    @Environment(\.theme) private var theme
    let message: ClaudeSession.QueuedMessage
    let cancel: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "clock").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
            VStack(alignment: .leading, spacing: 3) {
                Text("Queued · sends when Claude finishes").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                Text(message.text).font(.dante(size: 12.5)).foregroundStyle(theme.text2.color).lineLimit(3)
            }
            Spacer(minLength: 4)
            IconButton(symbol: "xmark", label: "Don’t send", size: 9.5, action: cancel)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.line.color, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }
}
