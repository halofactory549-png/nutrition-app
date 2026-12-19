import Foundation
import Observation

/// App state. Preferences and setup completion are saved through `store` when one is given;
/// day logs are still in memory only until food and water logging are built.
@Observable
final class AppState {
    let calendar: Calendar
    /// The day treated as "today". Injected so previews are deterministic.
    let today: Date
    var selectedDate: Date
    var logs: [Date: DayLog]

    var preferences: UserPreferences {
        didSet { store?.save(preferences) }
    }

    var hasCompletedSetup: Bool {
        didSet { store?.setupCompleted = hasCompletedSetup }
    }

    /// `nil` in previews and tests that don't need saving.
    @ObservationIgnored private let store: PreferencesStore?

    init(
        logs: [DayLog] = [],
        preferences: UserPreferences = UserPreferences(),
        hasCompletedSetup: Bool = true,
        store: PreferencesStore? = nil,
        today: Date = .now,
        selectedDate: Date? = nil,
        calendar: Calendar = .current
    ) {
        self.store = store
        self.hasCompletedSetup = hasCompletedSetup
        self.calendar = calendar
        self.today = calendar.startOfDay(for: today)
        self.selectedDate = calendar.startOfDay(for: selectedDate ?? today)
        var byDay: [Date: DayLog] = [:]
        for log in logs {
            let day = calendar.startOfDay(for: log.date)
            byDay[day] = log
        }
        self.logs = byDay
        self.preferences = preferences
    }

    /// Loads saved preferences, or defaults on first launch.
    static func persistent(store: PreferencesStore, today: Date = .now) -> AppState {
        AppState(
            preferences: store.loadPreferences() ?? UserPreferences(),
            hasCompletedSetup: store.setupCompleted,
            store: store,
            today: today
        )
    }

    // MARK: Setup

    /// Saves the setup choices (or the defaults, when skipped) and opens Today.
    func completeSetup(with preferences: UserPreferences) {
        self.preferences = preferences
        hasCompletedSetup = true
    }

    func restartSetup() {
        hasCompletedSetup = false
    }

    // MARK: Days

    func log(for date: Date) -> DayLog {
        let day = calendar.startOfDay(for: date)
        return logs[day] ?? DayLog(date: day)
    }

    var selectedLog: DayLog { log(for: selectedDate) }

    var isViewingToday: Bool { calendar.isDate(selectedDate, inSameDayAs: today) }

    func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: today) }

    func isSelected(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: selectedDate) }

    func hasEntries(on date: Date) -> Bool { !log(for: date).isEmpty }

    func select(_ date: Date) { selectedDate = calendar.startOfDay(for: date) }

    func selectToday() { selectedDate = today }

    // MARK: Water (in memory only until hydration logging is built)

    func addWater(_ preset: DrinkPreset) {
        let day = selectedDate
        var dayLog = self.log(for: day)
        let time = isToday(day) ? Date.now : (calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
        dayLog.water.append(WaterEntry(time: time, volume: preset.volume, name: preset.displayName))
        logs[day] = dayLog
    }

    // MARK: Calendar helpers

    /// The seven days of the week containing `date`, starting on the locale's first weekday.
    func weekDays(containing date: Date) -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [date] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    /// Days of the month, with leading `nil`s so the first day lands in its weekday column.
    func monthGrid(for month: Date) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayCount = calendar.range(of: .day, in: .month, for: month)?.count
        else { return [] }
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        let days: [Date] = (0..<dayCount).compactMap {
            calendar.date(byAdding: .day, value: $0, to: interval.start)
        }
        return Array(repeating: nil, count: leading) + days.map { Optional($0) }
    }

    /// Very short weekday symbols, rotated to start on the locale's first weekday.
    var orderedWeekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
