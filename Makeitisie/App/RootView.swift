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
    @State private var isWelcoming = false

    var body: some View {
        @Bindable var restore = services.restore
        Group {
            if restore.isRestoring {
                // No data screen may be on display during a restore; the
                // tabs are built again from the restored data.
                ProgressView("Restoring your backup…")
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Palette.screenBackground)
            } else {
                tabs
            }
        }
        .preferredColorScheme(settings.appearance.colorScheme)
        .alert(
            restore.outcome?.title ?? "",
            isPresented: $restore.outcome.isPresent,
            presenting: restore.outcome
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(outcome.message)
        }
        .haptic(trigger: restore.outcome) { _, outcome in
            switch outcome {
            case .restored: .success
            case .failed: .error
            case nil: nil
            }
        }
        // Here, not on the tabs: they leave the display as a restore starts.
        .onChange(of: restore.isRestoring) { _, isRestoring in
            if isRestoring { isWelcoming = false }
        }
        .onChange(of: restore.outcome) { _, outcome in
            if outcome == nil { updateWelcome() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // A new day, food logged before the app was last closed, or an
                // interval phase that changed while the app was suspended.
                services.refreshReminders()
                services.cardioCoordinator.refresh()
            case .background:
                // A workout, a rest mark or a program change since it opened.
                services.refreshReminders()
            default:
                break
            }
        }
    }

    private var tabs: some View {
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
        .onAppear { updateWelcome() }
        .fullScreenCover(isPresented: $isWelcoming) {
            WelcomeView(services: services)
        }
    }

    /// The restore's result comes first: an alert and a cover can't open
    /// together.
    private func updateWelcome() {
        isWelcoming = services.restore.outcome == nil && services.welcome.isNeeded
    }
}

private extension Optional {
    /// For alerts driven by an optional value: closing the alert clears it.
    var isPresent: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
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
