import MakeitisieCore
import SwiftUI
import UIKit

/// The running cardio session: a big clock (or the interval phase with its
/// countdown), machine settings and End. The screen stays awake while it is
/// open; a haptic marks each interval change.
struct LiveCardioView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: LiveCardioViewModel
    @State private var finishingSession: CardioSession?
    @State private var isConfirmingDiscard = false

    private let services: AppServices

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: LiveCardioViewModel(services: services))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                TimelineView(.periodic(from: viewModel.startedAt, by: 1)) { context in
                    LiveCardioClock(display: viewModel.display(at: context.date))
                }

                if !viewModel.type.settings.isEmpty {
                    CardioSection(title: "Machine") {
                        MachineSettingsSteppers(
                            type: viewModel.type,
                            unit: viewModel.distanceUnit,
                            machine: $viewModel.machine
                        )
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .background(Theme.Palette.screenBackground)
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        isConfirmingDiscard = true
                    } label: {
                        Label("Discard session", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                finishingSession = viewModel.prepareToFinish()
            } label: {
                Label("End session", systemImage: "stop.fill")
            }
            .buttonStyle(.primary)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .background(.bar)
        }
        .sheet(item: $finishingSession, onDismiss: {
            if viewModel.isEnded { dismiss() }
        }) { session in
            CardioFinishSheet(mode: .finish(session), services: services) {
                viewModel.sessionEnded()
            }
        }
        .confirmationDialog("Discard session?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Discard session", role: .destructive) {
                if viewModel.discard() {
                    Haptic.delete.play()
                    dismiss()
                }
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("The session is deleted and doesn't count as a cardio day.")
        }
        .errorAlert($viewModel.errorAlert)
        .haptic(trigger: viewModel.phaseCue) { _, cue in
            Self.haptic(for: cue)
        }
        .task(id: viewModel.startedAt) {
            await followPhases()
        }
        .onAppear {
            viewModel.load()
            if viewModel.isEnded {
                dismiss()
            }
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            viewModel.flushPendingSave()
        }
    }

    /// A strong cue for work, a soft one for rest, success when the
    /// intervals are done.
    nonisolated private static func haptic(for cue: PhaseCue) -> Haptic? {
        switch cue.kind {
        case .work: .strongCue
        case .rest: .softCue
        case nil: .success
        }
    }

    /// Sleeps until each interval change while the screen is open.
    private func followPhases() async {
        while !Task.isCancelled {
            guard let next = viewModel.nextPhaseChange(after: .now) else { return }
            let delay = max(0, next.timeIntervalSinceNow)
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            viewModel.phaseDidChange()
        }
    }
}

/// Elapsed time, or the interval phase: name, round, countdown and progress.
private struct LiveCardioClock: View {
    let display: LiveCardioDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            if let phase = display.phase {
                PhaseCard(phase: phase)
                elapsedRow
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text("Elapsed")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Text(display.elapsed)
                        .font(.system(size: 76, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Elapsed")
                .accessibilityValue(display.elapsed)

                if display.isIntervalsDone {
                    Label("Intervals done. Cool down, then end the session.", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.Palette.completed)
                        .card()
                }
            }
        }
    }

    private var elapsedRow: some View {
        LabeledContent("Elapsed") {
            Text(display.elapsed)
                .monospacedDigit()
        }
        .font(.headline)
        .card()
    }
}

/// "WORK · Round 2 of 8", a big countdown, a progress bar and what's next.
private struct PhaseCard: View {
    let phase: LiveCardioDisplay.Phase

    private var tint: Color {
        phase.kind == .work ? Theme.Palette.cardioWork : Theme.Palette.cardioRest
    }

    private var icon: String {
        phase.kind == .work ? "flame.fill" : "wind"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            AdaptiveStack {
                Label(phase.kind.title, systemImage: icon)
                    .font(.title2.bold())
                    .foregroundStyle(tint)
                    .textCase(.uppercase)
                Spacer(minLength: Theme.Spacing.xs)
                Text("Round \(phase.round) of \(phase.rounds)")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Text(phase.remaining)
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .center)
            ProgressView(value: phase.progress)
                .tint(tint)
            Text(phase.next)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .card()
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(tint, lineWidth: 2)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(phase.kind.title), round \(phase.round) of \(phase.rounds)")
        .accessibilityValue("\(phase.remaining) left. \(phase.next)")
    }
}
