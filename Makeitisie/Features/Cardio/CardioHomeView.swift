import MakeitisieCore
import SwiftUI

/// The Workout tab's Cardio mode. Starting takes two taps (type, then Start
/// in the sheet) or one with "Start again".
struct CardioHomeView: View {
    @Bindable var viewModel: CardioHomeViewModel
    /// Only one session runs at a time.
    let isLiftInProgress: Bool
    let onChoose: (CardioType) -> Void
    let onStartAgain: () -> Void
    let onLogPast: () -> Void

    var body: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        case let .failed(message):
            ContentUnavailableView(
                "Couldn't load cardio",
                systemImage: "exclamationmark.triangle",
                description: Text(message)
            )
        case .ready:
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            if let active = viewModel.active {
                ActiveCardioCard(active: active)
            } else if isLiftInProgress {
                LiftInProgressNote()
            } else {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    if viewModel.suggestsZone2 {
                        Zone2Notice()
                    }
                    if let quickStart = viewModel.quickStart {
                        StartAgainButton(
                            type: quickStart.type,
                            detail: viewModel.detail(for: quickStart),
                            action: onStartAgain
                        )
                    }
                    CardioTypeGrid(onChoose: onChoose)
                }
            }

            CardioWeekCard(
                thisWeek: viewModel.thisWeek,
                lastWeek: viewModel.lastWeek,
                targetMinutes: viewModel.weeklyTargetMinutes
            )

            RecentCardioSection(
                rows: viewModel.recent,
                summary: { row in viewModel.summary(for: row) },
                onDelete: { row in viewModel.deletion.present(row) }
            )

            Button(action: onLogPast) {
                Label("Log a past session", systemImage: "clock.arrow.circlepath")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
            }
            .buttonStyle(.bordered)
        }
        .confirmationDialog(
            "Delete session?",
            isPresented: $viewModel.deletion.isPresented,
            titleVisibility: .visible,
            presenting: viewModel.deletion.item
        ) { row in
            Button("Delete session", role: .destructive) {
                withAnimation { viewModel.delete(row) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { row in
            Text("\(row.type.displayName), \(row.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide))). Its calories leave that day's nutrition too.")
        }
        .errorAlert($viewModel.errorAlert)
    }
}

/// Cardio can't start while a lift workout runs.
private struct LiftInProgressNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Label("Workout in progress", systemImage: "dumbbell")
                .font(.headline)
            Text("Finish or discard it in Lift to start cardio. You can still log a past session below.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// The running session with Resume.
private struct ActiveCardioCard: View {
    let active: ActiveCardio

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Cardio in progress")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .textCase(.uppercase)
                Label(active.type.displayName, systemImage: active.type.symbol)
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: Theme.Spacing.xs) {
                    Text(active.startedAt, style: .timer)
                        .monospacedDigit()
                    if let plan = active.plan {
                        Text("·")
                        Text(plan.summary)
                            .monospacedDigit()
                    }
                }
                .font(.headline)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            NavigationLink(value: WorkoutTabView.Route.activeCardio) {
                Label("Resume", systemImage: "play.fill")
            }
            .buttonStyle(.primary)
        }
        .card()
    }
}

/// One tap: the last type with its last settings.
private struct StartAgainButton: View {
    let type: CardioType
    let detail: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "play.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start \(type.displayName) again")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let detail {
                        Text(detail)
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .opacity(0.8)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Spacing.m)
        }
        .buttonStyle(.primary)
    }
}

/// Every type; tapping one opens the start sheet.
private struct CardioTypeGrid: View {
    private static let tileHeight: CGFloat = 72

    let onChoose: (CardioType) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: Theme.Spacing.s),
        GridItem(.flexible(), spacing: Theme.Spacing.s),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.s) {
            ForEach(CardioType.allCases) { type in
                Button {
                    onChoose(type)
                } label: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: type.symbol)
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 32)
                        Text(type.displayName)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.Spacing.s)
                    .frame(maxWidth: .infinity, minHeight: Self.tileHeight)
                    .background(
                        Theme.Palette.cardBackground,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the start options")
            }
        }
    }
}

/// Non-blocking: too much HIIT in a deficit.
struct Zone2Notice: View {
    var body: some View {
        Label {
            Text(HIITGuard.suggestion)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "heart.text.square")
                .foregroundStyle(Theme.Palette.progressionDecrease)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// This week's minutes against the weekly goal, and last week's.
private struct CardioWeekCard: View {
    let thisWeek: CardioWeek?
    let lastWeek: CardioWeek?
    let targetMinutes: Int

    private var minutes: Int { thisWeek?.minutes ?? 0 }
    private var isGoalReached: Bool { targetMinutes > 0 && minutes >= targetMinutes }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .top) {
                StatTile(
                    title: "This week",
                    value: "\(minutes) min",
                    detail: "\(CardioFormat.sessions(thisWeek?.sessions ?? 0)) · goal \(targetMinutes) min"
                )
                StatTile(
                    title: "Last week",
                    value: "\(lastWeek?.minutes ?? 0) min",
                    detail: CardioFormat.sessions(lastWeek?.sessions ?? 0)
                )
            }
            ProgressView(value: targetMinutes > 0 ? min(Double(minutes) / Double(targetMinutes), 1) : 0)
                .tint(isGoalReached ? Theme.Palette.completed : Theme.Palette.chartSeries)
                .accessibilityLabel("Weekly cardio goal")
                .accessibilityValue("\(minutes) of \(targetMinutes) minutes")
            if isGoalReached {
                Label("Weekly goal reached", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.Palette.completed)
            }
        }
        .card()
    }
}

/// The last sessions; touch and hold one to delete it.
private struct RecentCardioSection: View {
    let rows: [CardioSessionRow]
    let summary: (CardioSessionRow) -> String
    let onDelete: (CardioSessionRow) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text("Recent")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text("Finished sessions show here, with time, distance and an estimate of calories burned.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        RecentCardioRow(row: row, summary: summary(row))
                            .contextMenu {
                                Button(role: .destructive) {
                                    onDelete(row)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .accessibilityAction(named: "Delete") { onDelete(row) }
                        if row.id != rows.last?.id {
                            Divider()
                        }
                    }
                }
                .card()
            }
        }
    }
}

private struct RecentCardioRow: View {
    let row: CardioSessionRow
    let summary: String

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: row.type.symbol)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.type.displayName)
                    .font(.body.weight(.semibold))
                Text(summary)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Spacing.xs)
            if let kcal = row.estimatedKcal {
                Text("≈ \(kcal.formatted()) kcal")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .frame(minHeight: Theme.Size.primaryTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
