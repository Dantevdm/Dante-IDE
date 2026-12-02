import AppKit
import DanteEditor
import DanteKit
import SwiftUI

/// A Postman collection opened as a place to try its requests: the folders and requests on the
/// left, the request being edited above, its answer below. Raw JSON switches to the editor.
struct APIWorkbench: View {
    @Environment(\.theme) private var theme
    let session: Session
    @Bindable var document: EditorDocument
    @Bindable var model: APIWorkbenchModel

    var body: some View {
        VStack(spacing: 0) {
            APIHeader(session: session, document: document, model: model)
            Rectangle().fill(theme.line.color).frame(height: 1)
            if let error = model.parseError {
                VStack(spacing: 10) {
                    Image(systemName: "curlybraces").font(.dante(size: 28)).foregroundStyle(theme.text3.color)
                    Text("This collection’s JSON doesn’t read").font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color)
                    Text(error).font(.dante(size: 12, design: .monospaced)).foregroundStyle(theme.text2.color)
                    Button("Open raw JSON") { session.rawDocuments.insert(document.url) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let collection = model.collection {
                HSplitView {
                    APISidebar(model: model, collection: collection)
                        .frame(minWidth: 200, idealWidth: 260, maxWidth: 420)
                    Group {
                        if let run = model.run {
                            FolderRunView(model: model, run: run)
                        } else if let item = model.selectedItem, model.draft != nil {
                            VSplitView {
                                RequestEditor(session: session, model: model, item: item, collection: collection)
                                    .frame(minHeight: 190, idealHeight: 300)
                                ResponseView(session: session, model: model, item: item, collection: collection)
                                    .frame(minHeight: 200, idealHeight: 360)
                            }
                        } else {
                            CollectionOverview(model: model, collection: collection)
                        }
                    }
                    .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.ground.color)
        .task(id: document.text) { model.sync(with: document) }
        .onChange(of: document.isDirty) { model.sync(with: document) }
        .task(id: session.workspace?.revision) {
            guard let workspace = session.workspace else { return }
            model.loadEnvironments(root: workspace.url, files: workspace.files)
        }
        .onDisappear { model.commitNow() }
    }
}

// MARK: Header

private struct APIHeader: View {
    @Environment(\.theme) private var theme
    let session: Session
    let document: EditorDocument
    @Bindable var model: APIWorkbenchModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "paperplane.fill").font(.dante(size: 12)).foregroundStyle(theme.accent.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.collection?.name ?? document.name).font(.dante(size: 13, weight: .semibold)).foregroundStyle(theme.text.color)
                Text("\(model.collection?.requests.count ?? 0) requests · Postman collection")
                    .font(.dante(size: 10.5)).foregroundStyle(theme.text3.color)
            }
            Spacer()
            Menu {
                Picker("Environment", selection: $model.environmentID) {
                    Text("No environment").tag(String?.none)
                    ForEach(model.environments) { environment in
                        Text(environment.name).tag(Optional(environment.id))
                    }
                }
                .pickerStyle(.inline)
                if model.environments.isEmpty {
                    Text("No .postman_environment.json files in the project")
                }
            } label: {
                Label(model.environment?.name ?? "No environment", systemImage: "globe")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Values from a Postman environment file in the project. Values you type in Variables win over it.")
            Button { model.showsVariables.toggle() } label: {
                Label("Variables", systemImage: "curlybraces")
            }
            .popover(isPresented: $model.showsVariables, arrowEdge: .bottom) {
                VariablesPopover(model: model)
            }
            .help("Every {{variable}} the requests use, where its value comes from, and a place to type your own for this session")
            Button { model.runFolder(nil) } label: { Label("Run all", systemImage: "play.square.stack") }
                .help("Send every request in the collection, one after another")
            Divider().frame(height: 16)
            Button {
                model.commitNow()
                session.rawDocuments.insert(document.url)
            } label: { Label("Raw JSON", systemImage: "chevron.left.forwardslash.chevron.right") }
                .help("Edit the collection’s file as text")
        }
        .buttonStyle(.borderless)
        .font(.dante(size: 12))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(theme.panel.color)
    }
}

private struct VariablesPopover: View {
    @Environment(\.theme) private var theme
    @Bindable var model: APIWorkbenchModel
    @State private var revealed: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Variables").font(.dante(size: 13, weight: .semibold)).foregroundStyle(theme.text.color)
            Text("Typed values stay in this window and are never written to a file.")
                .font(.dante(size: 11)).foregroundStyle(theme.text3.color)
            ScrollView {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                    ForEach(model.variableRows) { row in
                        GridRow {
                            Text(row.name).font(.dante(size: 11.5, design: .monospaced)).foregroundStyle(theme.text.color)
                            valueField(row)
                            Text(row.source).font(.dante(size: 10.5))
                                .foregroundStyle(row.value == nil ? theme.amber.color : theme.text3.color)
                            if row.isSecret {
                                Button { revealed.formSymmetricDifference([row.name]) } label: {
                                    Image(systemName: revealed.contains(row.name) ? "eye.slash" : "eye")
                                }
                                .buttonStyle(.borderless)
                                .help("Show or hide this value")
                            } else {
                                Color.clear.frame(width: 1, height: 1)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 360)
            if !model.sessionValues.isEmpty {
                Button("Forget typed values") { model.sessionValues = [:] }.buttonStyle(.borderless).font(.dante(size: 11))
            }
        }
        .padding(14)
        .frame(width: 520)
    }

    @ViewBuilder private func valueField(_ row: APIWorkbenchModel.VariableRow) -> some View {
        let binding = Binding<String>(
            get: { model.sessionValues[row.name] ?? row.value ?? "" },
            set: { model.sessionValues[row.name] = $0 }
        )
        Group {
            if row.isSecret && !revealed.contains(row.name) {
                SecureField(row.value == nil ? "not set" : "", text: binding)
            } else {
                TextField(row.value == nil ? "not set" : "", text: binding)
            }
        }
        .textFieldStyle(.roundedBorder)
        .font(.dante(size: 11.5, design: .monospaced))
        .frame(width: 220)
    }
}

// MARK: Sidebar

private struct APISidebar: View {
    @Environment(\.theme) private var theme
    @Bindable var model: APIWorkbenchModel
    let collection: PostmanCollection

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease").foregroundStyle(theme.text3.color)
                TextField("Filter requests", text: $model.filter).textFieldStyle(.plain)
            }
            .font(.dante(size: 12))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(theme.card.color))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.line.color))
            .padding(10)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(rows, id: \.item.id) { row in
                        SidebarRow(model: model, item: row.item, depth: row.depth)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 10)
            }
        }
        .background(theme.panel.color)
    }

    /// The tree flattened, folded folders left closed; a filter shows matches with their folders.
    private var rows: [(item: PostmanItem, depth: Int)] {
        let query = model.filter.trimmingCharacters(in: .whitespaces).lowercased()
        var result: [(PostmanItem, Int)] = []
        func matches(_ item: PostmanItem) -> Bool {
            if item.isFolder { return item.children.contains(where: matches) }
            let request = item.request
            return item.name.lowercased().contains(query) || (request?.url.lowercased().contains(query) ?? false)
                || (request?.method.lowercased() == query)
        }
        func walk(_ items: [PostmanItem], depth: Int) {
            for item in items where query.isEmpty || matches(item) {
                result.append((item, depth))
                if item.isFolder, !query.isEmpty || !model.collapsed.contains(item.id) {
                    walk(item.children, depth: depth + 1)
                }
            }
        }
        walk(collection.items, depth: 0)
        return result
    }
}

