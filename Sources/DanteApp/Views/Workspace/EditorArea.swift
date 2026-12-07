import AppKit
import DanteEditor
import DanteKit
import SwiftUI

/// Tabs, a path bar and the editor for the active file.
struct EditorArea: View {
    @Environment(\.theme) private var theme
    @Environment(ThemeStore.self) private var themeStore
    let session: Session
    let workspace: Workspace
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if !workspace.documents.isEmpty {
                TabBar(session: session, workspace: workspace)
            }
            if let target = session.git.diff, target.change.isConflicted {
                ConflictView(session: session, workspace: workspace, change: target.change)
            } else if let target = session.git.diff {
                DiffView(session: session, workspace: workspace, target: target)
            } else if let panes = workspace.panes, let split = workspace.split {
                HSplitView {
                    pane(panes.left, focused: !split.focusIsRight, side: .left)
                    pane(panes.right, focused: split.focusIsRight, side: .right)
                }
            } else if let document = workspace.activeDocument {
                pane(document, focused: true, side: nil)
            } else {
                EmptyEditor(hasTabs: !workspace.documents.isEmpty)
            }
        }
        .background(theme.codeBackground.color)
        // Files dropped on the tabs, an empty editor or a viewer open in tabs; the text view
        // takes its own drops (`onDropFiles`), since it would otherwise paste the paths.
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            ExplorerView.loadFileURLs(providers) { openDropped($0) }
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.accent.color, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Opens dropped files in tabs, the last one in front; folders are left alone.
    private func openDropped(_ urls: [URL]) {
        session.draggedFiles = []
        let files = urls.map(FileOperations.resolved).filter { url in
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && !isFolder.boolValue
        }
        for url in files { session.open(file: url) }
    }

    enum Side { case left, right }

    /// One editor: its path bar and the text. In a split, only the focused pane follows
    /// reveals and reports the cursor; clicking into the other one moves focus there.
    private func pane(_ document: EditorDocument, focused: Bool, side: Side?) -> some View {
        VStack(spacing: 0) {
            PathBar(document: document, root: workspace.url, isFocusedPane: side != nil && focused,
                    closeSplit: side == nil ? nil : { workspace.closeSplit() })
            if session.conflicts.contains(document.url) {
                ConflictBar(session: session, document: document)
            }
            if focused, let inline = session.inlineEdit, inline.document === document {
                InlineEditBar(session: session, model: inline)
            }
            if !document.kind.opensAsText {
                FileViewer(session: session, document: document)
                    .id(document.id)
            } else if PostmanCollection.isCollection(path: document.url.path, text: document.text) {
                if session.rawDocuments.contains(document.url) {
                    RawCollectionBar(session: session, document: document)
                    textEditor(document, focused: focused, side: side)
                } else {
                    APIWorkbench(session: session, document: document, model: session.apiWorkbench(for: document.url))
                        .id(document.id)
                }
            } else {
                textEditor(document, focused: focused, side: side)
            }
        }
        .frame(minWidth: side == nil ? nil : 240)
    }

    private func textEditor(_ document: EditorDocument, focused: Bool, side: Side?) -> some View {
        DocumentEditor(
            document: document,
            theme: theme,
            fontSize: themeStore.editorFontSize,
            diagnostics: (session.languages?.diagnostics(for: document) ?? []) + session.reviewDiagnostics(for: document),
            canJump: session.languages?.existingClient(for: document.language) != nil,
            root: workspace.git.root,
            gitRevision: session.gitRevision,
            isFocused: focused,
            onCursorChange: { if focused { session.cursor = $0 } },
            onDefinition: { session.jumpToDefinition(in: document, at: $0) },
            hover: { await session.languages?.hover(in: document, at: $0) },
            completion: session.completionSource(for: document),
            actions: session.editorActions(for: document),
            preferences: Preferences.shared,
            onFocus: { if let side { workspace.focusPane(right: side == .right) } },
            breakpoints: Set(session.breakpointLines(in: document.url).map { $0 - 1 }),
            onToggleBreakpoint: session.remoteSync != nil || DebugAdapter.for(file: document.url.path) == nil ? nil : { session.toggleBreakpoint(in: document.url, line: $0 + 1) },
            executionLine: session.executionLine(in: document),
            // Only the pane being typed in, or a split on one file would move them twice.
            onEdit: focused && !session.breakpointLines(in: document.url).isEmpty
                ? { session.shiftBreakpoints(in: document.url, text: $0, range: $1, replacement: $2) } : nil,
            onDropFiles: { openDropped($0) }
        )
        .id(document.id)
        .task(id: document.id) { session.languages?.opened(document) }
        .onChange(of: document.text) { if focused { session.languages?.changed(document) } }
        .task(id: document.text) {
            guard focused, Preferences.shared.autoSave == .afterDelay, document.isDirty else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, document.isDirty else { return }
            session.save(document, tidy: false)
        }
    }
}

