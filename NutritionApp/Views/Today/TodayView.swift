import SwiftUI

struct TodayView: View {
    @Environment(AppState.self) private var state
    @State private var showingCalendar = false
    @State private var showingLogMeal = false
    @State private var showingCustomDrink = false
    /// The drink just logged, shown with Undo until it times out.
    @State private var lastDrink: WaterEntry?
    @State private var drinkFeedback = 0
    @State private var waterError: String?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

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

                    if !state.isViewingToday {
                        OtherDayBanner(
                            date: state.selectedDate,
                            isPast: state.selectedDate < state.today,
                            onToday: { state.selectToday() }
                        )
                    }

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
                            onAdd: { preset in logDrink { try state.addWater(preset) } },
                            onCustom: { showingCustomDrink = true },
                            otherDay: state.isViewingToday ? nil : shortDay,
                            otherDaySpoken: state.isViewingToday ? nil : longDay
                        )
                    }

                    MealsSectionView(meals: log.meals, onLogMeal: { showingLogMeal = true })
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(Theme.screenBackground)
            .safeAreaInset(edge: .bottom) {
                if let lastDrink {
                    DrinkToast(entry: lastDrink, day: state.isViewingToday ? nil : shortDay) { undo(lastDrink) }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: lastDrink)
            // Hides the Undo bar after a while; longer with VoiceOver so it can be reached.
            .task(id: lastDrink?.id) {
                guard let shown = lastDrink?.id else { return }
                try? await Task.sleep(nanoseconds: (voiceOverEnabled ? 12 : 5) * 1_000_000_000)
                if lastDrink?.id == shown { lastDrink = nil }
            }
            .sensoryFeedback(.success, trigger: drinkFeedback)
            .alert("Couldn't save the drink", isPresented: waterErrorShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(waterError ?? "")
            }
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
            .sheet(isPresented: $showingCustomDrink) {
                CustomDrinkView(
                    day: state.isViewingToday ? nil : longDay,
                    shortDay: state.isViewingToday ? nil : state.selectedDate.formatted(.dateTime.month(.abbreviated).day())
                ) { volume, name in
                    logDrink { try state.addCustomWater(volume: volume, name: name) }
                }
            }
            .sheet(isPresented: $showingLogMeal) {
                LogMealView()
                    .environment(state)
            }
        }
    }

    /// "Thu, Dec 17" for compact labels.
    private var shortDay: String {
        state.selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "Thursday, December 17" for headings and VoiceOver.
    private var longDay: String {
        state.selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private var waterErrorShown: Binding<Bool> {
        Binding(get: { waterError != nil }, set: { if !$0 { waterError = nil } })
    }

    /// Logs a drink and shows immediate feedback: a haptic, the Undo bar and a VoiceOver announcement.
    private func logDrink(_ add: () throws -> WaterEntry) {
        do {
            let entry = try add()
            lastDrink = entry
            drinkFeedback += 1
            let message: String = "Added \(Format.spokenVolume(entry.volume)). Total \(Format.spokenVolume(state.selectedLog.waterTotal))."
            AccessibilityNotification.Announcement(message).post()
        } catch {
            waterError = "Please try again."
        }
    }

    private func undo(_ entry: WaterEntry) {
        do {
            try state.deleteWater(id: entry.id)
            lastDrink = nil
            let message: String = "Removed \(Format.spokenVolume(entry.volume))."
            AccessibilityNotification.Announcement(message).post()
        } catch {
            waterError = "The drink couldn't be removed. Please try again."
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
