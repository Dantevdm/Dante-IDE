import AppKit
import DanteKit
import SwiftUI

/// File › New Project: a wizard that asks what you're making, what it's built with, how it
/// should look (a theme, a description or your own colours, previewed live), what comes with
/// it and how far the agent should take it, then makes the folder and hands the agent a brief.
struct NewProjectSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: Session

    enum Step: Int, CaseIterable, Identifiable {
        case idea, kind, stack, look, extras, start
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .idea: "The idea"
            case .kind: "What it is"
            case .stack: "Built with"
            case .look: "The look"
            case .extras: "Extras"
            case .start: "Make it"
            }
        }
        var question: String {
            switch self {
            case .idea: "What are you making?"
            case .kind: "What kind of project is it?"
            case .stack: "What should it be built with?"
            case .look: "How should it look?"
            case .extras: "What should come with it?"
            case .start: "How far should the agent take it?"
            }
        }
        var symbol: String {
            switch self {
            case .idea: "lightbulb"
            case .kind: "square.grid.2x2"
            case .stack: "square.stack.3d.up"
            case .look: "paintpalette"
            case .extras: "plus.square.on.square"
            case .start: "sparkles"
            }
        }
    }

    @State private var project = NewProject(parent: Session.newProjectParent)
    @State private var step = Step.idea
    @State private var forward = true
    @State private var agents: [AgentEngine] = []
    @State private var engine: AgentEngine?
    @State private var creating = false
    @State private var designing = false
    @State private var failure: String?
    @FocusState private var nameFocused: Bool

    private var steps: [Step] { Step.allCases.filter { $0 != .look || project.hasLook } }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }
    private var trimmedName: String { project.name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        HStack(spacing: 0) {
            rail
            Rectangle().fill(theme.line.color).frame(width: 1)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        heading
                        content
                    }
                    .padding(.horizontal, 34).padding(.top, 30).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                }
                .scrollIndicators(.automatic)
                Rectangle().fill(theme.line.color).frame(height: 1)
                footer
            }
            .background(theme.panel.color)
        }
        .frame(width: 980, height: 680)
        .background(theme.panel.color)
        .task {
            agents = session.motionMakers
            let lead = session.claude?.engine ?? Preferences.shared.agentEngine
            engine = agents.contains(lead) ? lead : agents.first
            nameFocused = true
        }
    }

    // MARK: Frame

    private var rail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                DanteLogo(size: 30, drawn: true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("New project").font(.dante(size: 14, weight: .semibold)).foregroundStyle(theme.text.color)
                    Text(trimmedName.isEmpty ? "Not named yet" : trimmedName)
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text3.color).lineLimit(1)
                }
            }
            .padding(.bottom, 26)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(steps.enumerated()), id: \.element) { offset, item in
                    let done = offset < index
                    let current = item == step
                    Button { go(to: item) } label: {
                        HStack(spacing: 11) {
                            ZStack {
                                Circle().fill(current ? theme.accent.color : done ? theme.accentTint.color : theme.raised.color)
                                if done {
                                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.accent.color)
                                } else {
                                    Image(systemName: item.symbol).font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(current ? theme.onAccent.color : theme.text3.color)
                                }
                            }
                            .frame(width: 26, height: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title).font(.dante(size: 13, weight: current ? .semibold : .regular))
                                    .foregroundStyle(current ? theme.text.color : done ? theme.text2.color : theme.text3.color)
                                if done, let note = note(for: item) {
                                    Text(note).font(.dante(size: 11)).foregroundStyle(theme.text3.color).lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 7)
                        .background(current ? theme.raised.color : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canReach(item))
                }
            }

            Spacer()

            if project.hasLook {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow("Look so far")
                    Swatches(palette: project.look.palette, size: 18)
                }
                .transition(.opacity)
            }
        }
        .padding(20)
        .frame(width: 250)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.card.color)
        .animation(.snappy, value: step)
        .animation(.snappy, value: project.hasLook)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Step \(index + 1) of \(steps.count)").font(.dante(size: 11.5, weight: .medium)).foregroundStyle(theme.accent.color)
            Text(step.question).font(.dante(size: 26, weight: .semibold)).tracking(-0.5).foregroundStyle(theme.text.color)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .font(.dante(size: 11.5)).foregroundStyle(theme.red.color).lineLimit(2)
            } else {
                Text(footnote).font(.dante(size: 11.5)).foregroundStyle(theme.text3.color).lineLimit(2)
            }
            Spacer()
            Button("Cancel") { dismiss() }.buttonStyle(DanteButtonStyle()).keyboardShortcut(.cancelAction)
            if index > 0 {
                Button("Back") { go(to: steps[index - 1]) }.buttonStyle(DanteButtonStyle())
            }
            if step == .start {
                Button(action: create) {
                    if creating { ProgressView().controlSize(.small) } else { Label("Create \(trimmedName)", systemImage: "sparkles") }
                }
                .buttonStyle(DanteButtonStyle(primary: true))
                .keyboardShortcut(.defaultAction)
                .disabled(creating || trimmedName.isEmpty)
            } else {
                Button("Next") { go(to: steps[index + 1]) }
                    .buttonStyle(DanteButtonStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
    }

    private var footnote: String {
        switch step {
        case .idea: "A sentence or two is plenty. It becomes docs/brief.md, which the agent reads first."
        case .kind: "This decides which questions come next."
        case .stack: "Not sure? Pick “Agent decides” and it explains its choice."
        case .look: project.look.palette.warnings.first.map { "Careful: \($0.lowercased())." } ?? "Saved as design tokens the app is built on, and as .dante/brand.yaml for decks and videos."
        case .extras: "Untick anything you don't want. The agent sets up the rest the way the brief says."
        case .start: project.start == .folderOnly ? "Dante makes the folder and opens it. Ask an agent whenever you're ready." : "Each step the agent takes asks first, as usual. Packages install in the folder, never globally without asking."
        }
    }

    private func note(for step: Step) -> String? {
        switch step {
        case .idea: trimmedName.isEmpty ? nil : trimmedName
        case .kind: project.kind.title
        case .stack: project.kind == .blank ? nil : project.stackSummary
        case .look: project.look.source == .preset ? NewProject.presets.first { $0.id == project.look.presetID }?.title : project.look.source.title
        case .extras: project.chosenExtras.isEmpty ? "None" : "\(project.chosenExtras.count) chosen"
        case .start: nil
        }
    }

    private func canReach(_ target: Step) -> Bool { target == .idea || !trimmedName.isEmpty }

    private func go(to target: Step) {
        guard canReach(target), target != step else { return }
        failure = nil
        forward = (steps.firstIndex(of: target) ?? 0) > index
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) { step = target }
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .idea: ideaStep
        case .kind: kindStep
        case .stack: stackStep
        case .look: lookStep
        case .extras: extrasStep
        case .start: startStep
        }
    }

    private static let examples: [(name: String, idea: String, kind: NewProject.Kind)] = [
        ("Recipe Box", "A place to save the family's recipes, search them by ingredient and share one with a link.", .fullStack),
        ("Habit Garden", "A habit tracker where each streak grows a plant. Daily check-ins, a weekly view and gentle reminders.", .webApp),
        ("Orders API", "A service for a small shop: products, carts and orders, with webhooks when an order is paid.", .api),
        ("photo-sort", "A command that renames and files photos into folders by the date they were taken.", .cli),
        ("Focus Timer", "A menu bar timer for focused work: 25-minute sessions, breaks and a daily total.", .appleApp),
    ]

    private var ideaStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Field(title: "Name") {
                TextField("Recipe Box", text: $project.name)
                    .textFieldStyle(.plain)
                    .font(.dante(size: 20, weight: .medium))
                    .focused($nameFocused)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(theme.card.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(nameFocused ? theme.accentLine.color : theme.line.color))
            }
            Field(title: "What does it do?", detail: "The problem it solves and the main things you can do with it.") {
                TextEditor(text: $project.idea)
                    .font(.dante(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 110)
                    .background(theme.card.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.line.color))
                    .overlay(alignment: .bottomTrailing) { DictationButton(text: $project.idea).padding(8) }
            }
            Field(title: "Who is it for?", detail: "Optional.") {
                TextField("Me and my family", text: $project.audience)
                    .textFieldStyle(.roundedBorder)
                    .font(.dante(size: 13))
            }
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow("Or start from an example")
                FlowRow(spacing: 8) {
                    ForEach(Self.examples, id: \.name) { example in
                        Button {
                            withAnimation(.snappy) {
                                project.name = example.name
                                project.idea = example.idea
                                choose(example.kind)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: example.kind.symbol).font(.system(size: 11))
                                Text(example.name).font(.dante(size: 12, weight: .medium))
                            }
                            .foregroundStyle(project.name == example.name ? theme.accent.color : theme.text2.color)
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(project.name == example.name ? theme.accentTint.color : theme.raised.color, in: RoundedRectangle(cornerRadius: 100))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(example.idea)
                    }
                }
            }
        }
    }

    private var kindStep: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(NewProject.Kind.allCases) { kind in
                ChoiceTile(symbol: kind.symbol, title: kind.title, detail: kind.blurb, selected: project.kind == kind, large: true) {
                    withAnimation(.snappy) { choose(kind) }
                }
            }
        }
    }

    private var stackStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            if project.kind == .blank {
                EmptyStackNote()
            }
            if project.kind.hasFrontend {
                Choices(title: "Front end", items: NewProject.Frontend.allCases, selection: $project.frontend, recommended: .react,
                        label: { $0.title }, detail: { $0.blurb })
            }
            if project.kind.hasBackend {
                Choices(title: project.kind == .api ? "Language and framework" : "API", items: NewProject.Backend.allCases, selection: $project.backend, recommended: .node,
                        label: { $0.title }, detail: { $0.blurb })
                Choices(title: "Database", items: NewProject.Database.allCases, selection: Binding(get: { project.database }, set: { database in
                    project.database = database
                    if database == .postgres || database == .mysql { project.extras.insert(.compose) }
                }), recommended: .postgres, label: { $0.title }, detail: { $0.blurb })
            }
            if project.kind == .appleApp {
                Choices(title: "For", items: NewProject.Platform.allCases, selection: $project.platform, recommended: .mac,
                        label: { $0.title }, detail: { _ in nil })
            }
            if project.kind.picksLanguage {
                Choices(title: "Language", items: NewProject.Language.allCases, selection: $project.language,
                        recommended: project.kind == .scripts ? .python : project.kind == .cli ? .go : .typescript,
                        label: { $0.title }, detail: { _ in nil })
            }
        }
    }

    private var lookStep: some View {
        HStack(alignment: .top, spacing: 26) {
            VStack(alignment: .leading, spacing: 16) {
                Picker("", selection: $project.look.source) {
                    ForEach(NewProject.LookSource.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                switch project.look.source {
                case .preset: presetGallery
                case .described: describeLook
                case .custom: customLook
                }

                Toggle(isOn: $project.look.darkToo) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("A dark version too").font(.dante(size: 12.5, weight: .medium)).foregroundStyle(theme.text.color)
                        Text("Follows the system's appearance").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(project.look.palette.isDark)
            }
            .frame(width: 330)

            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("Preview")
                LookPreview(name: trimmedName.isEmpty ? "Your app" : trimmedName, look: project.look, palette: project.look.palette)
                if project.look.darkToo, !project.look.palette.isDark {
                    LookPreview(name: trimmedName.isEmpty ? "Your app" : trimmedName, look: project.look, palette: NewProject.darkened(project.look.palette), compact: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.snappy, value: project.look)
        }
    }

    private var presetGallery: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(NewProject.presets) { preset in
                let selected = project.look.presetID == preset.id
                Button {
                    withAnimation(.snappy) { project.look.use(preset) }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        ZStack(alignment: .bottomLeading) {
                            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: preset.palette.background))
                            VStack(alignment: .leading, spacing: 4) {
                                RoundedRectangle(cornerRadius: 2).fill(Color(hex: preset.palette.text)).frame(width: 46, height: 5)
                                RoundedRectangle(cornerRadius: 2).fill(Color(hex: preset.palette.muted).opacity(0.6)).frame(width: 64, height: 3)
                                HStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: CGFloat(preset.radius) / 3).fill(Color(hex: preset.palette.accent)).frame(width: 26, height: 10)
                                    Circle().fill(Color(hex: preset.palette.accent2)).frame(width: 10, height: 10)
                                }
                            }
                            .padding(8)
                        }
                        .frame(height: 58)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(preset.title).font(.dante(size: 12.5, weight: .semibold)).foregroundStyle(theme.text.color)
                            Text(preset.mood).font(.dante(size: 10.5)).foregroundStyle(theme.text3.color).lineLimit(1)
                        }
                    }
                    .padding(7)
                    .background(selected ? theme.accentTint.color : theme.card.color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? theme.accent.color : theme.line.color, lineWidth: selected ? 1.5 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var describeLook: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Say how it should feel: colours, mood, things it should remind people of.")
                .font(.dante(size: 12)).foregroundStyle(theme.text2.color)
            TextEditor(text: $project.look.description)
                .font(.dante(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 96)
                .background(theme.card.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.line.color))
                .overlay(alignment: .topLeading) {
                    if project.look.description.isEmpty {
                        Text("Warm and cosy, like a kitchen in the morning. Cream, terracotta and olive.")
                            .font(.dante(size: 13)).foregroundStyle(theme.text3.color).padding(13).allowsHitTesting(false)
                    }
                }
                .onChange(of: project.look.description) { _, text in
                    // A first guess straight away; asking an agent refines it.
                    guard !designing else { return }
                    let guess = NewProject.guess(from: text)
                    withAnimation(.snappy) {
                        project.look.palette = guess.palette
                        project.look.display = NewProject.Font(rawValue: guess.display) ?? .geist
                        project.look.body = NewProject.Font(rawValue: guess.body) ?? .geist
                        project.look.radius = guess.radius
                    }
                }
            HStack(spacing: 10) {
                Button(action: design) {
                    if designing { ProgressView().controlSize(.small) } else { ClaudeLabel("Design it for me") }
                }
                .buttonStyle(DanteButtonStyle())
                .disabled(designing || project.look.description.trimmingCharacters(in: .whitespacesAndNewlines).count < 4)
                .help("Sends your description (not your code) to a local model, or to Claude when there isn't one, for a palette and fonts.")
                Text("Then fine-tune in Choose colours.").font(.dante(size: 11)).foregroundStyle(theme.text3.color)
            }
        }
    }

    private var customLook: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                colorRow("Background", \.background)
                colorRow("Cards", \.surface)
                colorRow("Text", \.text)
                colorRow("Muted text", \.muted)
                colorRow("Accent", \.accent)
                colorRow("Second accent", \.accent2, last: true)
            }
            .background(theme.card.color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.line.color))

            HStack(spacing: 10) {
                fontPicker("Headings", $project.look.display)
                fontPicker("Text", $project.look.body)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Corners").font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text2.color)
                    Spacer()
                    Text(project.look.radius == 0 ? "Square" : project.look.radius < 8 ? "Soft" : project.look.radius < 13 ? "Round" : "Very round")
                        .font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
                }
                Slider(value: Binding(get: { Double(project.look.radius) }, set: { project.look.radius = Int($0.rounded()) }), in: 0...16, step: 1)
                    .controlSize(.small)
            }
        }
    }

    private func colorRow(_ title: String, _ key: WritableKeyPath<NewProject.Palette, String>, last: Bool = false) -> some View {
        HStack {
            Text(title).font(.dante(size: 12.5)).foregroundStyle(theme.text.color)
            Spacer()
            Text(project.look.palette[keyPath: key]).font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color)
            ColorPicker("", selection: Binding(
                get: { Color(hex: project.look.palette[keyPath: key]) },
                set: { color in
                    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                    project.look.source = .custom
                    project.look.palette[keyPath: key] = NewProject.hex(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                }), supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(theme.line.color).frame(height: 1).padding(.leading, 12) } }
    }

    private func fontPicker(_ title: String, _ font: Binding<NewProject.Font>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.dante(size: 12, weight: .medium)).foregroundStyle(theme.text2.color)
            Picker("", selection: font) {
                ForEach(NewProject.Font.allCases) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
        }
    }

    private var extrasStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(project.offeredExtras) { extra in
                    let on = project.extras.contains(extra)
                    ChoiceTile(symbol: extra.symbol, title: extra.title, detail: extra.blurb, selected: on, checkbox: true) {
                        withAnimation(.snappy) { if on { project.extras.remove(extra) } else { project.extras.insert(extra) } }
                    }
                }
            }
            Field(title: "Where", detail: "The project gets a folder of its own here.") {
                HStack(spacing: 10) {
                    Image(systemName: "folder.fill").foregroundStyle(theme.accent.color)
                    Text(abbreviated(project.parent.path)).font(.dante(size: 12.5, design: .monospaced)).foregroundStyle(theme.text2.color)
                    + Text("/" + project.folder.lastPathComponent).font(.dante(size: 12.5, weight: .semibold, design: .monospaced)).foregroundStyle(theme.text.color)
                    Spacer()
                    Button("Choose…", action: chooseParent).buttonStyle(DanteButtonStyle())
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(theme.card.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.line.color))
            }
        }
    }

    private var startStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            summary
            if project.kind == .blank {
                Text("An empty folder needs no agent: Dante writes the brief and opens it.")
                    .font(.dante(size: 12.5)).foregroundStyle(theme.text2.color)
            } else {
                VStack(spacing: 10) {
                    ForEach(NewProject.Start.allCases) { start in
                        ChoiceTile(symbol: start == .firstVersion ? "wand.and.stars" : start == .skeleton ? "square.dashed" : "folder",
                                   title: start.title, detail: start.blurb, selected: project.start == start) {
                            withAnimation(.snappy) { project.start = start }
                        }
                    }
                }
                if project.start != .folderOnly {
                    if agents.count > 1 {
                        HStack(spacing: 12) {
                            Text("Built by").font(.dante(size: 12.5, weight: .medium)).foregroundStyle(theme.text2.color)
                            Picker("", selection: Binding(get: { engine ?? .claude }, set: { engine = $0 })) {
                                ForEach(agents) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 200)
                        }
                    } else if agents.isEmpty {
                        Label("Neither Claude Code nor Codex is on this Mac, so Dante will make the folder and the brief; the agent panel shows how to install one.", systemImage: "info.circle")
                            .font(.dante(size: 12)).foregroundStyle(theme.amber.color)
                    }
                }
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(trimmedName).font(.dante(size: 17, weight: .semibold)).foregroundStyle(theme.text.color)
                Spacer()
                Text(abbreviated(project.folder.path)).font(.dante(size: 11, design: .monospaced)).foregroundStyle(theme.text3.color).lineLimit(1).truncationMode(.head)
            }
            if !project.idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(project.idea.trimmingCharacters(in: .whitespacesAndNewlines)).font(.dante(size: 12.5)).foregroundStyle(theme.text2.color).lineLimit(3)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
                summaryRow("Kind", project.kind.title)
                if project.kind != .blank { summaryRow("Stack", project.stackSummary) }
                if project.hasLook {
                    GridRow {
                        Text("Look").font(.dante(size: 12)).foregroundStyle(theme.text3.color)
                        HStack(spacing: 8) {
                            Swatches(palette: project.look.palette, size: 14)
                            Text("\(project.look.display.rawValue) · \(project.look.radius) px corners").font(.dante(size: 12)).foregroundStyle(theme.text2.color)
                        }
                    }
                }
                summaryRow("With", project.chosenExtras.isEmpty ? "Nothing extra" : project.chosenExtras.map(\.title).joined(separator: ", "))
            }
        }
        .padding(16)
        .background(theme.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.line.color))
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).font(.dante(size: 12)).foregroundStyle(theme.text3.color)
            Text(value).font(.dante(size: 12)).foregroundStyle(theme.text2.color).lineLimit(2)
        }
    }

    // MARK: Actions

    /// A kind, with the extras that go with it: Compose for a database in Docker.
    private func choose(_ kind: NewProject.Kind) {
        project.kind = kind
        if !kind.hasBackend { project.extras.remove(.compose) }
        if kind.hasBackend, project.database == .postgres || project.database == .mysql { project.extras.insert(.compose) }
        if kind == .appleApp { project.language = .swift }
    }

    private func chooseParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = project.parent
        panel.prompt = "Choose"
        panel.message = "Where should the project's folder go?"
        if panel.runModal() == .OK, let url = panel.url { project.parent = url }
    }

    private func design() {
        let description = project.look.description
        designing = true
        Task {
            let designed = await session.paletteFromDescription(description, name: trimmedName)
            designing = false
            guard let designed else {
                failure = "No model answered with a palette. The guess from your words is still there to tweak."
                return
            }
            failure = nil
            withAnimation(.snappy) {
                project.look.palette = designed.palette
                if let display = designed.display { project.look.display = display }
                if let body = designed.body { project.look.body = body }
                if let radius = designed.radius { project.look.radius = radius }
            }
        }
    }

    private func create() {
        creating = true
        failure = nil
        var project = project
        project.name = trimmedName
        let engine = project.start == .folderOnly ? nil : engine
        Task {
            do {
                try await session.createProject(project, engine: engine)
                dismiss()
            } catch {
                failure = error.localizedDescription
            }
            creating = false
        }
    }

    private func abbreviated(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }
}

