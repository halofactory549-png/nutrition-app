import Foundation

/// Which totals appear on Today. Meals are always shown.
struct TrackedMetrics: Codable, Hashable {
    var calories = true
    var protein = true
    var carbs = true
    var fat = true
    var water = true

    var tracksAnyNutrition: Bool { calories || protein || carbs || fat }
}

/// Every goal is optional. No goal means no progress bar.
struct Goals: Codable, Hashable {
    var calories: Double?
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    var water: Double?
}

/// A one-tap drink shortcut, such as an 8 fl oz cup or a named bottle.
struct DrinkPreset: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// Volume in US fluid ounces. Always positive.
    var volume: Double

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Drink" : trimmed
    }

    /// "cup" and "bottle" read naturally in lowercase ("+ 8 oz cup"); custom names keep their capitals.
    var buttonName: String {
        let name = displayName
        return ["cup", "bottle", "drink"].contains(name.lowercased()) ? name.lowercased() : name
    }

    static let defaults: [DrinkPreset] = [
        DrinkPreset(name: "Cup", volume: 8),
        DrinkPreset(name: "Bottle", volume: 24),
    ]
}

/// Stored choices only. No notifications are scheduled until hydration reminders are built.
struct ReminderSettings: Codable, Hashable {
    var isEnabled = false
    /// Minutes after midnight, local time.
    var startMinutes = 8 * 60
    var endMinutes = 20 * 60
    var intervalMinutes = 90

    var hasValidHours: Bool { endMinutes > startMinutes }

    static let intervalChoices = [30, 60, 90, 120]
}

struct UserPreferences: Codable, Hashable {
    var tracked = TrackedMetrics()
    var goals = Goals()
    var drinkPresets = DrinkPreset.defaults
    var reminders = ReminderSettings()

    init(
        tracked: TrackedMetrics = TrackedMetrics(),
        goals: Goals = Goals(),
        drinkPresets: [DrinkPreset] = DrinkPreset.defaults,
        reminders: ReminderSettings = ReminderSettings()
    ) {
        self.tracked = tracked
        self.goals = goals
        self.drinkPresets = drinkPresets
        self.reminders = reminders
    }

    /// Missing keys fall back to defaults, so adding a field later doesn't wipe saved choices.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tracked = try container.decodeIfPresent(TrackedMetrics.self, forKey: .tracked) ?? TrackedMetrics()
        goals = try container.decodeIfPresent(Goals.self, forKey: .goals) ?? Goals()
        drinkPresets = try container.decodeIfPresent([DrinkPreset].self, forKey: .drinkPresets) ?? DrinkPreset.defaults
        reminders = try container.decodeIfPresent(ReminderSettings.self, forKey: .reminders) ?? ReminderSettings()
    }
}

// Tolerant decoding for nested types too: a field added later falls back to its default
// instead of failing the whole decode. Kept in extensions so memberwise initializers remain.

extension TrackedMetrics {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TrackedMetrics()
        calories = try container.decodeIfPresent(Bool.self, forKey: .calories) ?? defaults.calories
        protein = try container.decodeIfPresent(Bool.self, forKey: .protein) ?? defaults.protein
        carbs = try container.decodeIfPresent(Bool.self, forKey: .carbs) ?? defaults.carbs
        fat = try container.decodeIfPresent(Bool.self, forKey: .fat) ?? defaults.fat
        water = try container.decodeIfPresent(Bool.self, forKey: .water) ?? defaults.water
    }
}

extension ReminderSettings {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ReminderSettings()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        startMinutes = try container.decodeIfPresent(Int.self, forKey: .startMinutes) ?? defaults.startMinutes
        endMinutes = try container.decodeIfPresent(Int.self, forKey: .endMinutes) ?? defaults.endMinutes
        intervalMinutes = try container.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? defaults.intervalMinutes
    }
}

extension DrinkPreset {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        volume = try container.decodeIfPresent(Double.self, forKey: .volume) ?? 8
    }
}

/// Saves preferences as JSON in UserDefaults. A single small settings record doesn't need a database;
/// meals and drinks will use SwiftData when logging is built.
struct PreferencesStore {
    let defaults: UserDefaults

    private static let preferencesKey = "userPreferences.v1"
    private static let setupKey = "setupCompleted.v1"

    func loadPreferences() -> UserPreferences? {
        guard let data = defaults.data(forKey: Self.preferencesKey) else { return nil }
        return try? JSONDecoder().decode(UserPreferences.self, from: data)
    }

    func save(_ preferences: UserPreferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: Self.preferencesKey)
    }

    var setupCompleted: Bool {
        get { defaults.bool(forKey: Self.setupKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.setupKey) }
    }

    func reset() {
        defaults.removeObject(forKey: Self.preferencesKey)
        defaults.removeObject(forKey: Self.setupKey)
    }
}
