import Foundation
import SwiftData

extension ModelContext {
    /// Runs `changes` and saves them as one unit. If `changes` or the save
    /// throws, every unsaved change in the context is rolled back, so a failed
    /// edit never leaves half-applied state behind.
    func saveChanges<Value>(_ changes: () throws -> Value) throws -> Value {
        do {
            let result = try changes()
            try save()
            return result
        } catch {
            rollback()
            throw error
        }
    }
}

/// Models whose siblings are ordered by an explicit `order` index
/// (SwiftData to-many relationships are unordered).
protocol OrderedModel: AnyObject {
    var order: Int { get set }
}

extension ProgramDay: OrderedModel {}
extension PlannedExercise: OrderedModel {}
extension SessionExercise: OrderedModel {}

extension Array where Element: OrderedModel {
    /// Writes 0, 1, 2… into `order`, following the array's order.
    func renumber() {
        for (index, element) in enumerated() where element.order != index {
            element.order = index
        }
    }
}
