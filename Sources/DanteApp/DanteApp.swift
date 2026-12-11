import AppKit
import DanteEditor
import DanteKit
import ApplicationServices
import SwiftUI

@main
struct DanteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var themeStore = ThemeStore()
    @State private var recents = RecentProjects()

    var body: some Scene {
        WindowGroup(id: "workspace") {
            RootView(recents: recents)
                .environment(themeStore)
                .environment(recents)
        }
        .defaultSize(width: 1440, height: 900)
        .windowStyle(.hiddenTitleBar)
        .commands {
            DanteCommands(themeStore: themeStore)
        }

        Settings {
            SettingsWindow()
                .environment(themeStore)
        }

        Window("Crash Reports", id: "crashes") {
            CrashReportsWindow()
                .environment(themeStore)
        }
        .defaultSize(width: 900, height: 620)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Paths passed on the command line (`Dante path/to/project [file …]`): the first window
    /// opens the folder, then any files after it.
    /// `-key value` pairs are user-defaults overrides (Xcode passes some), so both are skipped.
    @MainActor static var launchPaths: [URL] = {
        var paths: [URL] = []
        var arguments = CommandLine.arguments.dropFirst()[...]
        while let argument = arguments.popFirst() {
            if argument.hasPrefix("-") {
                if let value = arguments.first, !value.hasPrefix("-") { arguments.removeFirst() }
                continue
            }
            paths.append(URL(filePath: argument, relativeTo: URL(filePath: FileManager.default.currentDirectoryPath)).standardizedFileURL)
        }
        return paths
    }()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Writing to a child that has exited (Claude Code, a language server) must fail
        // with EPIPE, not kill Dante.
        signal(SIGPIPE, SIG_IGN)
        // `launchPaths` handles the folder argument. Left to AppKit, it becomes an open-file
        // event, and SwiftUI then skips the window it would make at launch.
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
        DanteFonts.register()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AppLaunch.crashedLastTime
        if let folder = ProcessInfo.processInfo.environment["DANTE_ORB_SNAPSHOTS"] {
            OrbView.writeSnapshots(to: URL(filePath: folder))
            exit(0)
        }
        // `DANTE_AX_SHAPE=<bundle id>=<file>`: an app's windows with every word masked, for
        // working out how to read it (macOS gives Dante, not the shell, Accessibility).
        if let spec = ProcessInfo.processInfo.environment["DANTE_AX_SHAPE"], let split = spec.firstIndex(of: "=") {
            let bundle = String(spec[..<split]), file = String(spec[spec.index(after: split)...])
            Task.detached(priority: .utility) {
                try? await Task.sleep(for: .seconds(3))
                let windows = DanteKit.WindowReader.windows(of: bundle)
                let text = "trusted \(AXIsProcessTrusted()), \(windows.count) windows\n" + windows.map { DanteKit.WindowReader.masked($0) }.joined(separator: "\n\n")
                try? text.write(toFile: file, atomically: true, encoding: .utf8)
            }
        }
        // `DANTE_OUTLOOK_CHECK=<file>`: how much of the new Outlook's list reads, as counts and
        // masked rows only, never the mail itself.
        if let file = ProcessInfo.processInfo.environment["DANTE_OUTLOOK_CHECK"] {
            Task.detached(priority: .utility) {
                try? await Task.sleep(for: .seconds(3))
                try? await OutlookWindow.check().write(toFile: file, atomically: true, encoding: .utf8)
            }
        }
        MenuShortcuts.install()
        PresenceController.shared.install()
        VoiceController.shared.install()
        ActiveProject.install()
        CompanionHub.shared.install()
        HandsController.shared.install()
        // MCP configs with agents' keys left by Dante processes that didn't stop cleanly.
        Task.detached(priority: .utility) { MCPConfigFile.removeStale() }
        // Needed when running the bare executable (`swift run`) rather than the .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    /// Quitting with unsaved files asks once for all windows: save, cancel or discard.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let sessions = Sessions.all
        let documents = sessions.flatMap { $0.workspace?.documents ?? [] }
        let proceed = Session.confirmDiscardingChanges(in: documents) { document in
            sessions.first { $0.workspace?.documents.contains { $0 === document } == true }?.save(document)
        }
        return proceed ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        CleanExit.quitting()
        for session in Sessions.all {
            session.recordVisit()
            session.claude?.stop()
        }
    }
}

/// How the last run ended, read once per launch.
enum AppLaunch {
    /// The previous run never quit: it crashed or was killed.
    static let crashedLastTime = CleanExit.launching()
}

/// One window: the launch screen until a folder is open, then the workspace.
struct RootView: View {
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.openWindow) private var openWindow
    @State private var session: Session

    init(recents: RecentProjects) {
        _session = State(initialValue: Session(recents: recents))
    }

    var body: some View {
        let theme = themeStore.theme
        Group {
            if let workspace = session.workspace {
                WorkspaceView(session: session, workspace: workspace)
            } else {
                LaunchView(session: session)
            }
        }
        .frame(minWidth: 960, minHeight: 620)
        // The title bar is hidden; views draw into its space and leave room for the traffic lights.
        .ignoresSafeArea(.container, edges: .top)
        .background(ThemeBackdrop(theme: theme).ignoresSafeArea())
        .environment(\.theme, theme)
        .preferredColorScheme(theme.colorScheme)
        .tint(theme.accent.color)
        .focusedSceneValue(\.session, session)
        .navigationTitle(session.workspace?.name ?? "Dante")
        .onDisappear {
            session.shutdown()
            PresenceController.shared.sessionsChanged()
        }
        .background(WindowReader { session.window = $0 })
        .onAppear {
            PresenceController.shared.themeStore = themeStore
            Opener.openWindow = openWindow
            let paths = AppDelegate.launchPaths
            AppDelegate.launchPaths = []
            if let folder = paths.first {
                session.open(folder: folder)
                for file in paths.dropFirst() { session.open(file: file) }
            } else if let target = Opener.takePending() {
                session.apply(target)
            }
        }
        // `dante` sends dante://open URLs; Finder and the Dock send file URLs. Existing
        // windows take them rather than SwiftUI making a new window for each.
        .onOpenURL { Opener.handle($0, from: session, openWindow: openWindow) }
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        .sheet(isPresented: $session.isCloning) {
            CloneSheet(session: session)
                .environment(\.theme, theme)
        }
        .sheet(isPresented: $session.isCreatingProject) {
            NewProjectSheet(session: session)
                .environment(\.theme, theme)
        }
        .sheet(isPresented: $session.showsOpenRemote) {
            RemoteSheet(session: session)
                .environment(\.theme, theme)
        }
        .sheet(item: $session.htmlPresentation) { preview in
            VStack(spacing: 0) {
                HStack {
                    Text(preview.url.lastPathComponent).font(.dante(size: 13, weight: .medium))
                    Spacer()
                    Button("Open in Code") {
                        session.htmlPresentation = nil
                        session.open(file: preview.url)
                    }
                    Button("Done") { session.htmlPresentation = nil }.keyboardShortcut(.cancelAction)
                }
                .padding(12)
                Divider()
                HTMLDocumentPreview(url: preview.url, root: preview.root, rules: preview.rules)
            }
            .frame(minWidth: 800, idealWidth: 1200, minHeight: 500, idealHeight: 760)
            .environment(\.theme, theme)
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { session.errorMessage != nil }, set: { if !$0 { session.errorMessage = nil } }),
            presenting: session.errorMessage
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }
}

extension EnvironmentValues {
    @Entry var theme: Theme = .light
}

extension FocusedValues {
    @Entry var session: Session?
}
