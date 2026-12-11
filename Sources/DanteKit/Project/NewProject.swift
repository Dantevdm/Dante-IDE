import Foundation

/// The New Project wizard's answers, and what they turn into: the folder's first files
/// (a brief, the look in `.dante/brand.yaml`, README, .gitignore, agent notes) and the
/// message that asks the agent in charge to build it. Pure: the app writes and sends.
public struct NewProject: Equatable, Sendable {
    // MARK: Questions

    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case webApp, fullStack, api, cli, appleApp, library, scripts, blank

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .webApp: "Web app"
            case .fullStack: "Full-stack app"
            case .api: "API or service"
            case .cli: "Command-line tool"
            case .appleApp: "Mac or iPhone app"
            case .library: "Library or package"
            case .scripts: "Data and scripts"
            case .blank: "Empty folder"
            }
        }
        public var blurb: String {
            switch self {
            case .webApp: "A front end in the browser, talking to someone else's API or none"
            case .fullStack: "A front end, its own API and a database"
            case .api: "A back end other programs call, with a database if it needs one"
            case .cli: "Something you run in the terminal"
            case .appleApp: "SwiftUI, for the Mac, iPhone or iPad"
            case .library: "Code other projects import"
            case .scripts: "Notebooks, jobs and pipelines over data"
            case .blank: "Just the folder and the brief; you'll take it from there"
            }
        }
        public var symbol: String {
            switch self {
            case .webApp: "macwindow"
            case .fullStack: "square.stack.3d.up"
            case .api: "point.3.connected.trianglepath.dotted"
            case .cli: "terminal"
            case .appleApp: "apple.logo"
            case .library: "shippingbox"
            case .scripts: "chart.xyaxis.line"
            case .blank: "folder"
            }
        }
        public var hasFrontend: Bool { self == .webApp || self == .fullStack }
        public var hasBackend: Bool { self == .fullStack || self == .api }
        /// Kinds whose stack is a single language rather than front and back ends.
        public var picksLanguage: Bool { self == .cli || self == .library || self == .scripts }
    }

    public enum Frontend: String, CaseIterable, Identifiable, Sendable {
        case react, next, svelte, vue, astro, html, agentPicks
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .react: "React + Vite"
            case .next: "Next.js"
            case .svelte: "SvelteKit"
            case .vue: "Vue"
            case .astro: "Astro"
            case .html: "Plain HTML"
            case .agentPicks: "Agent decides"
            }
        }
        public var blurb: String {
            switch self {
            case .react: "TypeScript, fast to start, the safe choice"
            case .next: "React with routing and server rendering"
            case .svelte: "Little code, very fast pages"
            case .vue: "Approachable, single-file components"
            case .astro: "Content sites with islands of interactivity"
            case .html: "HTML, CSS and a little JavaScript, no build"
            case .agentPicks: "Picks what suits the brief"
            }
        }
    }

    public enum Backend: String, CaseIterable, Identifiable, Sendable {
        case node, fastapi, go, ktor, spring, dotnet, agentPicks
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .node: "Node (TypeScript)"
            case .fastapi: "Python FastAPI"
            case .go: "Go"
            case .ktor: "Kotlin Ktor"
            case .spring: "Spring Boot"
            case .dotnet: ".NET"
            case .agentPicks: "Agent decides"
            }
        }
        public var blurb: String {
            switch self {
            case .node: "Hono or Fastify, one language front to back"
            case .fastapi: "Typed Python with automatic docs"
            case .go: "One small binary, quick and plain"
            case .ktor: "Kotlin coroutines, light and modern"
            case .spring: "Java, batteries included"
            case .dotnet: "C# minimal APIs"
            case .agentPicks: "Picks what suits the brief"
            }
        }
    }

    public enum Database: String, CaseIterable, Identifiable, Sendable {
        case postgres, sqlite, mysql, none
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .postgres: "Postgres"
            case .sqlite: "SQLite"
            case .mysql: "MySQL"
            case .none: "No database"
            }
        }
        public var blurb: String {
            switch self {
            case .postgres: "In Docker Compose, with migrations"
            case .sqlite: "A file beside the app, nothing to run"
            case .mysql: "In Docker Compose, with migrations"
            case .none: "Add one later if it needs it"
            }
        }
    }

    public enum Language: String, CaseIterable, Identifiable, Sendable {
        case typescript, python, go, rust, swift, kotlin, agentPicks
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .typescript: "TypeScript"
            case .python: "Python"
            case .go: "Go"
            case .rust: "Rust"
            case .swift: "Swift"
            case .kotlin: "Kotlin"
            case .agentPicks: "Agent decides"
            }
        }
    }

    public enum Platform: String, CaseIterable, Identifiable, Sendable {
        case mac, iphone, both
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .mac: "Mac"
            case .iphone: "iPhone and iPad"
            case .both: "Both"
            }
        }
    }

    public enum Extra: String, CaseIterable, Identifiable, Sendable {
        case git, compose, tests, ci, readme, agentNotes, license
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .git: "Git repository"
            case .compose: "Docker Compose"
            case .tests: "Tests from the start"
            case .ci: "GitHub Actions"
            case .readme: "README"
            case .agentNotes: "Notes for agents"
            case .license: "MIT licence"
            }
        }
        public var blurb: String {
            switch self {
            case .git: "git init, with a .gitignore for the stack"
            case .compose: "The database and services, one command to start"
            case .tests: "A test runner and a first test that passes"
            case .ci: "Build and test on every push"
            case .readme: "What it is and how to run it"
            case .agentNotes: "CLAUDE.md and AGENTS.md: commands and conventions"
            case .license: "Open source, permissive"
            }
        }
        public var symbol: String {
            switch self {
            case .git: "arrow.triangle.branch"
            case .compose: "shippingbox.and.arrow.backward"
            case .tests: "checkmark.seal"
            case .ci: "arrow.trianglehead.2.clockwise"
            case .readme: "doc.text"
            case .agentNotes: "sparkles"
            case .license: "text.badge.checkmark"
            }
        }
    }

    /// How far the agent goes once the folder is made.
    public enum Start: String, CaseIterable, Identifiable, Sendable {
        case firstVersion, skeleton, folderOnly
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .firstVersion: "Build a first version"
            case .skeleton: "Set up the skeleton"
            case .folderOnly: "Just the folder"
            }
        }
        public var blurb: String {
            switch self {
            case .firstVersion: "The stack, the look and the first screens or endpoints from the brief, running"
            case .skeleton: "The stack and the look wired up, running, with nothing built on top"
            case .folderOnly: "The brief and the look written down; no agent starts"
            }
        }
    }

    // MARK: The look

    public struct Palette: Equatable, Sendable, Codable {
        public var background: String
        public var surface: String
        public var text: String
        public var muted: String
        public var accent: String
        public var accent2: String

        public init(background: String, surface: String, text: String, muted: String, accent: String, accent2: String) {
            self.background = background
            self.surface = surface
            self.text = text
            self.muted = muted
            self.accent = accent
            self.accent2 = accent2
        }

        public var isDark: Bool { NewProject.luminance(background) < 0.25 }
        /// Text on the accent: white or near-black, whichever reads better.
        public var onAccent: String { NewProject.contrast("#ffffff", accent) >= NewProject.contrast("#111111", accent) ? "#ffffff" : "#111111" }
        /// The line between cards: the text mixed faintly into the background.
        public var line: String { NewProject.mix(text, into: background, amount: 0.12) }

        public var all: [(String, String)] {
            [("background", background), ("surface", surface), ("text", text), ("muted", muted), ("accent", accent), ("accent2", accent2)]
        }

        /// The same palette with text, muted text and the accent nudged just far enough to
        /// read: models often make muted text too faint.
        public func readable() -> Palette {
            var palette = self
            let ink = isDark ? "#ffffff" : "#000000"
            func nudged(_ color: String, on ground: String, to ratio: Double) -> String {
                guard NewProject.contrast(color, ground) < ratio else { return color }
                for step in stride(from: 0.1, through: 1.0, by: 0.1) {
                    let candidate = NewProject.mix(ink, into: color, amount: step)
                    if NewProject.contrast(candidate, ground) >= ratio { return candidate }
                }
                return ink
            }
            palette.text = nudged(text, on: background, to: 7)
            palette.muted = nudged(muted, on: background, to: 4.5)
            if NewProject.contrast(palette.onAccent, accent) < 3 {
                palette.accent = nudged(accent, on: palette.onAccent, to: 3.5)
            }
            return palette
        }

        /// Problems a person should hear about: text that's hard to read.
        public var warnings: [String] {
            var found: [String] = []
            if NewProject.contrast(text, background) < 4.5 { found.append("Text on the background is hard to read") }
            if NewProject.contrast(muted, background) < 3 { found.append("Muted text almost disappears") }
            if NewProject.contrast(onAccent, accent) < 3 { found.append("Button text is hard to read on the accent") }
            return found
        }
    }

    public struct ThemePreset: Equatable, Sendable, Identifiable {
        public let id: String
        public let title: String
        public let mood: String
        public let palette: Palette
        public let display: String
        public let body: String
        public let radius: Int
    }

    public enum Font: String, CaseIterable, Identifiable, Sendable {
        case geist = "Geist", inter = "Inter", plex = "IBM Plex Sans", grotesk = "Space Grotesk", fraunces = "Fraunces", serif = "Source Serif 4", mono = "JetBrains Mono"
        public var id: String { rawValue }
        public var isSerif: Bool { self == .fraunces || self == .serif }
        public var isMono: Bool { self == .mono }
    }

    public enum LookSource: String, CaseIterable, Identifiable, Sendable {
        case preset, described, custom
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .preset: "Pick a theme"
            case .described: "Describe it"
            case .custom: "Choose colours"
            }
        }
    }

    public struct Look: Equatable, Sendable {
        public var source: LookSource = .preset
        public var presetID: String? = NewProject.presets[0].id
        public var description = ""
        public var palette: Palette = NewProject.presets[0].palette
        public var display: Font = .geist
        public var body: Font = .geist
        /// Corner radius in points: 0 square, 6 soft, 14 round.
        public var radius = 10
        /// Whether the app gets a dark version as well.
        public var darkToo = true

        public init() { use(NewProject.presets[0]) }

        public mutating func use(_ preset: ThemePreset) {
            source = .preset
            presetID = preset.id
            palette = preset.palette
            display = Font(rawValue: preset.display) ?? .geist
            body = Font(rawValue: preset.body) ?? .geist
            radius = preset.radius
        }
    }

    public static let presets: [ThemePreset] = [
        .init(id: "paper", title: "Paper", mood: "Calm and readable, ink on warm paper",
              palette: .init(background: "#f6f4ef", surface: "#ffffff", text: "#1d1b17", muted: "#6b665c", accent: "#2f5bd3", accent2: "#c2410c"),
              display: "Fraunces", body: "Inter", radius: 8),
        .init(id: "vine", title: "Vine", mood: "Fresh greens, like Dante's own",
              palette: .init(background: "#f3f7ef", surface: "#ffffff", text: "#142116", muted: "#58705a", accent: "#2f8a3e", accent2: "#c9a227"),
              display: "Geist", body: "Geist", radius: 12),
        .init(id: "tide", title: "Tide", mood: "Cool blues and sea glass",
              palette: .init(background: "#eef5f8", surface: "#ffffff", text: "#0f2230", muted: "#4f6878", accent: "#0b7fab", accent2: "#14b8a6"),
              display: "Space Grotesk", body: "Inter", radius: 12),
        .init(id: "sunset", title: "Sunset", mood: "Warm oranges and plum, friendly",
              palette: .init(background: "#fff6ef", surface: "#ffffff", text: "#2a1712", muted: "#7a5a4e", accent: "#e8590c", accent2: "#9c36b5"),
              display: "Space Grotesk", body: "Inter", radius: 14),
        .init(id: "graphite", title: "Graphite", mood: "Serious and precise, for tools",
              palette: .init(background: "#f4f4f5", surface: "#ffffff", text: "#18181b", muted: "#63636b", accent: "#18181b", accent2: "#2563eb"),
              display: "Inter", body: "Inter", radius: 6),
        .init(id: "candy", title: "Candy", mood: "Playful pinks and violets",
              palette: .init(background: "#fdf2f8", surface: "#ffffff", text: "#2b1330", muted: "#7c5a80", accent: "#d6336c", accent2: "#7048e8"),
              display: "Space Grotesk", body: "Geist", radius: 16),
        .init(id: "midnight", title: "Midnight", mood: "Dark, with electric accents",
              palette: .init(background: "#0d1117", surface: "#161b22", text: "#e6edf3", muted: "#8b98a5", accent: "#58a6ff", accent2: "#3fb950"),
              display: "Geist", body: "Geist", radius: 10),
        .init(id: "ledger", title: "Ledger", mood: "Trustworthy navy and gold, for money",
              palette: .init(background: "#f5f6f8", surface: "#ffffff", text: "#101828", muted: "#5d6b82", accent: "#1d3a8a", accent2: "#b7791f"),
              display: "IBM Plex Sans", body: "IBM Plex Sans", radius: 6),
    ]

    /// A palette straight from a description, without asking anyone: the mood words pick a
    /// preset, and "dark", "black" or "night" make it dark. An agent can refine it.
    public static func guess(from description: String) -> ThemePreset {
        let words = Set(description.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let moods: [(String, [String])] = [
            ("vine", ["green", "nature", "forest", "plant", "plants", "garden", "eco", "organic", "fresh", "leaf", "farm", "outdoor", "outdoors"]),
            ("tide", ["blue", "ocean", "sea", "water", "calm", "cool", "travel", "health", "medical", "clinic", "beach", "sky"]),
            ("sunset", ["warm", "orange", "sunset", "food", "recipe", "recipes", "cooking", "friendly", "community", "social", "coffee", "summer"]),
            ("graphite", ["minimal", "clean", "simple", "serious", "tool", "tools", "developer", "developers", "admin", "dashboard", "grey", "gray", "monochrome"]),
            ("candy", ["fun", "playful", "pink", "purple", "kids", "game", "games", "music", "party", "bright", "colourful", "colorful"]),
            ("midnight", ["dark", "night", "space", "neon", "hacker", "black", "gaming", "cyber"]),
            ("ledger", ["finance", "bank", "banking", "money", "trust", "corporate", "invest", "insurance", "legal", "gold", "luxury", "premium", "business"]),
            ("paper", ["reading", "blog", "writing", "book", "books", "editorial", "news", "journal", "elegant", "classic", "paper"]),
        ]
        let scored = moods.map { mood in (mood.0, mood.1.filter(words.contains).count) }
        let best = scored.max { $0.1 < $1.1 }
        let id = (best?.1 ?? 0) > 0 ? best!.0 : "vine"
        var preset = presets.first { $0.id == id }!
        let wantsDark = !words.isDisjoint(with: ["dark", "night", "black"])
        if wantsDark, !preset.palette.isDark {
            preset = ThemePreset(id: preset.id, title: preset.title, mood: preset.mood, palette: darkened(preset.palette),
                                 display: preset.display, body: preset.body, radius: preset.radius)
        }
        return preset
    }

    /// The same accents on a dark ground.
    public static func darkened(_ palette: Palette) -> Palette {
        Palette(background: "#0f1115", surface: "#181b21", text: "#e8eaee", muted: "#9aa3af",
                accent: lighten(palette.accent, by: 0.25), accent2: lighten(palette.accent2, by: 0.2))
    }

    /// Asks a model for a palette; `palette(fromReply:)` reads the answer.
    public static func palettePrompt(for description: String, name: String) -> String {
        """
        Design a colour palette and type for a new app called "\(name)". The person describes the look they want as:
        "\(description.prefix(600))"

        Reply with only one JSON object, no prose:
        {"background": "#rrggbb", "surface": "#rrggbb", "text": "#rrggbb", "muted": "#rrggbb", "accent": "#rrggbb", "accent2": "#rrggbb",
         "display": one of \(Font.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ", ")), "body": one of the same, "radius": 0 to 16}
        Text must be readable on the background (contrast at least 4.5:1), and light backgrounds unless they ask for dark.
        """
    }

    /// Reads a model's palette reply leniently: the first JSON object, colours with or
    /// without #, three-digit hex widened. Nil when the colours aren't all there.
    public static func palette(fromReply reply: String) -> (palette: Palette, display: Font?, body: Font?, radius: Int?)? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end,
              let object = try? JSONSerialization.jsonObject(with: Data(reply[start...end].utf8)) as? [String: Any] else { return nil }
        func color(_ key: String) -> String? { (object[key] as? String).flatMap(hex) }
        guard let background = color("background"), let text = color("text"), let accent = color("accent") else { return nil }
        let palette = Palette(background: background, surface: color("surface") ?? background, text: text,
                              muted: color("muted") ?? mix(text, into: background, amount: 0.6),
                              accent: accent, accent2: color("accent2") ?? accent).readable()
        func font(_ key: String) -> Font? {
            guard let name = (object[key] as? String)?.lowercased() else { return nil }
            return Font.allCases.first { $0.rawValue.lowercased() == name } ?? Font.allCases.first { name.contains($0.rawValue.lowercased().split(separator: " ")[0]) }
        }
        let radius = (object["radius"] as? Int) ?? (object["radius"] as? String).flatMap { Int($0) }
        return (palette, font("display"), font("body"), radius.map { min(max($0, 0), 16) })
    }

    // MARK: Answers

    public var name = ""
    /// The folder the project's folder goes in.
    public var parent: URL
    public var idea = ""
    public var audience = ""
    public var kind: Kind = .webApp
    public var frontend: Frontend = .react
    public var backend: Backend = .node
    public var database: Database = .postgres
    public var language: Language = .typescript
    public var platform: Platform = .mac
    public var look = Look()
    public var extras: Set<Extra> = [.git, .tests, .readme, .agentNotes]
    public var start: Start = .firstVersion

    public init(parent: URL) { self.parent = parent }

    public var slug: String {
        let words = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return words.prefix(8).joined(separator: "-")
    }

    public var folder: URL { parent.appending(path: slug.isEmpty ? "new-project" : slug, directoryHint: .isDirectory) }

    /// Whether the look question applies.
    public var hasLook: Bool { kind.hasFrontend || kind == .appleApp }
    public var hasDatabase: Bool { kind.hasBackend && database != .none }

    /// Extras that make sense for this kind.
    public var offeredExtras: [Extra] {
        Extra.allCases.filter { extra in
            switch extra {
            case .compose: kind.hasBackend
            case .ci: kind != .blank
            case .tests: kind != .blank
            default: true
            }
        }
    }

    public var chosenExtras: [Extra] { offeredExtras.filter(extras.contains) }

    /// The stack in a phrase: "React + Vite, Node (TypeScript) and Postgres".
    public var stackSummary: String {
        var parts: [String] = []
        if kind.hasFrontend { parts.append(frontend == .agentPicks ? "a front end the agent picks" : frontend.title) }
        if kind.hasBackend { parts.append(backend == .agentPicks ? "an API the agent picks" : backend.title) }
        if kind.hasBackend, database != .none { parts.append(database.title) }
        if kind == .appleApp { parts.append("SwiftUI for the \(platform.title)") }
        if kind.picksLanguage { parts.append(language == .agentPicks ? "a language the agent picks" : language.title) }
        guard let last = parts.popLast() else { return "Nothing yet" }
        return parts.isEmpty ? last : parts.joined(separator: ", ") + " and " + last
    }

    // MARK: Files

    /// The files written before any agent starts, project-relative.
    public var files: [(path: String, text: String)] {
        var files: [(String, String)] = [("docs/brief.md", brief)]
        if hasLook {
            files.append((BrandKit.path, brandKit.yaml))
            files.append(("docs/design/tokens.css", tokensCSS))
        }
        if extras.contains(.readme) { files.append(("README.md", readme)) }
        if extras.contains(.git) { files.append((".gitignore", gitignore)) }
        if extras.contains(.license) { files.append(("LICENSE", Self.mit(year: Calendar.current.component(.year, from: Date())))) }
        return files
    }

    /// The look as a brand kit, so decks and videos match the app.
    public var brandKit: BrandKit {
        var kit = BrandKit(name: name.isEmpty ? slug : name)
        let palette = look.palette
        kit.colors.background = palette.background
        kit.colors.surface = palette.surface
        kit.colors.text = palette.text
        kit.colors.muted = palette.muted
        kit.colors.accent = palette.accent
        kit.colors.accent2 = palette.accent2
        kit.display = look.display.rawValue
        kit.body = look.body.rawValue
        return kit
    }

    /// Design tokens as CSS custom properties, light first and a dark version when asked.
    public var tokensCSS: String {
        let palette = look.palette
        func block(_ p: Palette, selector: String) -> String {
            var lines = p.all.map { "  --color-\($0.0): \($0.1);" }
            lines.append("  --color-on-accent: \(p.onAccent);")
            lines.append("  --color-line: \(p.line);")
            return "\(selector) {\n" + lines.joined(separator: "\n") + "\n}"
        }
        var css = """
        /* \(name): design tokens from Dante's New Project wizard. The app's styles read these. */
        :root {
          --font-display: "\(look.display.rawValue)", \(look.display.isSerif ? "Georgia, serif" : look.display.isMono ? "ui-monospace, monospace" : "system-ui, sans-serif");
          --font-body: "\(look.body.rawValue)", \(look.body.isSerif ? "Georgia, serif" : look.body.isMono ? "ui-monospace, monospace" : "system-ui, sans-serif");
          --radius: \(look.radius)px;
        }

        """
        css += block(palette, selector: ":root")
        if look.darkToo, !palette.isDark {
            css += "\n\n@media (prefers-color-scheme: dark) {\n" + block(Self.darkened(palette), selector: ":root").split(separator: "\n").map { "  " + $0 }.joined(separator: "\n") + "\n}"
        }
        return css + "\n"
    }

    public var brief: String {
        var lines = ["# \(name.isEmpty ? "New project" : name)", ""]
        lines.append(idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "_What it is: still to write._" : idea.trimmingCharacters(in: .whitespacesAndNewlines))
        if !audience.trimmingCharacters(in: .whitespaces).isEmpty {
            lines += ["", "## Who it's for", "", audience.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        lines += ["", "## What it is", "", "- Kind: \(kind.title)"]
        if kind != .blank { lines.append("- Stack: \(stackSummary)") }
        if !chosenExtras.isEmpty { lines.append("- Comes with: \(chosenExtras.map { $0.title.lowercased() }.joined(separator: ", "))") }
        if hasLook {
            lines += ["", "## The look", ""]
            if look.source == .described, !look.description.isEmpty { lines.append("Described as: \(look.description)") ; lines.append("") }
            if look.source == .preset, let preset = Self.presets.first(where: { $0.id == look.presetID }) { lines.append("Theme: \(preset.title), \(preset.mood.lowercased())."); lines.append("") }
            lines.append("- Fonts: \(look.display.rawValue) for headings, \(look.body.rawValue) for text")
            lines.append("- Corners: \(look.radius) px")
            lines.append("- Colours: " + look.palette.all.map { "\($0.0) \($0.1)" }.joined(separator: ", "))
            lines.append("- \(look.darkToo && !look.palette.isDark ? "Light, with a dark version that follows the system" : look.palette.isDark ? "Dark" : "Light only")")
            lines.append("")
            lines.append("The tokens are in `docs/design/tokens.css` and `.dante/brand.yaml`.")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    var readme: String {
        """
        # \(name.isEmpty ? "New project" : name)

        \(idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "A new project." : idea.trimmingCharacters(in: .whitespacesAndNewlines))

        ## Running it

        _To be written once the first version runs._

        """
    }

    var gitignore: String {
        var lines = [".DS_Store", ".env", ".env.local", "*.log"]
        let stack = [kind.hasFrontend || backend == .node || language == .typescript ? "node" : nil,
                     backend == .fastapi || language == .python || kind == .scripts ? "python" : nil,
                     backend == .spring || backend == .ktor || language == .kotlin ? "jvm" : nil,
                     backend == .dotnet ? "dotnet" : nil, language == .rust ? "rust" : nil,
                     kind == .appleApp || language == .swift ? "swift" : nil, backend == .go || language == .go ? "go" : nil].compactMap { $0 }
        for item in stack {
            switch item {
            case "node": lines += ["node_modules/", "dist/", ".next/", ".svelte-kit/", "coverage/", "*.tsbuildinfo"]
            case "python": lines += ["__pycache__/", ".venv/", "*.pyc", ".pytest_cache/"]
            case "jvm": lines += ["target/", "build/", ".gradle/", "*.class"]
            case "dotnet": lines += ["bin/", "obj/"]
            case "rust": lines += ["target/"]
            case "swift": lines += [".build/", "DerivedData/", "*.xcuserstate"]
            default: lines += ["/bin/"]
            }
        }
        if hasDatabase, database == .sqlite { lines.append("*.db") }
        var seen = Set<String>()
        return lines.filter { seen.insert($0).inserted }.joined(separator: "\n") + "\n"
    }

    static func mit(year: Int) -> String {
        """
        MIT License

        Copyright (c) \(year)

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.

        """
    }

    // MARK: The agent's brief

    /// The first message to the agent in charge; nil for `folderOnly`.
    public var agentMessage: (title: String, instructions: String)? {
        guard start != .folderOnly, kind != .blank else { return nil }
        var steps: [String] = []
        steps.append("Read docs/brief.md first: it is what the person asked for\(hasLook ? ", including the look" : "").")
        switch kind {
        case .webApp, .fullStack:
            steps.append(frontend == .agentPicks ? "Choose the front-end framework that suits the brief best and say why in one sentence." : "Front end: \(frontend.title) with TypeScript\(frontend == .html ? " (no build step)" : "").")
            if kind == .fullStack {
                steps.append(backend == .agentPicks ? "Choose the API's language and framework to suit the brief, and say why." : "API: \(backend.title), in its own folder beside the front end (web/ and api/).")
            }
        case .api:
            steps.append(backend == .agentPicks ? "Choose the language and framework to suit the brief, and say why." : "Service: \(backend.title).")
        case .appleApp:
            steps.append("A SwiftUI app for the \(platform.title). Prefer a Swift package or an Xcode project the person can open; keep it building from the command line.")
        case .cli, .library, .scripts:
            steps.append(language == .agentPicks ? "Choose the language that suits the brief, and say why." : "Language: \(language.title).")
        case .blank: break
        }
        if kind.hasBackend, database != .none {
            steps.append(database == .sqlite ? "Database: SQLite in a file, with migrations." : "Database: \(database.title)\(extras.contains(.compose) ? " in docker-compose.yml with a named volume" : ""), with migrations. Passwords go in .env (git-ignored) with an .env.example beside it.")
        }
        if hasLook {
            let kit = kind == .appleApp
                ? "Use the colours and fonts in docs/brief.md: put them in an asset catalogue or a Theme type, never literals in views."
                : "Use the look in docs/design/tokens.css: import it once and build every style on its variables (Tailwind's theme can point at them). No colour literals in components."
            steps.append(kit + (look.darkToo ? " Support dark mode from the dark tokens." : ""))
            steps.append("Use the fonts named there (load web fonts from Google Fonts or a package) and the corner radius.")
        }
        let extras = chosenExtras.filter { $0 != .git && $0 != .readme && $0 != .license }
        for extra in extras {
            switch extra {
            case .compose: if !(kind.hasBackend && database != .none) { steps.append("A docker-compose.yml that runs the service.") }
            case .tests: steps.append("A test runner with one real test that passes.")
            case .ci: steps.append("A GitHub Actions workflow that installs, builds and tests on every push.")
            case .agentNotes: steps.append("A CLAUDE.md (and an AGENTS.md pointing to it) with the commands to run, build and test, and the conventions you chose.")
            default: break
            }
        }
        if self.extras.contains(.readme) { steps.append("Finish README.md: what it is and how to run it.") }
        switch start {
        case .firstVersion:
            steps.append("Then build a first version of what the brief describes: the main screens or endpoints, real enough to click through, with made-up sample data where needed.")
        case .skeleton:
            steps.append("Stop once the skeleton runs: one page or endpoint showing it works, styled with the look. Don't build features yet.")
        case .folderOnly: break
        }
        steps.append("Run it and the tests to check they work, then tell me in a few lines what you made, how to start it, and what you'd build next.")
        if self.extras.contains(.git) { steps.append("Make the first commit when it works.") }
        let numbered = steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let instructions = """
        This is a brand-new, nearly empty project made with Dante's New Project wizard. Set it up as follows.

        \(numbered)

        Install packages with the stack's usual tools (npm, uv or pip, go, cargo…) inside this folder only. Ask before anything that installs globally.
        """
        let title = start == .firstVersion ? "Build the first version of \(name)" : "Set up \(name)"
        return (title, instructions)
    }

    // MARK: Colour arithmetic

    /// `#rrggbb` from `#rgb`, `rrggbb` or `#rrggbb`; nil otherwise.
    public static func hex(_ value: String) -> String? {
        var digits = value.trimmingCharacters(in: .whitespaces).lowercased()
        if digits.hasPrefix("#") { digits.removeFirst() }
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + digits
    }

    public static func components(_ hex: String) -> (red: Double, green: Double, blue: Double) {
        guard let clean = Self.hex(hex), let value = Int(clean.dropFirst(), radix: 16) else { return (0, 0, 0) }
        return (Double((value >> 16) & 0xff) / 255, Double((value >> 8) & 0xff) / 255, Double(value & 0xff) / 255)
    }

    public static func hex(red: Double, green: Double, blue: Double) -> String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(red), byte(green), byte(blue))
    }

    static func luminance(_ hex: String) -> Double { BrandKit.luminance(Self.hex(hex) ?? "#000000") }

    /// WCAG contrast ratio, 1 to 21.
    public static func contrast(_ a: String, _ b: String) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static func mix(_ color: String, into base: String, amount: Double) -> String {
        let (c, b) = (components(color), components(base))
        return hex(red: b.red + (c.red - b.red) * amount, green: b.green + (c.green - b.green) * amount, blue: b.blue + (c.blue - b.blue) * amount)
    }

    static func lighten(_ color: String, by amount: Double) -> String { mix("#ffffff", into: color, amount: amount) }
}