private struct SidebarRow: View {
    @Environment(\.theme) private var theme
    @Bindable var model: APIWorkbenchModel
    let item: PostmanItem
    let depth: Int
    @State private var hovering = false

    var body: some View {
        let selected = model.selection == item.path && model.run == nil
        HStack(spacing: 6) {
            if item.isFolder {
                Image(systemName: model.collapsed.contains(item.id) ? "chevron.right" : "chevron.down")
                    .font(.dante(size: 9, weight: .semibold)).foregroundStyle(theme.text3.color).frame(width: 12)
                Image(systemName: "folder").font(.dante(size: 11)).foregroundStyle(theme.text2.color)
                Text(item.name).font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text.color).lineLimit(1)
                Spacer(minLength: 4)
                if hovering {
                    Button { model.runFolder(item) } label: { Image(systemName: "play.fill").font(.dante(size: 9.5)) }
                        .buttonStyle(.borderless)
                        .help("Send every request in \(item.name), one after another")
                }
                Text("\(item.requests.count)").font(.dante(size: 10.5)).foregroundStyle(theme.text3.color)
            } else if let request = item.request {
                MethodBadge(method: request.method).frame(width: 46, alignment: .trailing)
                Text(item.name).font(.dante(size: 12)).foregroundStyle(theme.text.color).lineLimit(1)
                Spacer(minLength: 4)
                if model.isSending(item.path) {
                    ProgressView().controlSize(.mini)
                } else if let status = model.exchange(for: item.path)?.response?.status {
                    Text("\(status)").font(.dante(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(statusColor(status, theme).color)
                }
                if model.isEdited(item.path) {
                    Circle().fill(theme.accent.color).frame(width: 6, height: 6).help("Edited since the file was saved")
                }
            }
        }
        .padding(.leading, CGFloat(depth) * 14 + 6)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? theme.accentTint.color : hovering ? theme.card.color : .clear))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            if item.isFolder {
                model.collapsed.formSymmetricDifference([item.id])
            } else {
                model.run = nil
                model.select(item.path)
            }
        }
        .contextMenu {
            if item.isFolder {
                Button("Run Folder") { model.runFolder(item) }
            } else {
                Button("Send") { model.run = nil; model.select(item.path); model.send() }
            }
        }
    }
}

struct MethodBadge: View {
    @Environment(\.theme) private var theme
    let method: String

