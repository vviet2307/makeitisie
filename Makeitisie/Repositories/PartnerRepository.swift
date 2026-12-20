import Foundation
import MakeitisieCore
import SwiftData

enum PartnerError: LocalizedError, Equatable {
    case invalidName
    case duplicateName(String)
    case inActiveWorkout(String)

    var errorDescription: String? {
        switch self {
        case .invalidName:
            PartnerNameRules.requirement
        case let .duplicateName(name):
            "You already have a partner called \(name)."
        case let .inActiveWorkout(name):
            "\(name) is in the workout in progress."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .inActiveWorkout: "Turn off Duo mode first."
        default: nil
        }
    }
}

/// Duo partners: a name, and whether their sets are saved to their own
/// progress history.
@MainActor
final class PartnerRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// Every partner, by name.
    func all() throws -> [Partner] {
        try context.fetch(FetchDescriptor<Partner>())
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    func create(name rawName: String, keepsHistory: Bool, now: Date = .now) throws -> Partner {
        guard let name = PartnerNameRules.validated(rawName) else { throw PartnerError.invalidName }
        let key = ExerciseNameKey.make(name)
        if let existing = try all().first(where: { ExerciseNameKey.make($0.name) == key }) {
            throw PartnerError.duplicateName(existing.name)
        }
        return try context.saveChanges {
            let partner = Partner(name: name, keepsHistory: keepsHistory, createdAt: now)
            context.insert(partner)
            return partner
        }
    }

    /// Only affects sets logged from now on.
    func setKeepsHistory(_ keepsHistory: Bool, for partner: Partner) throws {
        guard partner.keepsHistory != keepsHistory else { return }
        try context.saveChanges { partner.keepsHistory = keepsHistory }
    }

    /// Deletes the profile. Past sessions keep the partner's sets, unlinked.
    func delete(_ partner: Partner) throws {
        if partner.sessions.contains(where: { $0.isDuo && !$0.isFinished }) {
            throw PartnerError.inActiveWorkout(partner.name)
        }
        try context.saveChanges { context.delete(partner) }
    }
}
