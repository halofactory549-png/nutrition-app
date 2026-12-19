import SwiftUI

struct TodayView: View {
    @Environment(AppState.self) private var state
    @State private var showingCalendar = false
    @State private var pendingFeature: PendingFeature?
    @State private var showingLogMeal = false

    var body: some View {
        let log = state.selectedLog
        let goals = state.preferences.goals
        let tracked = state.preferences.tracked

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    WeekStripView()

                    if state.mealStorageFailed {
                        StorageWarningView()
                    }

                    if tracked.tracksAnyNutrition {
                        NutritionSummaryView(totals: log.nutrients, goals: goals, tracked: tracked)
                    }

                    if tracked.water {
                        WaterCardView(
                            total: log.waterTotal,
                            goal: goals.water,
                            presets: state.preferences.drinkPresets,
                            onAdd: { state.addWater($0) },
                            onCustom: { pendingFeature = .customDrink }
                        )
                    }

                    MealsSectionView(meals: log.meals, onLogMeal: { showingLogMeal = true })
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.screenBackground)
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !state.isViewingToday {
                        Button("Today") { state.selectToday() }
                            .accessibilityHint("Shows today's log")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingCalendar = true
                    } label: {
                        Label("Calendar", systemImage: "calendar")
                    }
                    NavigationLink(value: Route.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .meal(let id): MealDetailView(mealID: id)
                case .drinkHistory: DrinkHistoryView()
                case .settings: SettingsView()
                }
            }
            .sheet(isPresented: $showingCalendar) {
                MonthCalendarView(initialMonth: state.selectedDate)
                    .environment(state)
            }
            .sheet(item: $pendingFeature) { feature in
                PendingFeatureView(feature: feature)
            }
            .sheet(isPresented: $showingLogMeal) {
                LogMealView()
                    .environment(state)
            }
        }
    }

    private var title: String {
        state.isViewingToday ? "Today" : state.selectedDate.formatted(.dateTime.weekday(.wide))
    }

    /// Month and year for today; the full date when viewing another day.
    private var subtitle: String {
        if state.isViewingToday {
            return state.selectedDate.formatted(.dateTime.month(.wide).year())
        }
        return state.selectedDate.formatted(.dateTime.month(.wide).day().year())
    }
}

#if DEBUG
#Preview("Partial day") {
    TodayView().environment(SampleData.state(.partial))
}

#Preview("Busy day") {
    TodayView().environment(SampleData.state(.busy))
}

#Preview("Empty day") {
    TodayView().environment(SampleData.state(.empty))
}

#Preview("First launch, no goals") {
    TodayView().environment(SampleData.blankState())
}

#Preview("Partial, no goals") {
    TodayView().environment(SampleData.state(.partial, withGoals: false))
}

#Preview("Dark, busy") {
    TodayView()
        .environment(SampleData.state(.busy))
        .preferredColorScheme(.dark)
}

#Preview("Larger text") {
    TodayView()
        .environment(SampleData.state(.partial))
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Larger text, dark, busy") {
    TodayView()
        .environment(SampleData.state(.busy))
        .environment(\.dynamicTypeSize, .accessibility5)
        .preferredColorScheme(.dark)
}
#endif