    var body: some View {
        Text(method == "DELETE" ? "DEL" : method == "OPTIONS" ? "OPT" : method)
            .font(.dante(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(methodColor(method, theme).color)
    }
}

func methodColor(_ method: String, _ theme: Theme) -> RGBA {
    switch Postman.methodHue(method) {
    case "green": theme.green
    case "amber": theme.amber
    case "accent": theme.accent
    case "red": theme.red
    default: theme.text2
    }
}

func statusColor(_ status: Int, _ theme: Theme) -> RGBA {
    switch status {
    case 200..<300: theme.green
    case 300..<400: theme.accent
    case 400..<500: theme.amber
    default: theme.red
    }
}

// MARK: Overview

private struct CollectionOverview: View {
    @Environment(\.theme) private var theme
    let model: APIWorkbenchModel
    let collection: PostmanCollection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(collection.name).font(.dante(size: 20, weight: .semibold)).foregroundStyle(theme.text.color)
                if !collection.description.isEmpty {
                    MarkdownText(text: collection.description)
                }
                if collection.requests.isEmpty {
                    Text("This collection has no requests yet.").foregroundStyle(theme.text2.color)
                } else {
                    Text("Choose a request on the left, or Run all to send every one.").foregroundStyle(theme.text2.color)
                }
            }
            .font(.dante(size: 13))
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
}

// MARK: Request

private struct RequestEditor: View {
    @Environment(\.theme) private var theme
    let session: Session
    @Bindable var model: APIWorkbenchModel
    let item: PostmanItem
    let collection: PostmanCollection
    @State private var urlField = ""
    @FocusState private var urlFocused: Bool

