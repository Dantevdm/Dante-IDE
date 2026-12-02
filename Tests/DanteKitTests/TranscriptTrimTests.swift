import Foundation
import Testing
@testable import DanteKit

struct TranscriptTrimTests {
    /// `turns` turns, each a message and a Write carrying a long file.
    func conversation(turns: Int) -> [TranscriptItem] {
        (0..<turns).flatMap { turn -> [TranscriptItem] in
            let body = String(repeating: "line\n", count: 400)
            var tool = ToolActivity(id: "w\(turn)", name: "Write", input: ["file_path": .string("/home/me/shop/a\(turn).txt"), "content": .string(body)], status: .done)
            tool.change = ProposedChange(url: URL(filePath: "/home/me/shop/a\(turn).txt"), displayPath: "a\(turn).txt", isNewFile: true,
                                         lines: (0..<200).map { DiffLine(kind: .added, text: "line \($0)") }, applies: true)
            return [TranscriptItem(id: "u\(turn)", content: .user("Write file \(turn)")),
                    TranscriptItem(id: "w\(turn)", content: .tool(tool)),
                    TranscriptItem(id: "r\(turn)", content: .assistant("Done."))]
        }
    }

    @Test func slimsOnlyOldTurns() throws {
        let items = conversation(turns: 10)
        let slimmed = try #require(TranscriptTrim.slimmed(items, fullTurns: 3))
        #expect(slimmed.count == items.count)
        #expect(slimmed.map(\.id) == items.map(\.id))
        func write(_ id: String, in items: [TranscriptItem]) -> ToolActivity? {
            items.first { $0.id == id }.flatMap { if case .tool(let tool) = $0.content { tool } else { nil } }
        }
        let old = try #require(write("w0", in: slimmed))
        #expect(old.input["content"]?.string?.count ?? 0 <= TranscriptTrim.longText + 1)
        #expect(old.input["file_path"]?.string == "/home/me/shop/a0.txt")
        #expect(old.change?.lines.count == TranscriptTrim.diffLines + 1)
        #expect(old.change?.lines.last?.kind == .gap)
        // The newest turns stay whole.
        #expect(write("w9", in: slimmed) == write("w9", in: items))
        #expect(write("w7", in: slimmed) == write("w7", in: items))
        // Slimming again changes nothing.
        #expect(TranscriptTrim.slimmed(slimmed, fullTurns: 3) == nil)
        #expect(TranscriptTrim.slimmed(conversation(turns: 3), fullTurns: 3) == nil)
    }

    @Test func keepsUndoForRecentTurns() {
        let items = conversation(turns: 20)
        let checkpoints = Dictionary(uniqueKeysWithValues: (0..<20).map { ("u\($0)", TurnCheckpoint()) })
        let kept = TranscriptTrim.recentCheckpoints(checkpoints, items: items, keeping: 5)
        #expect(Set(kept.keys) == ["u15", "u16", "u17", "u18", "u19"])
    }
}
