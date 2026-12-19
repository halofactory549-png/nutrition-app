import Foundation

/// A household serving with its documented weight, such as 1 cup of cooked rice = 158 g.
struct Serving: Codable, Hashable {
    var unit: String
    var grams: Double
}

/// One record in the local nutrition dataset. Values are per 100 g of the food as prepared.
struct Food: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var preparation: String?
    var per100g: Nutrients
    var servings: [Serving]

    var displayName: String {
        guard let preparation, !preparation.isEmpty else { return name }
        return "\(name), \(preparation.lowercased())"
    }
}

/// The bundled nutrition dataset (`FoodDatabase.json`). Read-only; see docs/NUTRITION_DATA.md.
struct FoodDatabase {
    /// Dataset name, shown as the source of each calculated item.
    var name: String
    var foods: [Food]

    private struct File: Codable {
        var dataset: String
        var foods: [Food]
    }

    static let bundled: FoodDatabase = load(bundle: .main)

    static let empty = FoodDatabase(name: "No food database", foods: [])

    static func load(bundle: Bundle) -> FoodDatabase {
        guard let url = bundle.url(forResource: "FoodDatabase", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let database = try? decode(data)
        else { return .empty }
        return database
    }

    static func decode(_ data: Data) throws -> FoodDatabase {
        let file = try JSONDecoder().decode(File.self, from: data)
        return FoodDatabase(name: file.dataset, foods: file.foods)
    }

    func food(id: String?) -> Food? {
        guard let id else { return nil }
        return foods.first { $0.id == id }
    }

    /// A food whose name matches exactly (ignoring case), preferring one whose preparation also
    /// matches. Used to match recognized foods; never a fuzzy guess.
    func exactMatch(name: String, preparation: String?) -> Food? {
        let candidates = foods.filter { $0.name.caseInsensitiveCompare(name.trimmingCharacters(in: .whitespaces)) == .orderedSame }
        if let preparation, !preparation.isEmpty,
           let both = candidates.first(where: { $0.preparation?.localizedCaseInsensitiveContains(preparation) ?? false }) {
            return both
        }
        return candidates.first
    }

    /// All foods when the query is empty; otherwise foods whose name or preparation contains it.
    func search(_ query: String) -> [Food] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = foods.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        guard !trimmed.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || ($0.preparation?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
    }
}
