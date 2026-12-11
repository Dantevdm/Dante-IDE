import DanteKit
import Foundation

extension Session {
    /// What a new project's window asks its agent first.
    struct ProjectStart {
        let title: String
        let instructions: String
        let engine: AgentEngine?
    }

    /// Where new projects went last time, else ~/Code or ~/Developer when there is one, else home.
    static var newProjectParent: URL {
        get {
            if let path = UserDefaults.standard.string(forKey: "newProject.parent"), FileManager.default.fileExists(atPath: path) {
                return URL(filePath: path, directoryHint: .isDirectory)
            }
            let home = FileManager.default.homeDirectoryForCurrentUser
            for name in ["Code", "Developer", "Projects", "src"] where FileManager.default.fileExists(atPath: home.appending(path: name).path) {
                return home.appending(path: name, directoryHint: .isDirectory)
            }
            return home
        }
        set { UserDefaults.standard.set(newValue.path, forKey: "newProject.parent") }
    }

    /// Makes the folder and its first files, opens it, and hands the agent its brief.
    func createProject(_ project: NewProject, engine: AgentEngine?) async throws {
        let folder = project.folder
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) {
            let contents = (try? manager.contentsOfDirectory(atPath: folder.path))?.filter { $0 != ".DS_Store" } ?? []
            guard contents.isEmpty else { throw CreateFailure("There’s already a folder called \(folder.lastPathComponent) in \(project.parent.lastPathComponent) with files in it. Choose another name or place.") }
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in project.files {
            let url = folder.appending(path: file.path)
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file.text.write(to: url, atomically: true, encoding: .utf8)
        }
        if project.extras.contains(.git) {
            _ = await Shell.run(["git", "init", "-q", "-b", "main"], in: folder)
        }
        Self.newProjectParent = project.parent
        let start = project.agentMessage.map { ProjectStart(title: $0.title, instructions: $0.instructions, engine: engine) }
        if workspace == nil || Opener.openWindow == nil {
            open(folder: folder)
            if let start { begin(start) } else { open(file: folder.appending(path: "docs/brief.md")) }
        } else {
            if let start { Opener.queue(start, for: folder.path) }
            openProject(folder)
        }
    }

    /// Sends a new project's first message, putting the chosen agent in charge for this window.
    func begin(_ start: ProjectStart) {
        if let engine = start.engine, let claude, claude.engine != engine {
            if engine == .claude { claude.keepClaude() }
            claude.engine = engine
        }
        open(file: workspace?.url.appending(path: "docs/brief.md") ?? URL(filePath: "/"))
        askClaude(start.title, instructions: start.instructions)
    }

    struct CreateFailure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    /// Asks a model for a palette from the person's words (a local model first, then Claude).
    func paletteFromDescription(_ description: String, name: String) async -> (palette: NewProject.Palette, display: NewProject.Font?, body: NewProject.Font?, radius: Int?)? {
        // A scratch folder named after the project, so the ledger files the job under it.
        let slug = { var p = NewProject(parent: URL(filePath: "/")); p.name = name; return p.slug }()
        let root = FileManager.default.temporaryDirectory.appending(path: slug.isEmpty ? "new-project" : slug)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        guard let reply = try? await QuickModel.text(NewProject.palettePrompt(for: description, name: name.isEmpty ? "the app" : name),
                                                    system: "You are a product designer. Reply with JSON only.",
                                                    kind: .writing, in: root, local: Preferences.shared.delegatesToLocalModels) else { return nil }
        return NewProject.palette(fromReply: reply)
    }
}
