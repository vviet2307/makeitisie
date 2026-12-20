import SwiftUI

/// Tab 3. Remaining calories, protein and fat, quick add and saved foods land
/// here in the Nutrition phase.
struct NutritionTabView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Nutrition",
                systemImage: "fork.knife",
                description: Text("Calories left, protein to go and fat left for today will show here.")
            )
            .navigationTitle("Nutrition")
        }
    }
}

#Preview {
    NutritionTabView()
}