private struct DocumentEditor: View {
    @Bindable var document: EditorDocument
    let theme: Theme
    let fontSize: Double
    let diagnostics: [LSPDiagnostic]
    let canJump: Bool
    let root: URL
    let gitRevision: Int
    let isFocused: Bool
    let onCursorChange: (CursorPosition) -> Void
    let onDefinition: (Int) -> Void
    let hover: (Int) async -> String?
    let completion: CompletionSource?
    let actions: EditorActions
    let preferences: Preferences
    let onFocus: () -> Void
    let breakpoints: Set<Int>
    let onToggleBreakpoint: ((Int) -> Void)?
    let executionLine: Int?
    let onEdit: ((NSString, NSRange, String) -> Void)?
    let onDropFiles: ([URL]) -> Void
    /// The file as of HEAD; nil when it isn't tracked.
    @State private var base: String?
    @State private var lineChanges: [Int: LineChange] = [:]

    var body: some View {
        CodeEditorView(
            text: $document.text,
            language: document.language,
            theme: theme,
            fontSize: fontSize,
            diagnostics: editorDiagnostics,
            lineChanges: lineChanges,
            reveal: isFocused ? $document.revealRange : .constant(nil),
            onCursorChange: onCursorChange,
            onDefinition: canJump ? onDefinition : nil,
            hover: canJump ? hover : nil,
            completion: completion,
            actions: actions,
            indentWidth: preferences.indentWidth(for: document.language),
            wrapsLines: preferences.wrapsLines,
            completesWhileTyping: preferences.completesWhileTyping,
            onFocus: onFocus,
            takesFocus: isFocused,
            breakpoints: breakpoints,
            onToggleBreakpoint: onToggleBreakpoint,
            executionLine: executionLine,
            onEdit: onEdit,
            onDropFiles: onDropFiles
        )
        .task(id: gitRevision) {
            base = await GitGutter.headText(of: document.url, in: root)
            await updateChanges()
        }
        .task(id: document.text) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await updateChanges()
        }
    }

    private func updateChanges() async {
        guard let base else { return lineChanges = [:] }
        let text = document.text
        let changes = await Task.detached(priority: .utility) { GitGutter.changes(base: base, current: text) }.value
        if !Task.isCancelled { lineChanges = changes }
    }

    private var editorDiagnostics: [EditorDiagnostic] {
        guard !diagnostics.isEmpty else { return [] }
        let lines = LineIndex(document.text as NSString)
        return diagnostics.map { diagnostic in
            let severity: EditorDiagnostic.Severity = switch diagnostic.severity {
            case .error: .error
            case .warning: .warning
            case .information, .hint: .note
            }
            return EditorDiagnostic(range: lines.range(of: diagnostic.range), severity: severity, message: diagnostic.message)
        }
    }
}

private struct TabBar: View {
    @Environment(\.theme) private var theme
    let session: Session
    let workspace: Workspace

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(workspace.documents) { document in
                    TabItem(
                        document: document,
                        isActive: document.id == workspace.activeDocumentID,
                        isInOtherPane: workspace.split?.otherDocumentID == document.id && document.id != workspace.activeDocumentID,
                        select: { workspace.activeDocumentID = document.id; session.git.diff = nil },
                        close: { session.close(document) }
                    )
                    .contextMenu { menu(for: document) }
                }
            }
        }
        .scrollIndicators(.never)
        .frame(height: 36)
        .background(theme.panel.color)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line.color).frame(height: 1) }
    }
}

private extension TabBar {
    /// Right-click on a tab: side by side (any file: code, a PDF, an image, a doc), closing
    /// tabs in bulk and its path.
    @ViewBuilder func menu(for document: EditorDocument) -> some View {
        let pane = workspace.pane(of: document.id)
        Button("Split Right") { session.git.diff = nil; workspace.show(document.id, onRight: true) }
            .disabled(pane == true)
        Button("Split Left") { session.git.diff = nil; workspace.show(document.id, onRight: false) }
            .disabled(pane == false)
        if workspace.split != nil {
            Button("Close Split") { workspace.closeSplit() }
        }
        Divider()
        Button("Close") { session.close(document) }
        Button("Close Others") { session.close(workspace.documents.filter { $0.id != document.id }) }
            .disabled(workspace.documents.count < 2)
        Button("Close Tabs to the Right") {
            guard let index = workspace.documents.firstIndex(where: { $0.id == document.id }) else { return }
            session.close(Array(workspace.documents[(index + 1)...]))
        }
        .disabled(workspace.documents.last?.id == document.id)
        Button("Close All") { session.close(workspace.documents) }
        Divider()
        Button("Copy Path") { copy(document.url.path) }
        Button("Copy Relative Path") { copy(relativePath(document)) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([document.url]) }
    }

