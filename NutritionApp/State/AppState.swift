import Foundation
import Observation

/// App state. Preferences and setup completion are saved through `store`, meals through
/// `mealStore` and drinks through `waterStore`, when they are given. Previews pass none of them
/// and keep sample days in `logs` instead.
@Observable
final class AppState {
    let calendar: Calendar
    /// The day treated as "today" (start of day). Injected so previews are deterministic, and
    /// moved forward by `handleDayChange` when the clock passes midnight.
    private(set) var today: Date
    /// The current time. Injected so tests can control "now" for reminders and rollover.
    @ObservationIgnored let clock: () -> Date
    var selectedDate: Date
    /// In-memory day logs, used for meals without a `mealStore` and drinks without a `waterStore`.
    var logs: [Date: DayLog]

    let mealStore: MealStore?
    let waterStore: WaterStore?
    let foodDatabase: FoodDatabase
    /// True when the on-device meal store couldn't be opened, so meals are kept in memory and
    /// will be lost when the app closes. The UI warns about this.
    let mealStorageFailed: Bool
    /// Photo recognition. Production uses `UnavailableRecognitionService`, which never invents results.
    let recognizer: any FoodRecognitionService
    let photoStore: DraftPhotoStore
    /// Water reminders. `nil` in previews and in tests that don't check reminders.
    let reminders: ReminderCoordinator?

    var preferences: UserPreferences {
        didSet {
            store?.save(preferences)
            refreshReminders()
        }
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
        mealStore: MealStore? = nil,
        waterStore: WaterStore? = nil,
        mealStorageFailed: Bool = false,
        foodDatabase: FoodDatabase = .bundled,
        recognizer: any FoodRecognitionService = UnavailableRecognitionService(),
        photoStore: DraftPhotoStore = .standard,
        reminders: ReminderCoordinator? = nil,
        today: Date = .now,
        selectedDate: Date? = nil,
        calendar: Calendar = .current,
        clock: @escaping () -> Date = { .now }
    ) {
        self.clock = clock
        self.store = store
        self.mealStore = mealStore
        self.waterStore = waterStore
        self.reminders = reminders
        self.mealStorageFailed = mealStorageFailed
        self.recognizer = recognizer
        self.photoStore = photoStore
        self.foodDatabase = foodDatabase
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
    static func persistent(
        store: PreferencesStore,
        mealStore: MealStore? = nil,
        waterStore: WaterStore? = nil,
        mealStorageFailed: Bool = false,
        foodDatabase: FoodDatabase = .bundled,
        recognizer: any FoodRecognitionService = UnavailableRecognitionService(),
        photoStore: DraftPhotoStore = .standard,
        reminders: ReminderCoordinator? = nil,
        today: Date = .now
    ) -> AppState {
        AppState(
            preferences: store.loadPreferences() ?? UserPreferences(),
            hasCompletedSetup: store.setupCompleted,
            store: store,
            mealStore: mealStore,
            waterStore: waterStore,
            mealStorageFailed: mealStorageFailed,
            foodDatabase: foodDatabase,
            recognizer: recognizer,
            photoStore: photoStore,
            reminders: reminders,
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
        var log = logs[day] ?? DayLog(date: day)
        if let mealStore {
            log.meals = mealStore.meals(on: day)
        }
        if let waterStore {
            log.water = waterStore.entries(on: day)
        }
        return log
    }

    var selectedLog: DayLog { log(for: selectedDate) }

    var isViewingToday: Bool { calendar.isDate(selectedDate, inSameDayAs: today) }

    func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: today) }

