import SwiftUI

/// Shown when the local database cannot be opened. Explains the problem
/// without deleting anything.
struct DataStoreErrorView: View {
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't open your data", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Your data is still on this iPhone and has not been changed. Restart the app to try again.")
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .preferredColorScheme(.dark)
    }
}

#if DEBUG
#Preview {
    DataStoreErrorView(message: "The model configuration used to open the store is incompatible.")
}
#endif
