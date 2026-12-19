import Foundation

/// One planned water reminder. The ID is derived from the time, so planning twice gives the
/// same IDs and replacing reminders can never leave duplicates.
struct ReminderRequest: Hashable, Sendable {
    var id: String
    var fireDate: Date
}

/// Works out when water reminders should fire. Pure, so it can be tested without notifications.
enum ReminderPlanner {
    static let idPrefix = "water-reminder-"
    /// iOS keeps at most 64 pending notifications per app; this leaves room to spare.
    static let maxRequests = 60
    static let maxDays = 7

    /// Times from start to end (inclusive) every interval, from now on, for up to `maxDays` days.
    /// Today's remaining reminders are skipped once today's water goal is met; the next day
    /// starts again at the start time.
    static func plan(
        settings: ReminderSettings,
        todayGoalMet: Bool,
        now: Date,
        calendar: Calendar
    ) -> [ReminderRequest] {
        guard settings.isEnabled, settings.hasValidHours, settings.intervalMinutes > 0 else { return [] }
        var requests: [ReminderRequest] = []
        let today = calendar.startOfDay(for: now)
        for offset in 0..<maxDays {
            if offset == 0 && todayGoalMet { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            var minute = settings.startMinutes
            while minute <= settings.endMinutes {
                if let fire = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day),
                   fire > now {
                    requests.append(ReminderRequest(id: id(for: fire, calendar: calendar), fireDate: fire))
                    if requests.count == maxRequests { return requests }
                }
                minute += settings.intervalMinutes
            }
        }
        return requests
    }

    static func id(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%@%04ld%02ld%02ld-%02ld%02ld",
            idPrefix, c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0
        )
    }
}
