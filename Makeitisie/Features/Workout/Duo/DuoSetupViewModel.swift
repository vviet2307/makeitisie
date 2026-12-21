import Foundation
import MakeitisieCore
import Observation
import SwiftData

/// Lists, adds and edits Duo partners for the partner picker.
@MainActor
@Observable
final class DuoSetupViewModel {
    private(set) var partners: [Partner] = []
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var newName = ""
    var newKeepsHistory = true
    var errorAlert = ErrorAlert()

    private let repository: PartnerRepository

    init(repository: PartnerRepository) {
        self.repository = repository
    }

    func load() {
        do {
            partners = try repository.all()
        } catch {
            errorAlert.show(error)
        }
    }

    var canAdd: Bool {
        PartnerNameRules.validated(newName) != nil
    }

    /// "Save Alex's progress", or a generic title before a name is typed.
    var keepsHistoryTitle: String {
        guard let name = PartnerNameRules.validated(newName) else { return "Save their progress" }
        return "Save \(name)'s progress"
    }

    /// - Returns: The new partner, or `nil` after showing why it failed.
    func addPartner() -> Partner? {
        do {
            let partner = try repository.create(name: newName, keepsHistory: newKeepsHistory)
            newName = ""
            load()
            return partner
        } catch {
            errorAlert.show(error)
            return nil
        }
    }

    func toggleKeepsHistory(for partner: Partner) {
        do {
            try repository.setKeepsHistory(!partner.keepsHistory, for: partner)
        } catch {
            errorAlert.show(error)
        }
    }

    func delete(_ partner: Partner) {
        do {
            try repository.delete(partner)
            deletedCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }
}
