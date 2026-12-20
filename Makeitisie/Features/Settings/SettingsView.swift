import MakeitisieCore
import SwiftUI
import UIKit

/// App settings available so far: appearance, units, training defaults and
/// the rest alert. Rest ranges, cardio, nutrition and reminder settings join
/// in their phases.
struct SettingsView: View {
    @State private var viewModel: SettingsViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    init(services: AppServices) {
        _viewModel = State(initialValue: SettingsViewModel(repository: services.settings, restTimer: services.restTimer))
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
            } header: {
                Text("Training")
            } footer: {
                Text("Increments apply to new exercises and to imported programs that don't set their own. Each exercise can still use its own increment, including 1.25 kg micro-plates.")
            }

            Section {
                Toggle("Rest alerts", isOn: $viewModel.restAlertsEnabled)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                if viewModel.isRestAlertBlocked {
                    Button {
                        openNotificationSettings()
                    } label: {
                        Label("Allow notifications in iOS Settings", systemImage: "bell.slash")
                    }
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                }
            } header: {
                Text("Rest timer")
            } footer: {
                Text("Notifies you when the rest target is reached, and gently again if the rest runs past the range maximum, even with the phone locked. The Lock Screen and Dynamic Island timer can be turned off in iOS Settings › Makeitisie › Live Activities.")
            }

            Section("About") {
                LabeledContent("Version", value: Self.appVersion)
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

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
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
