import SwiftUI

/// Tab 2. Attendance, per-exercise progress, cardio progress and body weight
/// land here in the Progress phase.
struct ProgressTabView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No progress yet",
                systemImage: "chart.line.uptrend.xyaxis",
                description: Text("Finish your first workout to start your attendance streak, strength charts and PRs.")
            )
            .navigationTitle("Progress")
        }
    }
}

#Preview {
    ProgressTabView()
}
