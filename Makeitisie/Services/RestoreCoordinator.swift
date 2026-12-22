import Foundation
import MakeitisieCore
import Observation

/// Runs a restore with every data screen off the display.
///
/// Screens hold SwiftData models, and reading a deleted model crashes. So
/// `RootView` replaces the tabs while `isRestoring` is true and builds them
/// again from the restored data.
@MainActor
@Observable
final class RestoreCoordinator {
    private(set) var isRestoring = false
    /// What happened, for `RootView`'s alert.
    var outcome: RestoreOutcome?

    private let backup: BackupService
    /// Brings timers, Live Activities and reminders in step with the data.
    @ObservationIgnored var onRestored: (() -> Void)?

    init(backup: BackupService) {
        self.backup = backup
    }

    func restore(_ document: BackupDocument) async {
        guard !isRestoring else { return }
        isRestoring = true
        // Long enough for the sheets and tabs to leave the screen.
        try? await Task.sleep(for: .milliseconds(600))
        do {
            try backup.restore(document)
            onRestored?()
            outcome = .restored(document.contentsDescription)
        } catch {
            var alert = ErrorAlert()
            alert.show(error)
            outcome = .failed(alert.message ?? error.localizedDescription)
        }
        isRestoring = false
    }
}

enum RestoreOutcome: Equatable {
    case restored(String)
    case failed(String)

    var title: String {
        switch self {
        case .restored: "Backup restored"
        case .failed: "Couldn't restore the backup"
        }
    }

    var message: String {
        switch self {
        case let .restored(contents): "\(contents)."
        case let .failed(message): message
        }
    }
}
