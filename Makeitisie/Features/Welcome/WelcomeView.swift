import MakeitisieCore
import SwiftUI

/// First launch: what the app does, then the three choices that shape it
/// (units, planned days, a reminder). Everything has a default and can be
/// changed in Settings, so it's never more than two taps.
struct WelcomeView: View {
    @State private var settings: SettingsViewModel
    @State private var backup: BackupViewModel
    @State private var isSettingUp = false
    private let welcome: WelcomeStore
    @Environment(\.dismiss) private var dismiss

    init(services: AppServices) {
        welcome = services.welcome
        _settings = State(initialValue: SettingsViewModel(
            repository: services.settings,
            restTimer: services.restTimer,
            proteinReminder: services.proteinReminder,
            gymReminder: services.gymReminder
        ))
        _backup = State(initialValue: BackupViewModel(services: services))
    }

    var body: some View {
        NavigationStack {
            introduction
                .navigationDestination(isPresented: $isSettingUp) { setup }
        }
        .errorAlert($settings.errorAlert)
        .onAppear { settings.load() }
        .interactiveDismissDisabled()
    }

    private var introduction: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Train. Rest. Repeat.")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Your workouts, cardio and macros in one place, on this iPhone only.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, Theme.Spacing.xl)

                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    WelcomePoint(
                        symbol: "arrow.up.right.circle.fill",
                        title: "Knows your next weight",
                        text: "Sets are filled in from last time, with a nudge up when you've earned it."
                    )
                    WelcomePoint(
                        symbol: "timer",
                        title: "Rests with you",
                        text: "The timer starts when you log a set and stays on your Lock Screen."
                    )
                    WelcomePoint(
                        symbol: "fork.knife",
                        title: "Keeps the cut honest",
                        text: "See the calories and protein you have left, one tap per food."
                    )
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.Palette.screenBackground)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Theme.Spacing.xs) {
                Button("Get started") { isSettingUp = true }
                    .buttonStyle(.primary)
                RestoreBackupButton(viewModel: backup, title: "I have a backup")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Theme.Size.minimumTapTarget)
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.s)
            .background(.bar)
        }
    }

    private var setup: some View {
        Form {
            Section("Units") {
                Picker("Units", selection: $settings.weightUnit) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Section {
                WeekdayPicker(selection: settings.plannedWeekdays) { settings.togglePlannedWeekday($0) }
            } header: {
                Text("When do you train?")
            } footer: {
                Text("Your streak only breaks when you miss one of these days.")
            }
            Section {
                Toggle("Remind me on those days", isOn: $settings.gymReminderEnabled)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                if settings.gymReminderEnabled {
                    DatePicker("Time", selection: $settings.gymReminderTime, displayedComponents: .hourAndMinute)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                }
            } footer: {
                Text("You can change all of this later in Settings.")
            }
        }
        .navigationTitle("Set up")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button("Start training") { finish() }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.vertical, Theme.Spacing.s)
                .background(.bar)
        }
    }

    private func finish() {
        settings.matchWeeklyTargetToPlannedDays()
        welcome.complete()
        Haptic.success.play()
        dismiss()
    }
}

private struct WelcomePoint: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return WelcomeView(services: preview.services)
        .preferredColorScheme(.dark)
}
#endif