    private var request: APIRequest { model.draft ?? APIRequest() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(item.name).font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color).lineLimit(1)
                    if model.isEdited(item.path) {
                        Text("Edited").font(.dante(size: 10.5)).foregroundStyle(theme.accent.color)
                        Button("Revert") { model.revert(); urlField = request.url }
                            .buttonStyle(.borderless).font(.dante(size: 11))
                            .help("Put this request back as the file has it on disk")
                    }
                    Spacer()
                    moreMenu
                }
                urlBar
                resolvedLine
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)
            tabBar
            Rectangle().fill(theme.line.color).frame(height: 1)
            ScrollView {
                tabContent
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear { urlField = request.url }
        .onChange(of: item.path) { urlField = request.url }
        .onChange(of: request.url) { if !urlFocused { urlField = request.url } }
        .onChange(of: urlField) { if urlFocused, urlField != request.url { model.edit { $0.setURL(urlField) } } }
    }

    private var urlBar: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(APIRequest.methods, id: \.self) { method in
                    Button(method) { model.edit { $0.method = method } }
                }
            } label: {
                Text(request.method).font(.dante(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(methodColor(request.method, theme).color)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.horizontal, 10)
            Rectangle().fill(theme.line.color).frame(width: 1, height: 22)
            TextField("https://… or {{baseUrl}}/path", text: $urlField)
                .textFieldStyle(.plain)
                .font(.dante(size: 12.5, design: .monospaced))
                .focused($urlFocused)
                .onSubmit { model.send() }
                .padding(.horizontal, 10)
            if model.isSending(item.path) {
                Button("Cancel") { model.cancel() }
                    .padding(.trailing, 6)
            } else {
                Button { model.send() } label: {
                    Label("Send", systemImage: "paperplane.fill").font(.dante(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Send (⌘↩)")
                .padding(.trailing, 4)
            }
        }
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(theme.card.color))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(theme.line.color))
    }

    @ViewBuilder private var resolvedLine: some View {
        if let prepared = model.preparedDraft {
            VStack(alignment: .leading, spacing: 4) {
                if prepared.urlText != request.url || !prepared.missing.isEmpty {
                    Text(prepared.urlText).font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                ForEach(prepared.missing, id: \.self) { name in
                    MissingVariableField(model: model, name: name)
                }
                ForEach(prepared.problems, id: \.self) { problem in
                    Label(problem, systemImage: "info.circle").font(.dante(size: 11)).foregroundStyle(theme.amber.color)
                }
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button("Copy as cURL") { copy(model.preparedDraft?.curl(masking: true) ?? "") }
            Button("Copy as cURL with Credentials") { copy(model.preparedDraft?.curl(masking: false) ?? "") }
            Button("Copy URL") { copy(model.preparedDraft?.urlText ?? "") }
        } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
    }

    private var tabs: [(APIWorkbenchModel.RequestTab, String, Int)] {
        var list: [(APIWorkbenchModel.RequestTab, String, Int)] = [
            (.params, "Params", request.query.count + request.pathVariables.count),
            (.headers, "Headers", request.headers.count),
            (.body, "Body", request.body.mode == .none ? 0 : 1),
            (.auth, "Auth", 0),
        ]
        if !request.description.isEmpty { list.append((.docs, "Docs", 0)) }
        if !item.scripts.isEmpty { list.append((.scripts, "Scripts", item.scripts.count)) }
        if !item.examples.isEmpty { list.append((.examples, "Examples", item.examples.count)) }
        return list
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(tabs, id: \.0) { tab, title, count in
                TabButton(title: title, count: tab == .body || tab == .auth ? nil : count, selected: shownTab == tab) { model.tab = tab }
            }
            Spacer()
        }
        .padding(.horizontal, 10)
    }

    private var shownTab: APIWorkbenchModel.RequestTab {
        tabs.contains { $0.0 == model.tab } ? model.tab : .params
    }

    @ViewBuilder private var tabContent: some View {
        switch shownTab {
        case .params:
            VStack(alignment: .leading, spacing: 14) {
                PairEditor(title: "Query", pairs: Binding(get: { request.query }, set: { list in model.edit { $0.query = list } }),
                           keyHint: "name", valueHint: "value")
                if !request.pathVariables.isEmpty {
                    PairEditor(title: "Path variables", pairs: Binding(get: { request.pathVariables }, set: { list in model.edit { $0.pathVariables = list } }),
                               keyHint: "name", valueHint: "value", fixedKeys: true)
                }
            }
        case .headers:
            PairEditor(title: "Headers", pairs: Binding(get: { request.headers }, set: { list in model.edit { $0.headers = list } }),
                       keyHint: "Header", valueHint: "value", masksSecrets: true)
        case .body:
            BodyEditor(model: model, requestBody: request.body)
        case .auth:
            AuthEditor(model: model, request: request, inherited: collection.effectiveAuth(for: item.path, request: APIRequest(auth: nil)))
        case .docs:
            MarkdownText(text: request.description)
        case .scripts:
            VStack(alignment: .leading, spacing: 10) {
                Label("Dante shows Postman’s scripts but doesn’t run them: set values under Variables instead.", systemImage: "info.circle")
                    .font(.dante(size: 11.5)).foregroundStyle(theme.text2.color)
                ForEach(Array(item.scripts.enumerated()), id: \.offset) { _, script in
                    Text(script.kind == "test" ? "Tests" : "Pre-request").font(.dante(size: 11.5, weight: .semibold)).foregroundStyle(theme.text.color)
                    CodeBlock(text: script.code, language: "javascript")
                }
            }
        case .examples:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(item.examples) { example in
                    HStack(spacing: 8) {
                        if let code = example.code {
                            Text("\(code)").font(.dante(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(statusColor(code, theme).color)
                        }
                        Text(example.name).font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text.color)
                    }
                    if !example.body.isEmpty {
                        CodeBlock(text: Self.pretty(example.body), language: "json")
                    }
                }
            }
        }
    }

    static func pretty(_ text: String) -> String {
        (try? OrderedJSON.parse(text).written(indent: "  ")) ?? text
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// A variable the request uses that has no value anywhere: type one here for this session.
private struct MissingVariableField: View {
    @Environment(\.theme) private var theme
    let model: APIWorkbenchModel
    let name: String
    @State private var value = ""

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(theme.amber.color)
            Text("{{\(name)}} has no value").foregroundStyle(theme.amber.color).lineLimit(1).fixedSize()
            TextField("type one for this session", text: $value)
                .textFieldStyle(.roundedBorder)
                .font(.dante(size: 11, design: .monospaced))
                .frame(maxWidth: 220)
                .onSubmit { set() }
            Button("Set") { set() }.buttonStyle(.borderless).disabled(value.isEmpty)
            Button("Variables…") { model.showsVariables = true }.buttonStyle(.borderless)
        }
        .font(.dante(size: 11))
    }

    private func set() {
        guard !value.isEmpty else { return }
        model.sessionValues[name] = value
    }
}

private struct TabButton: View {
    @Environment(\.theme) private var theme
    let title: String
    var count: Int?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(.dante(size: 12, weight: selected ? .semibold : .regular))
                if let count, count > 0 {
                    Text("\(count)").font(.dante(size: 10)).foregroundStyle(theme.text3.color)
                }
            }
            .foregroundStyle(selected ? theme.text.color : theme.text2.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .overlay(alignment: .bottom) {
                Rectangle().fill(selected ? theme.accent.color : .clear).frame(height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Rows of key and value with a tick to leave one out, and bulk edit as `key: value` lines.
private struct PairEditor: View {
    @Environment(\.theme) private var theme
    let title: String
    @Binding var pairs: [APIPair]
    let keyHint: String
    let valueHint: String
    var fixedKeys = false
    var masksSecrets = false
    @State private var bulk = false
    @State private var bulkText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.dante(size: 11.5, weight: .semibold)).foregroundStyle(theme.text2.color)
                Spacer()
                if !fixedKeys {
                    Button(bulk ? "Key–value edit" : "Bulk edit") {
                        if bulk { pairs = Self.pairs(from: bulkText, keeping: pairs) } else { bulkText = Self.text(of: pairs) }
                        bulk.toggle()
                    }
                    .buttonStyle(.borderless).font(.dante(size: 11))
                }
            }
            if bulk {
                TextEditor(text: $bulkText)
                    .font(.dante(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 110)
                    .background(RoundedRectangle(cornerRadius: 7).fill(theme.codeBackground.color))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.line.color))
                    .onChange(of: bulkText) { pairs = Self.pairs(from: bulkText, keeping: pairs) }
                Text("One per line, as key: value. Start a line with // to leave it out.").font(.dante(size: 10.5)).foregroundStyle(theme.text3.color)
            } else {
                VStack(spacing: 0) {
                    ForEach($pairs) { $pair in
                        PairRow(pair: $pair, keyHint: keyHint, valueHint: valueHint, fixedKey: fixedKeys,
                                masks: masksSecrets && PreparedRequest.isSensitive(header: pair.key),
                                remove: fixedKeys ? nil : { pairs.removeAll { $0.id == pair.id } })
                        Rectangle().fill(theme.line.color).frame(height: 1)
                    }
                    if !fixedKeys {
                        Button { pairs.append(APIPair("", "")) } label: {
                            Label("Add", systemImage: "plus").font(.dante(size: 11.5))
                        }
                        .buttonStyle(.borderless)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 7).fill(theme.card.color))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.line.color))
            }
        }
    }

    static func text(of pairs: [APIPair]) -> String {
        pairs.map { ($0.enabled ? "" : "//") + "\($0.key): \($0.value)" }.joined(separator: "\n")
    }

    static func pairs(from text: String, keeping old: [APIPair]) -> [APIPair] {
        text.split(separator: "\n", omittingEmptySubsequences: true).map { line in
            var line = String(line)
            let enabled = !line.hasPrefix("//")
            if !enabled { line.removeFirst(2) }
            let parts = line.split(separator: ":", maxSplits: 1)
            let key = parts.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
            var pair = old.first { $0.key == key } ?? APIPair(key, value)
            pair.value = value
            pair.enabled = enabled
            return pair
        }
    }
}

