import Foundation
import Testing
@testable import MakeitisieCore

@Suite("PastedJSONSanitizer")
struct PastedJSONSanitizerTests {
    @Test("Plain JSON is returned trimmed")
    func plain() {
        #expect(PastedJSONSanitizer.extractJSON(from: "  \n{\"a\": 1}\n ") == "{\"a\": 1}")
    }

    @Test("A byte-order mark is removed")
    func byteOrderMark() {
        #expect(PastedJSONSanitizer.extractJSON(from: "\u{FEFF}{\"a\": 1}") == "{\"a\": 1}")
    }

    @Test("Markdown fences with a language tag are unwrapped")
    func fenced() {
        let text = "Sure!\n```json\n{\"a\": 1}\n```\nEnjoy."
        #expect(PastedJSONSanitizer.extractJSON(from: text) == "{\"a\": 1}")
    }

    @Test("Windows line endings inside fences are handled")
    func fencedCRLF() {
        let text = "```json\r\n{\"a\": 1}\r\n```"
        #expect(PastedJSONSanitizer.extractJSON(from: text) == "{\"a\": 1}")
    }

    @Test("An unterminated fence still yields its body")
    func unterminatedFence() {
        #expect(PastedJSONSanitizer.extractJSON(from: "```\n{\"a\": 1}") == "{\"a\": 1}")
    }

    @Test("Inline backticks in prose are not treated as a fence")
    func inlineBackticks() {
        let text = "Reply in one ```json block, like this:\n```json\n{\"a\": 1}\n```"
        #expect(PastedJSONSanitizer.extractJSON(from: text) == "{\"a\": 1}")
    }

    @Test("The fenced block containing an object wins over other code blocks")
    func prefersObjectBlock() {
        let text = "```\nnpm install\n```\nThen:\n```json\n{\"a\": 1}\n```"
        #expect(PastedJSONSanitizer.extractJSON(from: text) == "{\"a\": 1}")
    }

    @Test("A single-line fence falls back to brace extraction")
    func singleLineFence() {
        #expect(PastedJSONSanitizer.extractJSON(from: "```json{\"a\": 1}```") == "{\"a\": 1}")
    }

    @Test("Surrounding prose without fences is stripped")
    func prose() {
        let text = "Here you go: {\"a\": {\"b\": 2}} hope it helps"
        #expect(PastedJSONSanitizer.extractJSON(from: text) == "{\"a\": {\"b\": 2}}")
    }

    @Test("Typographic quotes are detected and replaced")
    func quotes() {
        let text = "{\u{201C}a\u{201D}: 1}"
        #expect(PastedJSONSanitizer.containsTypographicQuotes(text))
        #expect(PastedJSONSanitizer.replacingTypographicQuotes(in: text) == "{\"a\": 1}")
        #expect(!PastedJSONSanitizer.containsTypographicQuotes("{\"a\": 1}"))
    }
}