    func relativePath(_ document: EditorDocument) -> String {
        let root = workspace.url.standardizedFileURL.path + "/"
        let path = document.url.standardizedFileURL.path
        return path.hasPrefix(root) ? String(path.dropFirst(root.count)) : path
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct TabItem: View {
    @Environment(\.theme) private var theme
    let document: EditorDocument
    let isActive: Bool
    /// Showing in the split's other pane.
    var isInOtherPane = false
    let select: () -> Void
    let close: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Text(document.name)
                .font(.dante(size: 12.5))
                .foregroundStyle(isActive ? theme.text.color : theme.text3.color)
                .lineLimit(1)
            ZStack {
                if hovering || (isActive && !document.isDirty) {
                    Button(action: close) {
                        Image(systemName: "xmark").font(.dante(size: 8.5, weight: .bold))
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.text3.color)
                    .accessibilityLabel("Close \(document.name)")
                } else if document.isDirty {
                    StatusDot(color: theme.text2.color, size: 7)
                        .accessibilityLabel("Unsaved changes")
                }
            }
            .frame(width: 16, height: 16)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 36)
        .background(isActive ? theme.codeBackground.color : .clear)
        .overlay(alignment: .top) {
            if isActive {
                Rectangle().fill(theme.accent.color).frame(height: 2)
            } else if isInOtherPane {
                Rectangle().fill(theme.accent.color.opacity(0.4)).frame(height: 2)
            }
        }
        .overlay(alignment: .trailing) { Rectangle().fill(theme.line.color).frame(width: 1) }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onMiddleClick(perform: close)
        .onHover { hovering = $0 }
        .help(document.url.path)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        // The tap gesture isn't an action VoiceOver can press.
        .accessibilityAction { select() }
        .accessibilityAction(named: "Close") { close() }
    }
}

private struct PathBar: View {
    @Environment(\.theme) private var theme
    let document: EditorDocument
    let root: URL
    /// In a split, the pane that has focus is marked.
    var isFocusedPane = false
    /// In a split, closes it.
    var closeSplit: (() -> Void)?

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(components.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Image(systemName: "chevron.right").font(.dante(size: 8, weight: .semibold))
                        .foregroundStyle(theme.text3.color)
                }
                Text(part)
                    .foregroundStyle(index == components.count - 1 ? theme.text2.color : theme.text3.color)
            }
            Spacer()
            Text(document.kind.opensAsText ? document.language.displayName : document.kind.title)
                .foregroundStyle(theme.text3.color)
            if let closeSplit {
                IconButton(symbol: "xmark", label: Shortcuts.label("Close Split", "split"), size: 9, action: closeSplit)
                    .padding(.trailing, -10)
            }
        }
        .font(.dante(size: 12))
        .padding(.horizontal, 16)
        .frame(height: 28)
        .background(theme.codeBackground.color)
        .overlay(alignment: .bottom) {
            Rectangle().fill(isFocusedPane ? theme.accent.color : theme.line.color).frame(height: isFocusedPane ? 2 : 1)
        }
    }

    private var components: [String] {
        let rootPath = root.standardizedFileURL.path
        let path = document.url.standardizedFileURL.path
        let relative = path.hasPrefix(rootPath + "/") ? String(path.dropFirst(rootPath.count + 1)) : document.name
        return relative.split(separator: "/").map(String.init)
    }
}

private struct EmptyEditor: View {
    @Environment(\.theme) private var theme
    let hasTabs: Bool

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.dante(size: 28, weight: .light))
                .foregroundStyle(theme.text3.color)
            Text("Open a file from the explorer")
                .font(.dante(size: 14))
                .foregroundStyle(theme.text2.color)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                shortcut("Open folder", "⌘O")
                shortcut("Save", "⌘S")
                shortcut("Toggle terminal", "⌃`")
                shortcut("Next theme", "⌥⌘T")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.codeBackground.color)
    }

    private func shortcut(_ label: String, _ keys: String) -> some View {
        GridRow {
            Text(label).font(.dante(size: 12.5)).foregroundStyle(theme.text3.color)
            Text(keys).font(.dante(size: 12, design: .monospaced)).foregroundStyle(theme.text2.color)
        }
    }
}

/// Shown when the open file changed on disk while it had unsaved edits.
private struct ConflictBar: View {
    @Environment(\.theme) private var theme
    let session: Session
    let document: EditorDocument

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.dante(size: 11)).foregroundStyle(theme.amber.color)
            Text("\(document.name) changed on disk. Your unsaved edits are still here.")
                .font(.dante(size: 12))
                .foregroundStyle(theme.text.color)
            Spacer()
            Button("Keep mine") { session.resolveConflict(document, reload: false) }
                .buttonStyle(DanteButtonStyle())
            Button("Reload from disk") { session.resolveConflict(document, reload: true) }
                .buttonStyle(DanteButtonStyle(primary: true))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(theme.amber.opacity(0.1).color)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line.color).frame(height: 1) }
    }
}
