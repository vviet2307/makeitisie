import Foundation
import MakeitisieCore
import Observation

/// The rest-target suggestions shown in the workout summary. Each is
/// accepted or dismissed by the user; nothing changes on its own.
@MainActor
@Observable
final class RestSuggestionsModel {
    private(set) var pending: [PendingRestSuggestion]
    /// "Squat: target is now 3:15", for suggestions accepted here.
    private(set) var confirmations: [String] = []
    var errorAlert = ErrorAlert()

    private let service: RestSuggestionService

    init(pending: [PendingRestSuggestion], service: RestSuggestionService) {
        self.pending = pending
        self.service = service
    }

    var isEmpty: Bool {
        pending.isEmpty && confirmations.isEmpty
    }

    func accept(_ item: PendingRestSuggestion) {
        do {
            try service.accept(item)
            pending.removeAll { $0.id == item.id }
            let suggestion = item.suggestion
            confirmations.append("\(suggestion.exerciseName): target is now \(DurationFormatting.clock(suggestion.suggestedTarget))")
        } catch {
            errorAlert.show(error)
        }
    }

    func dismiss(_ item: PendingRestSuggestion) {
        service.dismiss(item)
        pending.removeAll { $0.id == item.id }
    }
}
