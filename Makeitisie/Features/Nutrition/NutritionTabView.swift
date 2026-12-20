import MakeitisieCore
import SwiftUI
import UIKit

/// Tab 3: calories left, protein to go and fat left for a day, saved foods
/// for one-tap re-adding, quick add and the day's entries.
struct NutritionTabView: View {
    enum Route: Hashable {
        case targets
        case settings
    }

    private static let undoDuration: Duration = .seconds(4)

    private let services: AppServices
    @State private var viewModel: NutritionTabViewModel
    @State private var isAddingFood = false
    @Environment(\.scenePhase) private var scenePhase

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: NutritionTabViewModel(nutrition: services.nutrition))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DaySwitcher(
                        title: viewModel.dayTitle,
                        isToday: viewModel.isToday,
                        canShowPrevious: viewModel.canShowPreviousDay,
                        canShowNext: viewModel.canShowNextDay,
                        onPrevious: { withAnimation(.snappy) { viewModel.showPreviousDay() } },
                        onNext: { withAnimation(.snappy) { viewModel.showNextDay() } },
                        onToday: { withAnimation(.snappy) { viewModel.showToday() } }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                summarySection

                if !viewModel.recentFoods.isEmpty {
                    Section {
                        RecentFoodsRow(
                            foods: viewModel.recentFoods,
                            onAdd: { food in viewModel.add(food) },
                            onRemove: { food in viewModel.removeFromSavedFoods(food) }
                        )
                        .listRowInsets(EdgeInsets(top: Theme.Spacing.s, leading: 0, bottom: Theme.Spacing.s, trailing: 0))
                    } header: {
                        Text("My foods")
                    } footer: {
                        Text("Tap to add. Touch and hold to remove from the list.")
                    }
                }

                entriesSection

                if let day = viewModel.day {
                    Section {
                        CardioBurnRow(cardioKcal: day.cardioKcal, addBack: day.addBack)
                    } footer: {
                        Text("Change how much is added back in Settings › Cardio.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Nutrition")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.targets) {
                        Label("Targets", systemImage: "target")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .targets:
                    TargetsView(services: services)
                case .settings:
                    SettingsView(services: services)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .animation(.snappy, value: viewModel.undoNotice)
            .sheet(isPresented: $isAddingFood) {
                QuickAddSheet(nutrition: services.nutrition, day: viewModel.selectedDay) {
                    viewModel.foodLogged()
                }
            }
            .sensoryFeedback(.success, trigger: viewModel.loggedCount)
            .errorAlert($viewModel.errorAlert)
            .onAppear { viewModel.load() }
            .onChange(of: scenePhase) { _, phase in
                // The date may have changed while the app was in the background.
                if phase == .active {
                    viewModel.load()
                }
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        if let day = viewModel.day {
            Section {
                if let budget = day.budget {
                    MacroSummaryView(budget: budget)
                } else {
                    NavigationLink(value: Route.targets) {
                        SetTargetsRow(eaten: day.eaten)
                    }
                }
            }
        }
    }

    private var entriesSection: some View {
        Section {
            let entries = viewModel.day?.entries ?? []
            if entries.isEmpty {
                Text(viewModel.isToday ? "Nothing logged today yet." : "Nothing logged on this day.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
            } else {
                ForEach(entries) { entry in
                    FoodEntryRow(entry: entry)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation { viewModel.delete(entry) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
        } header: {
            HStack {
                Text("Logged")
                Spacer()
                if let eaten = viewModel.day?.eaten, eaten != .zero {
                    Text(eaten.summary())
                        .monospacedDigit()
                        .textCase(nil)
                }
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: Theme.Spacing.s) {
            if let notice = viewModel.undoNotice {
                FoodUndoToast(foodName: notice.foodName) {
                    withAnimation { viewModel.undo(notice) }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: notice.id) {
                    UIAccessibility.post(notification: .announcement, argument: "Added \(notice.foodName)")
                    try? await Task.sleep(for: Self.undoDuration)
                    withAnimation { viewModel.clearUndoNotice(notice) }
                }
            }

            Button {
                isAddingFood = true
            } label: {
                Label("Add food", systemImage: "plus")
            }
            .buttonStyle(.primary)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(.bar)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NutritionTabView(services: preview.services)
        .preferredColorScheme(.dark)
}
#endif
