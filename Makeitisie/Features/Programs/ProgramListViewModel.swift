import Foundation
import Observation

@MainActor
@Observable
final class ProgramListViewModel {
    private(set) var programs: [Program] = []
    private(set) var hasLoaded = false
    /// Incremented on successful activation; drives haptic feedback.
    private(set) var activationCount = 0
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var errorAlert = ErrorAlert()

    private let repository: ProgramRepository

    init(repository: ProgramRepository) {
        self.repository = repository
    }

    func load() {
        do {
            programs = try repository.allPrograms()
        } catch {
            errorAlert.show(error)
        }
        hasLoaded = true
    }

    func activate(_ program: Program) {
        do {
            try repository.setActive(program)
            activationCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }

    func delete(_ program: Program) {
        do {
            try repository.delete(program)
            deletedCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }
}