// MARK: Pieces

private struct Field<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    var detail: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.dante(size: 12.5, weight: .semibold)).foregroundStyle(theme.text.color)
                if let detail { Text(detail).font(.dante(size: 11.5)).foregroundStyle(theme.text3.color) }
            }
            content
        }
    }
}

/// A tile to pick: an icon, a title, a line, and a tick or ring when chosen.
private struct ChoiceTile: View {
    @Environment(\.theme) private var theme
    let symbol: String
    let title: String
    let detail: String?
    let selected: Bool
    var large = false
    var checkbox = false
    var badge: String?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: large ? .top : .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected ? theme.accent.color : theme.raised.color)
                    Image(systemName: symbol).font(.system(size: large ? 15 : 13, weight: .medium))
                        .foregroundStyle(selected ? theme.onAccent.color : theme.text2.color)
                }
                .frame(width: large ? 36 : 30, height: large ? 36 : 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.dante(size: large ? 14 : 13, weight: .semibold)).foregroundStyle(theme.text.color)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    if let detail {
                        Text(detail).font(.dante(size: 11.5)).foregroundStyle(theme.text3.color)
                            .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: checkbox ? (selected ? "checkmark.square.fill" : "square") : (selected ? "checkmark.circle.fill" : "circle"))
                    .font(.system(size: 15))
                    .foregroundStyle(selected ? theme.accent.color : theme.line2.color)
            }
            .padding(large ? 14 : 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(selected ? theme.accentTint.color : theme.card.color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(selected ? theme.accent.color : hovering ? theme.line2.color : theme.line.color, lineWidth: selected ? 1.5 : 1))
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge).font(.dante(size: 9.5, weight: .semibold)).foregroundStyle(theme.green.color)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(theme.greenTint.color, in: RoundedRectangle(cornerRadius: 100))
                        .overlay(RoundedRectangle(cornerRadius: 100).strokeBorder(theme.green.color.opacity(0.3)))
                        .offset(x: -10, y: -8)
                }
            }
            .scaleEffect(hovering && !selected ? 1.01 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.snappy(duration: 0.18), value: hovering)
    }
}

