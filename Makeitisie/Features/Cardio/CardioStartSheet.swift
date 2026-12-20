import MakeitisieCore
import SwiftUI

/// Second tap of "type → Start": settings are already filled in from the
/// last session of the type, so Start is usually all that's needed.
struct CardioStartSheet: View {
    @State private var viewModel: CardioStartViewModel
    @Environment(\.dismiss) private var dismiss
    private let onStarted: () -> Void

    init(type: CardioType, cardio: CardioService, onStarted: @escaping () -> Void) {
        _viewModel = State(initialValue: CardioStartViewModel(type: type, cardio: cardio))
        self.onStarted = onStarted
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    if viewModel.suggestsZone2 {
                        Zone2Notice()
                    }

                    if viewModel.usesIntervals {
                        CardioSection(title: "Intervals") {
                            IntervalPlanSteppers(plan: $viewModel.intervalPlan)
                        }
                    }

                    if viewModel.hasMachineSettings {
                        CardioSection(title: "Machine") {
                            MachineSettingsSteppers(
                                type: viewModel.type,
                                unit: viewModel.distanceUnit,
                                machine: $viewModel.machine
                            )
                        }
                    }

                    Text(footnote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Theme.Spacing.m)
            }
            .background(Theme.Palette.screenBackground)
            .safeAreaInset(edge: .bottom) {
                Button {
                    if viewModel.start() {
                        onStarted()
                        dismiss()
                    }
                } label: {
                    Label("Start", systemImage: "play.fill")
                }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
                .background(.bar)
            }
            .navigationTitle(viewModel.type.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Label(viewModel.type.displayName, systemImage: viewModel.type.symbol)
                        .labelStyle(.titleAndIcon)
                        .font(.headline)
                }
            }
            .errorAlert($viewModel.errorAlert)
            .sensoryFeedback(.success, trigger: viewModel.startedCount)
        }
        .presentationDetents(detents)
    }

    /// Steppers need the full height; a plain timer start fits in half.
    private var detents: Set<PresentationDetent> {
        viewModel.usesIntervals || viewModel.hasMachineSettings ? [.large] : [.medium]
    }

    private var footnote: String {
        let base = "Add distance, heart rate and how hard it felt when you finish."
        return viewModel.usesIntervals
            ? "You'll get a haptic at each change while the app is open, and a notification while the phone is locked. \(base)"
            : base
    }
}