    func isSelected(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: selectedDate) }

    func hasEntries(on date: Date) -> Bool { !log(for: date).isEmpty }

    /// Only today and earlier days can be selected. Future days stay read-only so nothing is
    /// logged on them by accident.
    func canSelect(_ date: Date) -> Bool { calendar.startOfDay(for: date) <= today }

    func select(_ date: Date) {
        guard canSelect(date) else { return }
        selectedDate = calendar.startOfDay(for: date)
    }

    func selectToday() { selectedDate = today }

    // MARK: Meals

    /// A blank draft for the selected day. Nothing is saved until `saveMeal` is called.
    func newMealDraft(now: Date = .now) -> MealDraft {
        MealDraft(newOn: selectedDate, now: now, calendar: calendar)
    }

    /// A Take photo flow for the selected day. Creating it requests nothing.
    @MainActor
    func makePhotoFlow(camera: any CameraAccess = SystemCameraAccess()) -> PhotoMealFlow {
        PhotoMealFlow(
            recognizer: recognizer,
            camera: camera,
            photoStore: photoStore,
            database: foodDatabase,
            day: selectedDate,
            calendar: calendar
        )
    }

    func meal(id: UUID) -> (meal: Meal, day: Date)? {
        if let mealStore { return mealStore.meal(id: id) }
        for (day, log) in logs {
            if let meal = log.meals.first(where: { $0.id == id }) {
                return (meal, day)
            }
        }
        return nil
    }

    /// Saves a new meal or replaces the meal with the same ID, on the given day.
    func saveMeal(_ meal: Meal, on day: Date) throws {
        let day = calendar.startOfDay(for: day)
        if let mealStore {
            try mealStore.save(meal, on: day)
            return
        }
        removeInMemoryMeal(id: meal.id)
        var dayLog = logs[day] ?? DayLog(date: day)
        dayLog.meals.append(meal)
        dayLog.meals.sort { $0.time < $1.time }
        logs[day] = dayLog
    }

    func deleteMeal(id: UUID) throws {
        if let mealStore {
            try mealStore.delete(id: id)
            return
        }
        removeInMemoryMeal(id: id)
    }

    private func removeInMemoryMeal(id: UUID) {
        for (day, log) in logs where log.meals.contains(where: { $0.id == id }) {
            var updated = log
            updated.meals.removeAll { $0.id == id }
            logs[day] = updated
        }
    }

    // MARK: Water

    enum WaterError: Error {
        case invalidAmount
    }

    /// Logs one tap of a drink shortcut on the selected day. The entry copies the shortcut's
    /// size and name, so changing the shortcut later leaves it unchanged.
    @discardableResult
    func addWater(_ preset: DrinkPreset, now: Date = .now) throws -> WaterEntry {
        try logDrink(volume: preset.volume, name: preset.displayName, now: now)
    }

    /// Logs any positive amount, such as part of a bottle, on the selected day.
    @discardableResult
    func addCustomWater(volume: Double, name: String = "Custom", now: Date = .now) throws -> WaterEntry {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try logDrink(volume: volume, name: trimmed.isEmpty ? "Custom" : trimmed, now: now)
    }

    private func logDrink(volume: Double, name: String, now: Date) throws -> WaterEntry {
        guard volume > 0, volume.isFinite else { throw WaterError.invalidAmount }
        let day = selectedDate
        let time = calendar.isDate(day, inSameDayAs: now)
            ? now
            : (calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
        let entry = WaterEntry(time: time, volume: volume, name: name)
        try storeWater(entry, on: day)
        return entry
    }

    func water(id: UUID) -> (entry: WaterEntry, day: Date)? {
        if let waterStore { return waterStore.entry(id: id) }
        for (day, log) in logs {
            if let entry = log.water.first(where: { $0.id == id }) {
                return (entry, day)
            }
        }
        return nil
    }

    /// Saves an edited drink on the day it already belongs to. The time keeps that day.
    func updateWater(_ entry: WaterEntry) throws {
        guard entry.volume > 0, entry.volume.isFinite else { throw WaterError.invalidAmount }
        guard let existing = water(id: entry.id) else { return }
        let parts = calendar.dateComponents([.hour, .minute], from: entry.time)
        var updated = entry
        updated.time = calendar.date(
            bySettingHour: parts.hour ?? 12, minute: parts.minute ?? 0, second: 0, of: existing.day
        ) ?? existing.day
        try storeWater(updated, on: existing.day)
    }

    /// Deletes a drink. Also used for Undo straight after logging one.
    func deleteWater(id: UUID) throws {
        if let waterStore {
            try waterStore.delete(id: id)
        } else {
            for (day, log) in logs where log.water.contains(where: { $0.id == id }) {
                var updated = log
                updated.water.removeAll { $0.id == id }
                logs[day] = updated
            }
        }
        refreshReminders()
    }

    private func storeWater(_ entry: WaterEntry, on day: Date) throws {
        let day = calendar.startOfDay(for: day)
        if let waterStore {
            try waterStore.save(entry, on: day)
        } else {
            var dayLog = logs[day] ?? DayLog(date: day)
            dayLog.water.removeAll { $0.id == entry.id }
            dayLog.water.append(entry)
            dayLog.water.sort { $0.time < $1.time }
            logs[day] = dayLog
        }
        refreshReminders()
    }

    // MARK: Reminders

    /// Brings scheduled reminders in line with the current settings and today's water total,
    /// so they stop for the rest of the day once the goal is met. Requests notification
    /// permission only when reminders are turned on.
    func refreshReminders(now: Date? = nil) {
        guard let reminders else { return }
        let now = now ?? clock()
        reminders.sync(ReminderInput(
            settings: preferences.reminders,
            tracksWater: preferences.tracked.water,
            waterGoal: preferences.goals.water,
            todayTotal: log(for: now).waterTotal,
            now: now,
            calendar: calendar
        ))
    }

    // MARK: Clearing data

    /// Deletes everything this app has stored on the device: saved meals and drinks, draft
    /// photos, preferences and setup, and pending water reminders. Afterwards the app opens to
    /// first-launch setup, as on a fresh install.
    func clearAllData() throws {
        try mealStore?.deleteAll()
        try waterStore?.deleteAll()
        logs = [:]
        photoStore.removeAll()
        // Default preferences have reminders off, so this also removes every pending reminder.
        preferences = UserPreferences()
        hasCompletedSetup = false
        // Remove the saved keys themselves, so nothing is left in UserDefaults.
        store?.reset()
        selectedDate = today
    }

    // MARK: Day rollover

    /// Call when the day may have changed (at midnight, or when the app returns to the
    /// foreground). Starts a fresh Today; saved history stays where it is. If the user was
    /// looking at Today, they move to the new day; if they were looking at another date, it stays.
    func handleDayChange(now: Date? = nil) {
        let now = now ?? clock()
        let newToday = calendar.startOfDay(for: now)
        guard newToday != today else { return }
        let wasViewingToday = isViewingToday
        today = newToday
        if wasViewingToday {
            selectedDate = newToday
        }
        refreshReminders(now: now)
    }

    // MARK: Calendar helpers

    /// The first day of the month containing `date`.
    func startOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// The first day of the month `value` months away. Works across year boundaries.
    func month(byAdding value: Int, to month: Date) -> Date {
        let start = startOfMonth(month)
        return calendar.date(byAdding: .month, value: value, to: start) ?? start
    }

    func isSameMonth(_ a: Date, _ b: Date) -> Bool {
        calendar.isDate(a, equalTo: b, toGranularity: .month)
    }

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