private struct PairRow: View {
    @Environment(\.theme) private var theme
    @Binding var pair: APIPair
    let keyHint: String
    let valueHint: String
    let fixedKey: Bool
    let masks: Bool
    let remove: (() -> Void)?
    @State private var reveals = false

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $pair.enabled).toggleStyle(.checkbox).labelsHidden()
                .help(pair.enabled ? "Sent" : "Left out")
            Group {
                if fixedKey {
                    Text(":" + pair.key).foregroundStyle(theme.text2.color).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(keyHint, text: $pair.key)
                }
            }
            .frame(maxWidth: .infinity)
            Rectangle().fill(theme.line.color).frame(width: 1, height: 18)
            Group {
                if masks && !reveals && !pair.value.hasPrefix("{{") {
                    SecureField(valueHint, text: $pair.value)
                } else {
                    TextField(valueHint, text: $pair.value)
                }
            }
            .frame(maxWidth: .infinity)
            if masks {
                Button { reveals.toggle() } label: { Image(systemName: reveals ? "eye.slash" : "eye") }
                    .buttonStyle(.borderless).help("Show or hide the value")
            }
            if let remove {
                Button(action: remove) { Image(systemName: "xmark").font(.dante(size: 9.5)) }
                    .buttonStyle(.borderless).foregroundStyle(theme.text3.color).help("Remove")
            }
        }
        .textFieldStyle(.plain)
        .font(.dante(size: 12, design: .monospaced))
        .foregroundStyle(pair.enabled ? theme.text.color : theme.text3.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

private struct BodyEditor: View {
    @Environment(\.theme) private var theme
    let model: APIWorkbenchModel
    let requestBody: APIBody
    private static let languages = [("json", "JSON"), ("text", "Text"), ("xml", "XML"), ("html", "HTML"), ("javascript", "JavaScript")]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Picker("", selection: Binding(get: { requestBody.mode }, set: { mode in model.edit { $0.body.mode = mode } })) {
                    ForEach(APIBody.Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                if requestBody.mode == .raw {
                    Picker("", selection: Binding(get: { requestBody.language }, set: { language in model.edit { $0.body.language = language } })) {
                        ForEach(Self.languages, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    if requestBody.language == "json" {
                        Button("Beautify") {
                            model.edit { request in
                                if let pretty = try? OrderedJSON.parse(request.body.raw).written(indent: "  ") { request.body.raw = pretty }
                            }
                        }
                        .buttonStyle(.borderless).font(.dante(size: 11.5))
                        .disabled((try? OrderedJSON.parse(requestBody.raw)) == nil)
                    }
                }
                Spacer()
            }
            switch requestBody.mode {
            case .none:
                Text("This request sends no body.").font(.dante(size: 12)).foregroundStyle(theme.text3.color)
            case .raw:
                codeField(Binding(get: { requestBody.raw }, set: { text in model.edit { $0.body.raw = text } }), minHeight: 160)
                if requestBody.language == "json", !requestBody.raw.contains("{{"), let error = Self.jsonError(requestBody.raw) {
                    Label(error, systemImage: "exclamationmark.triangle").font(.dante(size: 11)).foregroundStyle(theme.amber.color)
                }
            case .urlencoded, .formdata:
                PairEditor(title: requestBody.mode == .formdata ? "Form fields (a file field’s value is its path)" : "Fields",
                           pairs: Binding(get: { requestBody.fields }, set: { list in model.edit { $0.body.fields = list } }),
                           keyHint: "name", valueHint: "value")
            case .graphql:
                Text("Query").font(.dante(size: 11.5, weight: .semibold)).foregroundStyle(theme.text2.color)
                codeField(Binding(get: { requestBody.graphQLQuery }, set: { text in model.edit { $0.body.graphQLQuery = text } }), minHeight: 140)
                Text("Variables").font(.dante(size: 11.5, weight: .semibold)).foregroundStyle(theme.text2.color)
                codeField(Binding(get: { requestBody.graphQLVariables }, set: { text in model.edit { $0.body.graphQLVariables = text } }), minHeight: 70)
            case .file:
                Text("File bodies are kept in the collection, but Dante doesn’t send them yet.").font(.dante(size: 12)).foregroundStyle(theme.text3.color)
            }
        }
    }

    private func codeField(_ text: Binding<String>, minHeight: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.dante(size: 12, design: .monospaced))
            .foregroundStyle(theme.syntax.plain.color)
            .scrollContentBackground(.hidden)
            .autocorrectionDisabled()
            .padding(6)
            .frame(minHeight: minHeight)
            .background(RoundedRectangle(cornerRadius: 7).fill(theme.codeBackground.color))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.line.color))
    }

    static func jsonError(_ text: String) -> String? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        do { _ = try OrderedJSON.parse(text); return nil } catch { return "Not valid JSON: \(error)" }
    }
}

