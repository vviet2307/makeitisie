import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Reordering")
struct ReorderingTests {
    private let letters = ["a", "b", "c", "d"]

    @Test("Matches SwiftUI onMove semantics", arguments: [
        (IndexSet(integer: 0), 2, ["b", "a", "c", "d"]),
        (IndexSet(integer: 3), 0, ["d", "a", "b", "c"]),
        (IndexSet(integer: 1), 4, ["a", "c", "d", "b"]),
        (IndexSet([0, 2]), 4, ["b", "d", "a", "c"]),
        (IndexSet(integer: 2), 2, ["a", "b", "c", "d"]),
    ])
    func moves(source: IndexSet, destination: Int, expected: [String]) {
        #expect(letters.moving(fromOffsets: source, toOffset: destination) == expected)
    }

    @Test("Invalid offsets are ignored and destinations clamped")
    func invalid() {
        #expect(letters.moving(fromOffsets: IndexSet(integer: 9), toOffset: 0) == letters)
        #expect(letters.moving(fromOffsets: IndexSet(), toOffset: 1) == letters)
        #expect(letters.moving(fromOffsets: IndexSet(integer: 0), toOffset: 99) == ["b", "c", "d", "a"])
        #expect(letters.moving(fromOffsets: IndexSet(integer: 3), toOffset: -5) == ["d", "a", "b", "c"])
    }
}
