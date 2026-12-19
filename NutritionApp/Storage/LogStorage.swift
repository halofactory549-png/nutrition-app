import Foundation
import SwiftData

/// The one SwiftData container holding everything the user logs. Meals and drinks share it,
/// so adding a model here is a lightweight migration of the same store.
enum LogStorage {
    static func container(inMemory: Bool) throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        return try ModelContainer(
            for: SavedMeal.self, SavedFoodItem.self, SavedWaterEntry.self,
            configurations: configuration
        )
    }
}