private struct AuthEditor: View {
    @Environment(\.theme) private var theme
    let model: APIWorkbenchModel
    let request: APIRequest
    /// What the request gets from its folders and the collection when it has none of its own.
    let inherited: (auth: APIAuth?, from: String)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Type", selection: Binding(get: { request.auth?.type ?? "inherit" }, set: { type in
                model.edit { $0.auth = type == "inherit" ? nil : APIAuth(type: type, fields: Self.defaults(for: type)) }
            })) {
                Text("Inherit").tag("inherit")
                ForEach(APIAuth.supported, id: \.self) { Text(APIAuth(type: $0).title).tag($0) }
                if let type = request.auth?.type, !APIAuth.supported.contains(type) {
                    Text(APIAuth(type: type).title).tag(type)
                }
            }
            .fixedSize()
            .font(.dante(size: 12))
            if let auth = request.auth {
                fields(auth)
            } else if let auth = inherited.auth {
                Text("Uses \(auth.title) from \(inherited.from).").font(.dante(size: 12)).foregroundStyle(theme.text2.color)
                if auth.type != "noauth" { fields(auth).disabled(true).opacity(0.7) }
            } else {
                Text("Nothing above this request signs it, so it goes without credentials.").font(.dante(size: 12)).foregroundStyle(theme.text2.color)
            }
        }
    }

    @ViewBuilder private func fields(_ auth: APIAuth) -> some View {
        switch auth.type {
        case "bearer": field("Token", "token", auth, secret: true)
        case "basic":
            field("Username", "username", auth, secret: false)
            field("Password", "password", auth, secret: true)
        case "apikey":
            field("Key", "key", auth, secret: false)
            field("Value", "value", auth, secret: true)
            Picker("Add to", selection: binding("in", auth, fallback: "header")) {
                Text("Header").tag("header")
                Text("Query").tag("query")
            }
            .pickerStyle(.segmented).fixedSize()
        case "noauth":
            Text("Sent without credentials, whatever its folders use.").font(.dante(size: 12)).foregroundStyle(theme.text2.color)
        default:
            Label("\(auth.title) is kept in the collection, but Dante can’t sign with it yet. Add the header under Headers to try the request.",
                  systemImage: "info.circle").font(.dante(size: 12)).foregroundStyle(theme.amber.color)
        }
    }

    private func field(_ title: String, _ key: String, _ auth: APIAuth, secret: Bool) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.dante(size: 12)).foregroundStyle(theme.text2.color).frame(width: 80, alignment: .leading)
            Group {
                let value = binding(key, auth, fallback: "")
                if secret && !value.wrappedValue.hasPrefix("{{") && !model.revealsSecrets {
                    SecureField(title, text: value)
                } else {
                    TextField(title, text: value)
                }
            }
            .textFieldStyle(.roundedBorder)
            .font(.dante(size: 12, design: .monospaced))
            .frame(maxWidth: 420)
            if secret {
                Button { model.revealsSecrets.toggle() } label: { Image(systemName: model.revealsSecrets ? "eye.slash" : "eye") }
                    .buttonStyle(.borderless).help("Show or hide credentials")
            }
        }
    }

    private func binding(_ key: String, _ auth: APIAuth, fallback: String) -> Binding<String> {
        Binding(get: { auth.field(key) ?? fallback }, set: { value in
            model.edit { request in
                guard var own = request.auth else { return }
                if let index = own.fields.firstIndex(where: { $0.key == key }) { own.fields[index].value = value } else { own.fields.append(APIPair(key, value)) }
                request.auth = own
            }
        })
    }

    static func defaults(for type: String) -> [APIPair] {
        switch type {
        case "bearer": [APIPair("token", "")]
        case "basic": [APIPair("username", ""), APIPair("password", "")]
        case "apikey": [APIPair("key", "X-API-Key"), APIPair("value", ""), APIPair("in", "header")]
        default: []
        }
    }
}

// MARK: Response

