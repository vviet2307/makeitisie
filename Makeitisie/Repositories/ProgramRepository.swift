import Foundation
import SwiftData

/// Reads and mutates programs. Exactly one program is active at a time (or
/// none, after the active one is deleted).
@MainActor
final class ProgramRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// All programs: the active one first, then newest first.
    func allPrograms() throws -> [Program] {
        let descriptor = FetchDescriptor<Program>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        let programs = try context.fetch(descriptor)
        return programs.filter(\.isActive) + programs.filter { !$0.isActive }
    }

    func activeProgram() throws -> Program? {
        var descriptor = FetchDescriptor<Program>(
            predicate: #Predicate<Program> { $0.isActive == true },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<Program>())
    }

    /// Makes `program` the only active program and saves.
    func setActive(_ program: Program) throws {
        for candidate in try context.fetch(FetchDescriptor<Program>()) {
            candidate.isActive = candidate.persistentModelID == program.persistentModelID
        }
        try context.save()
    }

    /// Deletes a program with its days and planned exercises. Workout history
    /// is kept: sessions only lose their link to the deleted day.
    func delete(_ program: Program) throws {
        context.delete(program)
        try context.save()
    }

    /// Inserts a program into the store. The caller saves.
    func insert(_ program: Program) {
        context.insert(program)
    }
}
