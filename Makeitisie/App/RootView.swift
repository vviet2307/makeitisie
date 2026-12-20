import MakeitisieCore
import SwiftUI

/// The three-tab shell: Workout, Progress, Nutrition.
struct RootView: View {
    /// Named `AppTab` to avoid clashing with SwiftUI's own `Tab` type (iOS 18).
    enum AppTab: Hashable {
        case workout
        case progress
        case nutrition
    }

    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase
    /// Observed directly so appearance and unit changes apply app-wide at once.
    let settings: UserSettings

    @State private var selection: AppTab = .workout

    var body: some View {
        TabView(selection: $selection) {
            WorkoutTabView(services: services)
                .tabItem { Label("Workout", systemImage: "dumbbell.fill") }
                .tag(AppTab.workout)

            ProgressTabView(services: services)
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)

            NutritionTabView(services: services)
                .tabItem { Label("Nutrition", systemImage: "fork.knife") }
                .tag(AppTab.nutrition)
        }
        .preferredColorScheme(settings.appearance.colorScheme)
        .onChange(of: scenePhase) { _, phase in
            // A new day, food logged before the app was last closed, or an
            // interval phase that changed while the app was suspended.
            if phase == .active {
                services.proteinReminder.refresh()
                services.cardioCoordinator.refresh()
            }
        }
    }
}

extension AppearancePreference {
    /// `nil` follows the system setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return RootView(settings: preview.settings)
        .environment(preview.services)
        .modelContainer(preview.container)
}
#endif
