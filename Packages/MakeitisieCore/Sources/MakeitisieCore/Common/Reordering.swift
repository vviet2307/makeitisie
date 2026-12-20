import Foundation

extension Array {
    /// Returns the array with the elements at `source` moved to `destination`,
    /// using the same semantics as SwiftUI's `onMove`: `destination` is an
    /// offset in the original array, before the moved elements are removed.
    /// Out-of-range offsets are ignored and the destination is clamped.
    public func moving(fromOffsets source: IndexSet, toOffset destination: Int) -> [Element] {
        let validSource = source.filter { indices.contains($0) }
        guard !validSource.isEmpty else { return self }
        let moved = validSource.map { self[$0] }
        var remaining = enumerated()
            .filter { !validSource.contains($0.offset) }
            .map(\.element)
        let removedBeforeDestination = validSource.filter { $0 < destination }.count
        let insertionIndex = Swift.min(Swift.max(destination - removedBeforeDestination, 0), remaining.count)
        remaining.insert(contentsOf: moved, at: insertionIndex)
        return remaining
    }
}