/// One question's tiles, three to a row.
private struct Choices<Item: Hashable & Identifiable>: View {
    @Environment(\.theme) private var theme
    let title: String
    let items: [Item]
    @Binding var selection: Item
    let recommended: Item
    let label: (Item) -> String
    let detail: (Item) -> String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(title)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(items) { item in
                    let picks = label(item) == "Agent decides"
                    ChoiceTile(symbol: picks ? "sparkles" : symbol(for: label(item)), title: label(item), detail: detail(item),
                               selected: selection == item, badge: item == recommended ? "Suggested" : nil) {
                        withAnimation(.snappy) { selection = item }
                    }
                }
            }
        }
    }

    private func symbol(for title: String) -> String {
        switch title {
        case "Postgres", "MySQL": "cylinder.split.1x2"
        case "SQLite": "doc.badge.gearshape"
        case "No database": "minus.circle"
        case "Mac": "desktopcomputer"
        case "iPhone and iPad": "ipad.and.iphone"
        case "Both": "laptopcomputer.and.iphone"
        case "Plain HTML": "chevron.left.forwardslash.chevron.right"
        case "Python FastAPI", "Python": "bolt.horizontal"
        case "Go": "hare"
        case "Rust": "gearshape.2"
        case "Swift": "swift"
        default: "curlybraces"
        }
    }
}

