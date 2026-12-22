import MakeitisieCore
import SwiftUI
import UIKit

/// App settings: appearance, units, training defaults, planned gym days,
/// the gym and protein reminders, the rest alert, cardio calories and backups.
struct SettingsView: View {
    @State private var viewModel: SettingsViewModel
    private let services: AppServices
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    init(services: AppServices) {
        _viewModel = State(initialValue: SettingsViewModel(
            repository: services.settings,
            restTimer: services.restTimer,
            proteinReminder: services.proteinReminder,
            gymReminder: services.gymReminder
        ))
        self.services = services
    }

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Appearance", selection: $viewModel.appearance) {
                    ForEach(AppearancePreference.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .listRowInsets(EdgeInsets(top: Theme.Spacing.s, leading: Theme.Spacing.m, bottom: Theme.Spacing.s, trailing: Theme.Spacing.m))
            }

            Section {
                Picker("Units", selection: $viewModel.weightUnit) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
            } header: {
                Text("Units")
            } footer: {
                Text("Weights are stored in kilograms, so switching units never changes your history.")
            }

            Section {
                incrementPicker("Weight stepper", selection: $viewModel.weightStep)
                incrementPicker("Upper body & isolation", selection: $viewModel.upperBodyIncrement)
                incrementPicker("Lower-body compounds", selection: $viewModel.lowerBodyCompoundIncrement)
                Stepper(value: $viewModel.weeklyGymTarget, in: SettingsViewModel.weeklyGymTargetRange) {
                    LabeledContent("Gym days per week", value: "\(viewModel.weeklyGymTarget)")
                }
                .frame(minHeight: Theme.Size.minimumTapTarget)
                WeekdayPicker(selection: viewModel.plannedWeekdays) { weekday in
                    viewModel.togglePlannedWeekday(weekday)
                }
            } header: {
                Text("Training")
            } footer: {
                Text("Increments apply to new exercises and to imported programs that don't set their own. Each exercise can still use its own increment, including 1.25 kg micro-plates. A planned day without training or a rest mark shows as missed in Progress.")
            }

            Section {
                Toggle("Gym reminder", isOn: $viewModel.gymReminderEnabled)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                if viewModel.gymReminderEnabled {
                    DatePicker("Time", selection: $viewModel.gymReminderTime, displayedComponents: .hourAndMinute)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                }
                if viewModel.isGymReminderBlocked {
                    allowNotificationsButton
                }
            } header: {
                Text("Gym reminder")
            } footer: {
                Text("On your planned days, until you've trained or marked the day as rest.")
            }

            Section {
                Toggle("Rest alerts", isOn: $viewModel.restAlertsEnabled)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                if viewModel.isRestAlertBlocked {
                    allowNotificationsButton
                }
            } header: {
                Text("Rest timer")
            } footer: {
                Text("Notifies you when the rest target is reached, and gently again if the rest runs past the range maximum, even with the phone locked. The Lock Screen and Dynamic Island timer can be turned off in iOS Settings › Makeitisie › Live Activities.")
            }

            Section {
                Toggle("Protein reminder", isOn: $viewModel.proteinReminderEnabled)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                if viewModel.proteinReminderEnabled {
                    DatePicker("Time", selection: $viewModel.proteinReminderTime, displayedComponents: .hourAndMinute)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                }
                if viewModel.isProteinReminderBlocked {
                    allowNotificationsButton
                }
            } header: {
                Text("Nutrition")
            } footer: {
                Text("Only when you're short: \"You still need 45 g protein today.\" Nothing is sent once you hit your protein target.")
            }

            Section {
                Picker("Add back to calorie target", selection: $viewModel.cardioKcalAddBack) {
                    ForEach(CardioKcalAddBack.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .frame(minHeight: Theme.Size.minimumTapTarget)
                Stepper(
                    value: $viewModel.weeklyCardioTargetMinutes,
                    in: SettingsViewModel.weeklyCardioTargetRange,
                    step: SettingsViewModel.weeklyCardioTargetStep
                ) {
                    LabeledContent("Weekly cardio goal", value: "\(viewModel.weeklyCardioTargetMinutes) min")
                }
                .frame(minHeight: Theme.Size.minimumTapTarget)
            } header: {
                Text("Cardio")
            } footer: {
                Text("Cardio calories are kept apart from your calorie target unless you add a share back. Calorie-burn estimates are often off by 20–40 %, so adding back 0–50 % is safer when cutting. Protein never changes.")
            }

            BackupSection(services: services)

            Section("About") {
                LabeledContent("Version", value: AppVersion.current)
                Label("All data stays on this iPhone. No account, no cloud.", systemImage: "lock.iphone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
        .task { await viewModel.loadNotificationPermission() }
        .onChange(of: scenePhase) { _, phase in
            // The user may have changed the permission in iOS Settings.
            guard phase == .active else { return }
            Task { await viewModel.loadNotificationPermission() }
        }
    }

    private var allowNotificationsButton: some View {
        Button {
            openNotificationSettings()
        } label: {
            Label("Allow notifications in iOS Settings", systemImage: "bell.slash")
        }
        .frame(minHeight: Theme.Size.minimumTapTarget)
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(url)
    }

    private func incrementPicker(_ title: String, selection: Binding<Double>) -> some View {
        Picker(title, selection: selection) {
            ForEach(viewModel.incrementOptions, id: \.self) { option in
                Text(viewModel.label(forIncrement: option)).tag(option)
            }
        }
        .frame(minHeight: Theme.Size.minimumTapTarget)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        SettingsView(services: preview.services)
    }
}
#endif
