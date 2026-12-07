import Foundation
import Testing
@testable import DanteKit

@MainActor
struct AgentAvailabilityTests {
    @Test func codexLeadsWithoutClaudeCode() {
        let session = ClaudeSession(root: URL(filePath: "/home/me/shop"), executable: nil, systemPrompt: { "" })
        #expect(session.state != .idle)
        session.engine = .codex
        #expect(session.state != .idle)  // Codex isn't found yet either.
        session.codexExecutable = "/opt/homebrew/bin/codex"
        #expect(session.state == .idle)
        // Back to Claude, which isn't here.
        session.engine = .claude
        if case .unavailable(let reason) = session.state { #expect(reason.contains("Claude Code")) } else { Issue.record("expected unavailable") }
        session.engine = .codex
        #expect(session.state == .idle)
    }
}