private struct EmptyStackNote: View {
    @Environment(\.theme) private var theme
    var body: some View {
        Label("An empty folder has no stack to choose. Skip ahead, or go back and pick a kind.", systemImage: "folder")
            .font(.dante(size: 12.5)).foregroundStyle(theme.text2.color)
    }
}

private struct Swatches: View {
    let palette: NewProject.Palette
    let size: CGFloat

    var body: some View {
        HStack(spacing: -size * 0.25) {
            ForEach(palette.all, id: \.0) { _, hex in
                Circle().fill(Color(hex: hex))
                    .overlay(Circle().strokeBorder(.black.opacity(0.12)))
                    .frame(width: size, height: size)
            }
        }
    }
}

/// A made-up screen of the app in the chosen look: navigation, a headline, buttons, a card
/// with a list and a field, so a palette is judged in use rather than as dots.
private struct LookPreview: View {
    let name: String
    let look: NewProject.Look
    let palette: NewProject.Palette
    var compact = false

    private func color(_ hex: String) -> Color { Color(hex: hex) }
    private var radius: CGFloat { CGFloat(look.radius) }

    private func font(_ choice: NewProject.Font, size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if choice == .geist { return .dante(size: size, weight: weight) }
        if choice.isMono { return .dante(size: size, weight: weight, design: .monospaced) }
        if NSFont(name: choice.rawValue, size: size) != nil { return .custom(choice.rawValue, size: size).weight(weight) }
        return .dante(size: size, weight: weight, design: choice.isSerif ? .serif : .default)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: min(radius, 6)).fill(color(palette.accent)).frame(width: 16, height: 16)
                Text(name).font(font(look.display, size: 12.5, weight: .semibold)).foregroundStyle(color(palette.text)).lineLimit(1)
                Spacer()
                if !compact {
                    ForEach(["Home", "Explore", "Saved"], id: \.self) { item in
                        Text(item).font(font(look.body, size: 11)).foregroundStyle(color(item == "Home" ? palette.text : palette.muted))
                    }
                }
                Circle().fill(color(palette.accent2)).frame(width: 18, height: 18)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(color(palette.surface))
            .overlay(alignment: .bottom) { Rectangle().fill(color(palette.line)).frame(height: 1) }

            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                Text(compact ? "At night" : "Good morning")
                    .font(font(look.display, size: compact ? 17 : 24, weight: .bold)).foregroundStyle(color(palette.text))
                if !compact {
                    Text("Everything you saved this week, in one place.")
                        .font(font(look.body, size: 12)).foregroundStyle(color(palette.muted))
                }
                HStack(spacing: 8) {
                    Text("Get started").font(font(look.body, size: 11.5, weight: .semibold)).foregroundStyle(color(palette.onAccent))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(color(palette.accent), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                    Text("Learn more").font(font(look.body, size: 11.5, weight: .medium)).foregroundStyle(color(palette.text))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(color(palette.line), lineWidth: 1.5))
                }
                if !compact {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(["Lemon tart", "Sunday roast", "Green curry"].enumerated()), id: \.offset) { offset, item in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: min(radius, 8), style: .continuous)
                                    .fill(color(offset == 1 ? palette.accent2 : palette.accent).opacity(0.18))
                                    .frame(width: 26, height: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item).font(font(look.body, size: 11.5, weight: .medium)).foregroundStyle(color(palette.text))
                                    Text("\(20 + offset * 15) min").font(font(look.body, size: 10)).foregroundStyle(color(palette.muted))
                                }
                                Spacer()
                                if offset == 0 {
                                    Text("New").font(font(look.body, size: 9.5, weight: .semibold)).foregroundStyle(color(palette.accent2))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(color(palette.accent2).opacity(0.14), in: RoundedRectangle(cornerRadius: 100))
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .overlay(alignment: .bottom) { if offset < 2 { Rectangle().fill(color(palette.line)).frame(height: 1) } }
                        }
                    }
                    .background(color(palette.surface), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(color(palette.line)))

                    HStack {
                        Image(systemName: "magnifyingglass").font(.system(size: 10.5)).foregroundStyle(color(palette.muted))
                        Text("Search recipes").font(font(look.body, size: 11)).foregroundStyle(color(palette.muted))
                        Spacer()
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(color(palette.surface), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(color(palette.line)))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(color(palette.background))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.black.opacity(0.1)))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 8)
    }
}

/// Lays chips out in rows, wrapping when the row is full.
private struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

private extension Color {
    /// A colour of the project being made (not Dante's own theme).
    init(hex: String) {
        let c = NewProject.components(hex)
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue)
    }
}
