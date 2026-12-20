import Foundation

/// Cleans up program JSON pasted from chats, notes or emails.
///
/// AI assistants usually wrap JSON in Markdown fences and surround it with
/// prose, and some apps turn straight quotes into typographic ones. This keeps
/// "copy from chat, paste into the app" working without manual editing.
public enum PastedJSONSanitizer {
    private static let typographicDoubleQuotes: Set<Character> = ["\u{201C}", "\u{201D}", "\u{201E}", "\u{201F}", "\u{2033}"]

    /// Returns the most likely JSON object inside `text`:
    /// the first fenced code block containing an object (or else the first
    /// non-empty fenced block), otherwise the span from the first `{` to the
    /// last `}`.
    public static func extractJSON(from text: String) -> String {
        var candidate = text
        if candidate.first == "\u{FEFF}" {
            candidate.removeFirst()
        }
        let blocks = fencedBlocks(in: candidate)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if let block = blocks.first(where: { $0.first == "{" }) ?? blocks.first {
            candidate = block
        }
        candidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)

        if candidate.first != "{",
           let start = candidate.firstIndex(of: "{"),
           let end = candidate.lastIndex(of: "}"),
           start < end {
            candidate = String(candidate[start...end])
        }
        return candidate
    }

    public static func containsTypographicQuotes(_ text: String) -> Bool {
        text.contains { typographicDoubleQuotes.contains($0) }
    }

    public static func replacingTypographicQuotes(in text: String) -> String {
        String(text.map { typographicDoubleQuotes.contains($0) ? "\"" : $0 })
    }

    /// Bodies of Markdown code fences. A fence is a line that starts with
    /// three backticks (after indentation), so inline mentions such as
    /// "reply in a ```json block" in prose are not mistaken for fences.
    /// An unterminated final fence still yields its body.
    private static func fencedBlocks(in text: String) -> [String] {
        var blocks: [String] = []
        var openBlock: [Substring]?
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let isFence = line.drop { $0 == " " || $0 == "\t" }.hasPrefix("```")
            if isFence {
                if let body = openBlock {
                    blocks.append(body.joined(separator: "\n"))
                    openBlock = nil
                } else {
                    openBlock = []
                }
            } else if openBlock != nil {
                openBlock?.append(line)
            }
        }
        if let body = openBlock {
            blocks.append(body.joined(separator: "\n"))
        }
        return blocks
    }
}
