import Foundation
import Observation
import SwiftData

/// Saves, edits and deletes meals with SwiftData, and keeps an in-memory copy grouped by day
/// for the views. Photos never pass through here.
@Observable
final class MealStore {
    private let container: ModelContainer
    private let context: ModelContext
    private let calendar: Calendar

    private(set) var mealsByDay: [Date: [Meal]] = [:]

    init(container: ModelContainer, calendar: Calendar = .current) {
        self.container = container
        self.context = ModelContext(container)
        self.calendar = calendar
        reload()
    }

    /// The on-device store used by the app.
    static func onDevice() throws -> MealStore {
        MealStore(container: try LogStorage.container(inMemory: false))
    }

    /// A store that disappears when released, for tests.
    static func inMemory(calendar: Calendar = .current) throws -> MealStore {
        MealStore(container: try LogStorage.container(inMemory: true), calendar: calendar)
    }

    /// A second store on the same container, as after relaunching the app.
    func reopened() -> MealStore {
        MealStore(container: container, calendar: calendar)
    }

    func meals(on day: Date) -> [Meal] {
        mealsByDay[calendar.startOfDay(for: day)] ?? []
    }

    func meal(id: UUID) -> (meal: Meal, day: Date)? {
        for (day, meals) in mealsByDay {
            if let meal = meals.first(where: { $0.id == id }) {
                return (meal, day)
            }
        }
        return nil
    }

    /// Inserts the meal, or replaces the saved meal with the same ID. Saving the same meal
    /// twice therefore never creates a duplicate.
    func save(_ meal: Meal, on day: Date) throws {
        let logDate = calendar.startOfDay(for: day)
        let record: SavedMeal
        if let existing = try fetchRecord(id: meal.id) {
            record = existing
            for item in existing.items {
                context.delete(item)
            }
            existing.items = []
            existing.time = meal.time
            existing.logDate = logDate
            existing.labelRaw = meal.label?.rawValue
            existing.title = meal.title
        } else {
            record = SavedMeal(
                id: meal.id,
                time: meal.time,
                logDate: logDate,
                labelRaw: meal.label?.rawValue,
                title: meal.title
            )
            context.insert(record)
        }
        record.items = meal.items.enumerated().map { SavedFoodItem($0.element, order: $0.offset) }
        try context.save()
        reload()
    }

    func delete(id: UUID) throws {
        if let record = try fetchRecord(id: id) {
            context.delete(record)
            try context.save()
        }
        reload()
    }

    /// Deletes every saved meal and food item.
    func deleteAll() throws {
        for item in try context.fetch(FetchDescriptor<SavedFoodItem>()) {
            context.delete(item)
        }
        for meal in try context.fetch(FetchDescriptor<SavedMeal>()) {
            context.delete(meal)
        }
        try context.save()
        reload()
    }

    /// Number of meal and food records on disk. Used by tests to prove nothing is left behind.
    func storedRecordCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<SavedMeal>()) + context.fetchCount(FetchDescriptor<SavedFoodItem>())
    }

    private func fetchRecord(id: UUID) throws -> SavedMeal? {
        let descriptor = FetchDescriptor<SavedMeal>(predicate: #Predicate { $0.id == id })
        return try context.fetch(descriptor).first
    }

    private func reload() {
        let descriptor = FetchDescriptor<SavedMeal>(sortBy: [SortDescriptor(\.time)])
        let records = (try? context.fetch(descriptor)) ?? []
        var byDay: [Date: [Meal]] = [:]
        for record in records {
            byDay[calendar.startOfDay(for: record.logDate), default: []].append(record.asMeal)
        }
        mealsByDay = byDay
    }
}
