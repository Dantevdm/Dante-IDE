import DanteKit
import SwiftUI

/// Renders Claude's replies: paragraphs with inline markdown, headings, lists and fenced
/// code blocks. Enough for chat; full CommonMark can come later.
struct MarkdownText: View, Equatable {
    @Environment(\.theme) private var theme
    let text: String

    nonisolated static func == (a: Self, b: Self) -> Bool { a.text == b.text }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Self.cachedBlocks(in: text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .code(let code, let language):
                    CodeBlock(text: code, language: language)
                case .heading(let text):
                    inline(text).font(.dante(size: 13, weight: .semibold)).foregroundStyle(theme.text.color)
                case .paragraph(let text):
                    inline(text)
                }
            }
        }
        .font(.dante(size: 12.5))
        .foregroundStyle(theme.text.color)
        .lineSpacing(2)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inline(_ text: String) -> Text {
        Text(Self.attributed(text, theme: theme))
    }

    /// Parsed blocks and inline text, kept so a reply is parsed once rather than every time
    /// the transcript is drawn. A reply being streamed changes with each batch, so only it is
    /// parsed again.
    @MainActor private static let blockCache: NSCache<NSString, BlocksBox> = {
        let cache = NSCache<NSString, BlocksBox>()
        cache.countLimit = 400
        return cache
    }()
    @MainActor private static let inlineCache: NSCache<NSString, InlineBox> = {
        let cache = NSCache<NSString, InlineBox>()
        cache.countLimit = 2000
        return cache
    }()
    final class BlocksBox { let blocks: [Block]; init(_ blocks: [Block]) { self.blocks = blocks } }
    final class InlineBox { let text: AttributedString; init(_ text: AttributedString) { self.text = text } }

    @MainActor static func cachedBlocks(in text: String) -> [Block] {
        let key = text as NSString
        if let box = blockCache.object(forKey: key) { return box.blocks }
        let blocks = blocks(in: text)
        blockCache.setObject(BlocksBox(blocks), forKey: key)
        return blocks
    }

    /// Inline markdown (bold, italics, links, `code`) with code in the theme's accent.
    @MainActor static func attributed(_ text: String, theme: Theme, codeSize: CGFloat = 11.5) -> AttributedString {
        let key = "\(theme.id.rawValue)|\(codeSize)|\(text)" as NSString
        if let box = inlineCache.object(forKey: key) { return box.text }
        let parsed = parse(text, theme: theme, codeSize: codeSize)
        inlineCache.setObject(InlineBox(parsed), forKey: key)
        return parsed
    }

    private static func parse(_ text: String, theme: Theme, codeSize: CGFloat) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var attributed = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        for run in attributed.runs where run.inlinePresentationIntent?.contains(.code) == true {
            attributed[run.range].font = .dante(size: codeSize, design: .monospaced)
            attributed[run.range].foregroundColor = theme.accent.color
        }
        return attributed
    }

    enum Block: Equatable {
        case paragraph(String)
        case heading(String)
        case code(String, language: String?)
    }

    static func blocks(in text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var code: [String]?
        var language: String?

        func flushParagraph() {
            let joined = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { blocks.append(.paragraph(joined)) }
            paragraph = []
        }

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(lines.joined(separator: "\n"), language: language))
                    code = nil
                } else {
                    flushParagraph()
                    let tag = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
                    language = tag.isEmpty ? nil : tag
                    code = []
                }
            } else if code != nil {
                code?.append(line)
            } else if trimmed.hasPrefix("#") {
                flushParagraph()
                blocks.append(.heading(String(trimmed.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if trimmed.isEmpty {
                flushParagraph()
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                let indent = line.prefix { $0 == " " }
                paragraph.append(indent + "•  " + trimmed.dropFirst(2))
            } else {
                paragraph.append(line)
            }
        }
        // An unclosed fence while streaming still shows as code.
        if let lines = code { blocks.append(.code(lines.joined(separator: "\n"), language: language)) }
        flushParagraph()
        return blocks
    }
}