private struct ResponseView: View {
    @Environment(\.theme) private var theme
    let session: Session
    @Bindable var model: APIWorkbenchModel
    let item: PostmanItem
    let collection: PostmanCollection

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.line.color).frame(height: 1)
            if let exchange = model.exchange(for: item.path) {
                statusBar(exchange)
                Rectangle().fill(theme.line.color).frame(height: 1)
                content(exchange)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle").font(.dante(size: 24)).foregroundStyle(theme.text3.color)
                    Text("Send the request to see its answer here").font(.dante(size: 12.5)).foregroundStyle(theme.text2.color)
                    Text("⌘↩ sends").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.panel.color)
    }

    private func statusBar(_ exchange: APIWorkbenchModel.Exchange) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if let response = exchange.response {
                    Text("\(response.status) \(response.statusText)")
                        .font(.dante(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(statusColor(response.status, theme).color)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(statusColor(response.status, theme).color.opacity(0.12)))
                    Text(Self.duration(response.seconds)).foregroundStyle(theme.text2.color).lineLimit(1).fixedSize()
                    Text(ByteCountFormatter.string(fromByteCount: Int64(response.body.count), countStyle: .file))
                        .foregroundStyle(theme.text2.color).lineLimit(1).fixedSize()
                } else if exchange.isWaiting {
                    ProgressView().controlSize(.small)
                    Text("Waiting for an answer…").foregroundStyle(theme.text2.color).lineLimit(1)
                    Button("Cancel") { model.cancel() }.buttonStyle(.borderless)
                } else {
                    Image(systemName: "xmark.octagon").foregroundStyle(theme.red.color)
                    Text("Didn’t get an answer").foregroundStyle(theme.text.color).lineLimit(1)
                }
                Spacer(minLength: 6)
                historyMenu
                if !exchange.isWaiting {
                    Button {
                        let brief = APIBrief.explain(name: item.name, collection: collection.name, request: exchange.prepared,
                                                     response: exchange.response, error: exchange.error)
                        session.askClaude(brief)
                    } label: { Label("Ask \(session.agentName)", systemImage: "sparkle").lineLimit(1).fixedSize() }
                        .buttonStyle(.borderless)
                        .help("Hand the request (credentials masked) and the start of the answer to \(session.agentName) to explain")
                }
                if let response = exchange.response {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(response.isJSON && model.prettyBody ? response.pretty : response.text, forType: .string)
                    } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.borderless).help("Copy the body")
                }
            }
            .padding(.vertical, 6)
            if let response = exchange.response {
                HStack(spacing: 2) {
                    ForEach([APIWorkbenchModel.ResponseTab.body, .headers, .request], id: \.self) { tab in
                        TabButton(title: tab.rawValue.capitalized, count: tab == .headers ? response.headers.count : nil,
                                  selected: model.responseTab == tab) { model.responseTab = tab }
                    }
                    Spacer()
                    if response.isJSON, model.responseTab == .body {
                        Picker("", selection: $model.prettyBody) {
                            Text("Pretty").tag(true)
                            Text("Raw").tag(false)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small)
                    }
                }
                .padding(.leading, -8)
            }
        }
        .font(.dante(size: 11.5))
        .padding(.horizontal, 14)
    }

    @ViewBuilder private var historyMenu: some View {
        let list = model.history[model.key(item.path)] ?? []
        if list.count > 1 {
            Menu {
                ForEach(list.reversed()) { exchange in
                    Button {
                        model.shownExchange[model.key(item.path)] = exchange.id
                    } label: {
                        Text("\(exchange.started.formatted(date: .omitted, time: .standard)) · \(exchange.response.map { "\($0.status)" } ?? (exchange.error == nil ? "…" : "failed"))")
                    }
                }
            } label: { Label("\(list.count)", systemImage: "clock.arrow.circlepath") }
                .menuStyle(.borderlessButton).fixedSize()
                .help("Earlier answers to this request in this session")
        }
    }

    @ViewBuilder private func content(_ exchange: APIWorkbenchModel.Exchange) -> some View {
        if let error = exchange.error {
            VStack(alignment: .leading, spacing: 8) {
                Text(error).font(.dante(size: 12.5)).foregroundStyle(theme.text.color)
                Text(exchange.prepared.urlText).font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color).textSelection(.enabled)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if let response = exchange.response {
            switch model.responseTab {
            case .body:
                if response.isImage, let image = NSImage(data: response.body) {
                    ScrollView([.horizontal, .vertical]) { Image(nsImage: image).padding(14) }
                } else if response.body.isEmpty {
                    Text("No body").font(.dante(size: 12)).foregroundStyle(theme.text3.color)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ResponseText(text: response.isJSON && model.prettyBody ? response.pretty : response.text,
                                 language: response.isJSON ? .json : Self.language(of: response.contentType))
                }
            case .headers:
                ResponseText(text: response.headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n"), language: .plain)
            case .request:
                ResponseText(text: Self.sent(exchange.prepared, finalURL: response.finalURL), language: .plain)
            }
        } else {
            Color.clear
        }
    }

    static func sent(_ request: PreparedRequest, finalURL: String?) -> String {
        var lines = ["\(request.method) \(request.urlText)"]
        if let finalURL, finalURL != request.urlText { lines.append("(redirected to \(finalURL))") }
        lines += request.headers.map { "\($0.name): \(PreparedRequest.isSensitive(header: $0.name) ? "•••" : $0.value)" }
        if let body = request.body {
            lines.append("")
            lines.append(request.header("Content-Type")?.hasPrefix("multipart/") == true ? "<\(body.count) bytes of form data>" : String(decoding: body.prefix(200_000), as: UTF8.self))
        }
        return lines.joined(separator: "\n")
    }

    static func language(of contentType: String) -> Language {
        if contentType.contains("html") { return .html }
        if contentType.contains("javascript") { return .javascript }
        if contentType.contains("css") { return .css }
        if contentType.contains("yaml") { return .yaml }
        return .plain
    }

    static func duration(_ seconds: Double) -> String {
        seconds < 1 ? "\(Int((seconds * 1000).rounded())) ms" : String(format: "%.2f s", seconds)
    }
}

/// Read-only text in an NSTextView, coloured when it's not too long, with Find (⌘F).
private struct ResponseText: NSViewRepresentable {
    @Environment(\.theme) private var theme
    let text: String
    let language: Language
    static let colourLimit = 300_000
    static let shownLimit = 5_000_000

    final class Coordinator { var key = "" }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.autohidesScrollers = true
        let textView = scrollView.documentView as! NSTextView
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.textContainerInset = NSSize(width: 10, height: 10)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let key = "\(theme.id)|\(language)|\(text.count)|\(text.hashValue)"
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        var shown = text
        if text.utf8.count > Self.shownLimit {
            shown = String(text.prefix(Self.shownLimit)) + "\n\n… cut short here: Copy takes the whole body."
        }
        let font = DanteFonts.mono(size: 11.5, weight: .regular)
        let result = HighlightedCode.nsAttributed(shown, language: shown.utf8.count < Self.colourLimit ? language : .plain, theme: theme, font: font)
        textView.textStorage?.setAttributedString(result)
        textView.scroll(.zero)
    }
}

