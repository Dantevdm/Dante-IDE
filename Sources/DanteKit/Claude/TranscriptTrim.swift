import Foundation

/// Keeps a long conversation light. The agent keeps its own context, so Dante's transcript is
/// only for reading: turns older than the last few keep what's shown in a folded row (names,
/// paths, a diff's first lines and its counts) and give up the rest (whole files a Write
/// carried, long diffs, long reports). Undo is kept for the most recent turns only, since each
/// checkpoint holds the original text of every file its turn changed.
public enum TranscriptTrim {
    /// Turns kept whole, counted back from the newest message you sent.
    public static let fullTurns = 8
    /// Turns that can still be undone.
    public static let undoableTurns = 15
    static let longText = 600
    static let diffLines = 60

    /// The ids of the messages you sent, oldest first: each starts a turn.
    public static func turnStarts(_ items: [TranscriptItem]) -> [String] {
        items.compactMap { if case .user = $0.content { $0.id } else { nil } }
    }

    /// Items with everything before the last `fullTurns` turns slimmed. Returns nil when
    /// nothing changed, so the caller doesn't publish a new array for nothing.
    public static func slimmed(_ items: [TranscriptItem], fullTurns: Int = fullTurns) -> [TranscriptItem]? {
        let starts = turnStarts(items)
        guard starts.count > fullTurns, let boundary = items.firstIndex(where: { $0.id == starts[starts.count - fullTurns] }) else { return nil }
        var result = items
        var changed = false
        for position in 0..<boundary {
            guard case .tool(var tool) = result[position].content else { continue }
            let before = tool
            tool.input = slim(tool.input)
            if let report = tool.report, report.count > longText + 1 { tool.report = String(report.prefix(longText)) + "…" }
            if var change = tool.change, change.lines.count > diffLines + 1 {
                let hidden = change.lines.count - diffLines
                change.lines = Array(change.lines.prefix(diffLines)) + [DiffLine(kind: .gap, text: "\(hidden) more lines")]
                tool.change = change
            }
            if tool != before {
                result[position].content = .tool(tool)
                changed = true
            }
        }
        return changed ? result : nil
    }

    /// Long strings cut short, at any depth.
    static func slim(_ value: JSONValue) -> JSONValue {
        switch value {
        // Cut text ends in "…", one past the limit, so slimming again leaves it alone.
        case .string(let text) where text.count > longText + 1:
            return .string(String(text.prefix(longText)) + "…")
        case .array(let values):
            return .array(values.map(slim))
        case .object(let fields):
            return .object(fields.mapValues(slim))
        default:
            return value
        }
    }

    /// The checkpoints of the last `undoableTurns` turns.
    public static func recentCheckpoints(_ checkpoints: [String: TurnCheckpoint], items: [TranscriptItem],
                                         keeping turns: Int = undoableTurns) -> [String: TurnCheckpoint] {
        let recent = Set(turnStarts(items).suffix(turns))
        return checkpoints.filter { recent.contains($0.key) }
    }
}
