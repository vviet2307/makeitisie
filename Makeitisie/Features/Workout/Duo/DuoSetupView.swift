import MakeitisieCore
import SwiftData
import SwiftUI

/// Picks the training partner for Duo mode, or adds one (a name only).
/// Choosing a partner turns Duo mode on for the workout in progress.
struct DuoSetupView: View {
    /// The workout's current partner, marked with a checkmark.
    let currentPartnerID: PersistentIdentifier?
    let onChoose: (Partner) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: DuoSetupViewModel
    @FocusState private var isNameFocused: Bool

    init(services: AppServices, currentPartnerID: PersistentIdentifier?, onChoose: @escaping (Partner) -> Void) {
        self.currentPartnerID = currentPartnerID
        self.onChoose = onChoose
        _viewModel = State(initialValue: DuoSetupViewModel(repository: services.partners))
    }

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.partners.isEmpty {
                    Section {
                        ForEach(viewModel.partners) { partner in
                            partnerRow(partner)
                        }
                    } header: {
                        Text("Partners")
                    } footer: {
                        Text("Swipe a partner to change whether their sets are saved, or to delete them.")
                    }
                }

                Section {
                    TextField("Name", text: $viewModel.newName)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                        .focused($isNameFocused)
                        .onSubmit(addAndChoose)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                    Toggle(viewModel.keepsHistoryTitle, isOn: $viewModel.newKeepsHistory)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                    Button(action: addAndChoose) {
                        Label("Add and train together", systemImage: "person.badge.plus")
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                    }
                    .disabled(!viewModel.canAdd)
                } header: {
                    Text("New partner")
                } footer: {
                    Text("Their weights and reps are logged next to yours and never change your numbers. Saved progress gives them their own history.")
                }
            }
            .navigationTitle("Train with a partner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .haptic(.delete, trigger: viewModel.deletedCount)
            .errorAlert($viewModel.errorAlert)
            .onAppear {
                viewModel.load()
                isNameFocused = viewModel.partners.isEmpty
            }
        }
    }

    private func partnerRow(_ partner: Partner) -> some View {
        Button {
            choose(partner)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(partner.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(partner.keepsHistory ? "Progress saved" : "Progress not saved")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if partner.persistentModelID == currentPartnerID {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.Palette.partner)
                        .accessibilityLabel("Current partner")
                }
            }
            .frame(minHeight: Theme.Size.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                viewModel.delete(partner)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                viewModel.toggleKeepsHistory(for: partner)
            } label: {
                Label(partner.keepsHistory ? "Don't save" : "Save progress", systemImage: "tray.and.arrow.down")
            }
            .tint(Theme.Palette.partner)
        }
    }

    private func addAndChoose() {
        guard viewModel.canAdd, let partner = viewModel.addPartner() else { return }
        choose(partner)
    }

    private func choose(_ partner: Partner) {
        onChoose(partner)
        dismiss()
    }
}
