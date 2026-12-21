import SwiftUI

/// Presentation state for a simple error alert, kept in view models.
///
/// `isPresented` is a settable computed property so views can bind to it with
/// `$viewModel.errorAlert.isPresented` without hand-written `Binding` closures.
struct ErrorAlert: Equatable {
    var message: String?

    var isPresented: Bool {
        get { message != nil }
        set { if !newValue { message = nil } }
    }

    /// Shows the error's description and, when present, its recovery suggestion.
    mutating func show(_ error: any Error) {
        let localized = error as? any LocalizedError
        let parts = [localized?.errorDescription ?? error.localizedDescription, localized?.recoverySuggestion]
        message = parts.compactMap { $0 }.joined(separator: "\n\n")
    }
}

extension View {
    /// The standard error alert, with the error haptic as it appears.
    func errorAlert(_ alert: Binding<ErrorAlert>) -> some View {
        self.alert("Something went wrong", isPresented: alert.isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alert.wrappedValue.message ?? "")
        }
        .haptic(.error, trigger: alert.wrappedValue.isPresented) { wasShown, isShown in
            Haptic.turnedOn(wasShown, isShown)
        }
    }
}
