import Foundation
import Observation
import SwiftData

/// A logged drink stored on the device. Its volume and name are copies, so changing a drink
/// shortcut later never changes it.
@Model
final class SavedWaterEntry {
    @Attribute(.unique) var id: UUID
    var time: Date
    /// Local calendar day the drink belongs to (start of day).
    var logDate: Date
    /// US fluid ounces.
    var volume: Double
    var name: String

    init(id: UUID, time: Date, logDate: Date, volume: Double, name: String) {
        self.id = id
        self.time = time
        self.logDate = logDate
        self.volume = volume
        self.name = name
    }

    var asEntry: WaterEntry {
        WaterEntry(id: id, time: time, volume: volume, name: name)
    }
}

/// Saves, edits and deletes drinks, and keeps an in-memory copy grouped by day for the views.
@Observable
final class WaterStore {
    private let container: ModelContainer
    private let context: ModelContext
    private let calendar: Calendar

    private(set) var entriesByDay: [Date: [WaterEntry]] = [:]

    init(container: ModelContainer, calendar: Calendar = .current) {
        self.container = container
        self.context = ModelContext(container)
        self.calendar = calendar
        reload()
    }

    /// A store that disappears when released, for tests.
    static func inMemory(calendar: Calendar = .current) throws -> WaterStore {
        WaterStore(container: try LogStorage.container(inMemory: true), calendar: calendar)
    }

    /// A second store on the same container, as after relaunching the app.
    func reopened() -> WaterStore {
        WaterStore(container: container, calendar: calendar)
    }

    func entries(on day: Date) -> [WaterEntry] {
        entriesByDay[calendar.startOfDay(for: day)] ?? []
    }

    func entry(id: UUID) -> (entry: WaterEntry, day: Date)? {
        for (day, entries) in entriesByDay {
            if let entry = entries.first(where: { $0.id == id }) {
                return (entry, day)
            }
        }
        return nil
    }

    /// Inserts the drink, or updates the saved drink with the same ID.
    func save(_ entry: WaterEntry, on day: Date) throws {
        let logDate = calendar.startOfDay(for: day)
        if let existing = try fetchRecord(id: entry.id) {
            existing.time = entry.time
            existing.logDate = logDate
            existing.volume = entry.volume
            existing.name = entry.name
        } else {
            context.insert(SavedWaterEntry(
                id: entry.id, time: entry.time, logDate: logDate, volume: entry.volume, name: entry.name
            ))
        }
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

    /// Deletes every saved drink.
    func deleteAll() throws {
        for record in try context.fetch(FetchDescriptor<SavedWaterEntry>()) {
            context.delete(record)
        }
        try context.save()
        reload()
    }

    /// Number of drink records on disk. Used by tests to prove nothing is left behind.
    func storedRecordCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<SavedWaterEntry>())
    }

    private func fetchRecord(id: UUID) throws -> SavedWaterEntry? {
        let descriptor = FetchDescriptor<SavedWaterEntry>(predicate: #Predicate { $0.id == id })
        return try context.fetch(descriptor).first
    }

    private func reload() {
        let descriptor = FetchDescriptor<SavedWaterEntry>(sortBy: [SortDescriptor(\.time)])
        let records = (try? context.fetch(descriptor)) ?? []
        var byDay: [Date: [WaterEntry]] = [:]
        for record in records {
            byDay[calendar.startOfDay(for: record.logDate), default: []].append(record.asEntry)
        }
        entriesByDay = byDay
    }
}
