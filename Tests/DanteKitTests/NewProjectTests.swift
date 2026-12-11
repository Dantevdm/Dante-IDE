import Foundation
import Testing
@testable import DanteKit

struct NewProjectTests {
    func project(_ kind: NewProject.Kind = .fullStack) -> NewProject {
        var project = NewProject(parent: URL(filePath: "/home/me/Code"))
        project.name = "Ana's Recipe Box!"
        project.idea = "Save and share family recipes."
        project.audience = "Home cooks"
        project.kind = kind
        return project
    }

    @Test func namesTheFolderFromTheName() {
        #expect(project().slug == "ana-s-recipe-box")
        #expect(project().folder.path == "/home/me/Code/ana-s-recipe-box")
        var empty = project()
        empty.name = "  "
        #expect(empty.folder.lastPathComponent == "new-project")
    }

    @Test func asksOnlyWhatTheKindNeeds() {
        #expect(project(.webApp).hasLook && !project(.api).hasLook && project(.appleApp).hasLook)
        #expect(!project(.cli).offeredExtras.contains(.compose) && project(.api).offeredExtras.contains(.compose))
        #expect(project(.fullStack).stackSummary == "React + Vite, Node (TypeScript) and Postgres")
        var cli = project(.cli)
        cli.language = .go
        #expect(cli.stackSummary == "Go")
    }

    @Test func writesTheBriefAndTheLook() {
        var project = project()
        project.look.use(NewProject.presets.first { $0.id == "tide" }!)
        let files = Dictionary(project.files.map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
        #expect(files["docs/brief.md"]?.contains("Save and share family recipes.") == true)
        #expect(files["docs/brief.md"]?.contains("Theme: Tide") == true)
        #expect(files[".dante/brand.yaml"].map { BrandKit.parse($0, name: "x").colors.accent } == "#0b7fab")
        let css = files["docs/design/tokens.css"] ?? ""
        #expect(css.contains("--color-accent: #0b7fab;") && css.contains("prefers-color-scheme: dark") && css.contains("--radius: 12px;"))
        #expect(files[".gitignore"]?.contains("node_modules/") == true)
        #expect(files["LICENSE"] == nil)
        #expect(!NewProject(parent: URL(filePath: "/home/me")).files.contains { $0.path == "LICENSE" })
    }

    @Test func asksTheAgentToBuildIt() {
        var project = project()
        project.extras = [.git, .compose, .ci]
        let message = project.agentMessage
        #expect(message?.title == "Build the first version of Ana's Recipe Box!")
        let text = message?.instructions ?? ""
        #expect(text.contains("Front end: React + Vite") && text.contains("API: Node (TypeScript)") && text.contains("docker-compose.yml"))
        #expect(text.contains("docs/design/tokens.css") && text.contains("GitHub Actions") && text.contains("first commit"))
        project.start = .folderOnly
        #expect(project.agentMessage == nil)
        var blank = self.project(.blank)
        blank.start = .firstVersion
        #expect(blank.agentMessage == nil)
    }

    @Test func guessesAPaletteFromWords() {
        #expect(NewProject.guess(from: "a calm ocean feel").id == "tide")
        #expect(NewProject.guess(from: "playful, for kids").id == "candy")
        let dark = NewProject.guess(from: "dark and green like a forest at night")
        #expect(dark.id == "vine" && dark.palette.isDark)
        #expect(NewProject.guess(from: "").id == "vine")
    }

    @Test func readsAModelsPalette() {
        let reply = """
            Sure! ```json
            {"background": "fff", "surface": "#FFFFFF", "text": "#111827", "accent": "#e11d48", "display": "fraunces", "radius": "40"}
            ```
            """
        let read = NewProject.palette(fromReply: reply)
        #expect(read?.palette.background == "#ffffff" && read?.palette.accent == "#e11d48" && read?.palette.accent2 == "#e11d48")
        #expect(read?.display == .fraunces && read?.radius == 16)
        #expect(NewProject.palette(fromReply: "{\"background\": \"blue\"}") == nil)
    }

    @Test func checksContrast() {
        #expect(NewProject.presets.allSatisfy { $0.palette.warnings.isEmpty })
        let bad = NewProject.Palette(background: "#ffffff", surface: "#ffffff", text: "#dddddd", muted: "#eeeeee", accent: "#ffff00", accent2: "#000000")
        #expect(bad.warnings.count == 2)
        #expect(bad.onAccent == "#111111")
        #expect(NewProject.hex(red: 1, green: 0.5, blue: 0) == "#ff8000")
        let fixed = bad.readable()
        #expect(fixed.warnings.isEmpty && fixed.background == bad.background)
        // A model's faint muted text comes back readable.
        let reply = ##"{"background": "#f5f0e6", "text": "#3a3a3a", "muted": "#bfbfbf", "accent": "#d2691e"}"##
        #expect(NewProject.palette(fromReply: reply)?.palette.warnings.isEmpty == true)
    }
}
