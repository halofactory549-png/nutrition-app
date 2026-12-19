import Foundation
import Observation

/// App state. Preferences and setup completion are saved through `store`, and meals through
/// `mealStore`, when they are given. Water is still in memory only (hydration logging is Step 5).
/// Previews pass neither, and keep sample meals in `logs` instead.
@Observable
final class AppState {
    let calendar: Calendar
    /// The day treated as "today". Injected so previews are deterministic.
    let today: Date
    var selectedDate: Date
    /// In-memory day logs: water always, and meals only when there is no `mealStore`.
    var logs: [Date: DayLog]

    let mealStore: MealStore?
    let foodDatabase: FoodDatabase
    /// True when the on-device meal store couldn't be opened, so meals are kept in memory and
    /// will be lost when the app closes. The UI warns about this.
    let mealStorageFailed: Bool
    /// Photo recognition. Production uses `UnavailableRecognitionService`, which never invents results.
    let recognizer: any FoodRecognitionService
    let photoStore: DraftPhotoStore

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
        mealStore: MealStore? = nil,
        mealStorageFailed: Bool = false,
        foodDatabase: FoodDatabase = .bundled,
        recognizer: any FoodRecognitionService = UnavailableRecognitionService(),
        photoStore: DraftPhotoStore = .standard,
        today: Date = .now,
        selectedDate: Date? = nil,
        calendar: Calendar = .current
    ) {
        self.store = store
        self.mealStore = mealStore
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
        mealStorageFailed: Bool = false,
        foodDatabase: FoodDatabase = .bundled,
        recognizer: any FoodRecognitionService = UnavailableRecognitionService(),
        photoStore: DraftPhotoStore = .standard,
        today: Date = .now
    ) -> AppState {
        AppState(
            preferences: store.loadPreferences() ?? UserPreferences(),
            hasCompletedSetup: store.setupCompleted,
            store: store,
            mealStore: mealStore,
            mealStorageFailed: mealStorageFailed,
            foodDatabase: foodDatabase,
            recognizer: recognizer,
            photoStore: photoStore,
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
        return log
    }

    var selectedLog: DayLog { log(for: selectedDate) }

    var isViewingToday: Bool { calendar.isDate(selectedDate, inSameDayAs: today) }

    func isToday(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: today) }

    func isSelected(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: selectedDate) }

    func hasEntries(on date: Date) -> Bool { !log(for: date).isEmpty }

    func select(_ date: Date) { selectedDate = calendar.startOfDay(for: date) }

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

    // MARK: Water (in memory only until hydration logging is built)

    func addWater(_ preset: DrinkPreset) {
        let day = selectedDate
        var dayLog = logs[day] ?? DayLog(date: day)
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