// MARK: Folder run

private struct FolderRunView: View {
    @Environment(\.theme) private var theme
    @Bindable var model: APIWorkbenchModel
    let run: APIWorkbenchModel.FolderRun

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "play.square.stack").foregroundStyle(theme.accent.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Run: \(run.folder)").font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color).lineLimit(1)
                    Text("\(run.passed) passed · \(run.failed) failed · \(run.steps.count) requests")
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text2.color).lineLimit(1)
                }
                if run.isRunning { ProgressView().controlSize(.small) }
                Spacer(minLength: 6)
                if run.isRunning {
                    Button("Stop") { model.stopRun() }
                } else {
                    Button("Run again") { model.runFolder(folderItem) }
                }
                Button("Close") { model.stopRun(); model.run = nil }
            }
            .font(.dante(size: 12))
            .padding(14)
            Rectangle().fill(theme.line.color).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(run.steps) { step in
                        stepRow(step)
                        Rectangle().fill(theme.line.color).frame(height: 1)
                    }
                }
            }
        }
    }

    private var folderItem: PostmanItem? {
        model.collection.flatMap { collection in
            collection.items.lazy.compactMap { Self.find(run.folder, in: $0) }.first
        }
    }

    private static func find(_ name: String, in item: PostmanItem) -> PostmanItem? {
        if item.isFolder, item.name == name { return item }
        return item.children.lazy.compactMap { find(name, in: $0) }.first
    }

    private func stepRow(_ step: APIWorkbenchModel.RunStep) -> some View {
        HStack(spacing: 10) {
            Group {
                if let exchange = step.exchange {
                    if exchange.isWaiting {
                        ProgressView().controlSize(.mini)
                    } else if let response = exchange.response {
                        Text("\(response.status)").font(.dante(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(statusColor(response.status, theme).color)
                    } else {
                        Image(systemName: "xmark.octagon").foregroundStyle(theme.red.color)
                    }
                } else {
                    Image(systemName: "circle.dotted").foregroundStyle(theme.text3.color)
                }
            }
            .frame(width: 40)
            MethodBadge(method: step.item.request?.method ?? "GET").frame(width: 46, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.item.name).font(.dante(size: 12.5)).foregroundStyle(theme.text.color)
                if let error = step.exchange?.error {
                    Text(error).font(.dante(size: 11)).foregroundStyle(theme.red.color)
                } else if let url = step.exchange?.prepared.urlText {
                    Text(url).font(.dante(size: 10.5, design: .monospaced)).foregroundStyle(theme.text3.color).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            if let seconds = step.exchange?.response?.seconds {
                Text(ResponseView.duration(seconds)).font(.dante(size: 11)).foregroundStyle(theme.text2.color)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            model.run = nil
            model.select(step.item.path)
        }
        .help("Open this request with its answer")
    }
}

/// Over the text editor while a collection is shown raw: the way back to the API view.
struct RawCollectionBar: View {
    @Environment(\.theme) private var theme
    let session: Session
    let document: EditorDocument

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "paperplane").foregroundStyle(theme.accent.color)
            Text("A Postman collection, shown as JSON").foregroundStyle(theme.text2.color)
            Spacer()
            Button("Open API view") { session.rawDocuments.remove(document.url) }
                .buttonStyle(.borderless)
        }
        .font(.dante(size: 11.5))
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(theme.panel.color)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line.color).frame(height: 1) }
    }
}
