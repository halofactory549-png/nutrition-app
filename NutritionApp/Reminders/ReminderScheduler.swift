import Foundation
import Observation
import UserNotifications

enum NotificationAuthorization: Hashable, Sendable {
    case notDetermined
    case authorized
    case denied
}

/// The notification calls the reminders need, behind a protocol so tests can use a fake and
/// prove that permission is requested only when reminders are turned on.
protocol NotificationCenterClient {
    func authorizationStatus() async -> NotificationAuthorization
    func requestAuthorization() async -> Bool
    func pendingRequestIDs() async -> [String]
    func removePending(ids: [String])
    func add(_ request: ReminderRequest) async throws
}

struct SystemNotificationCenter: NotificationCenterClient {
    var calendar: Calendar = .current

    private var center: UNUserNotificationCenter { .current() }

    func authorizationStatus() async -> NotificationAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func pendingRequestIDs() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func removePending(ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func add(_ request: ReminderRequest) async throws {
        // Generic wording: notifications can show on the lock screen, so no amounts or goals.
        let content = UNMutableNotificationContent()
        content.title = "Time for some water"
        content.body = "A quick drink keeps your day on track."
        content.sound = .default
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: request.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
    }
}

/// What the reminders depend on, captured at the moment of a change.
struct ReminderInput: Hashable, Sendable {
    var settings: ReminderSettings
    var tracksWater: Bool
    var waterGoal: Double?
    var todayTotal: Double
    var now: Date
    var calendar: Calendar

    var todayGoalMet: Bool {
        guard let waterGoal, waterGoal > 0 else { return false }
        return todayTotal >= waterGoal
    }
}

/// Keeps the scheduled water reminders matching the user's settings. Every sync removes all
/// of this app's pending water reminders and schedules the new plan, and syncs run one at a
/// time, so changing the schedule never leaves old or duplicate reminders.
@Observable
final class ReminderCoordinator {
    private(set) var authorization: NotificationAuthorization = .notDetermined

    @ObservationIgnored private let center: any NotificationCenterClient
    @ObservationIgnored private var chain: Task<Void, Never>?

    init(center: any NotificationCenterClient) {
        self.center = center
    }

    /// Queues a sync after any earlier one.
    func sync(_ input: ReminderInput) {
        let previous = chain
        chain = Task { [weak self] in
            await previous?.value
            await self?.perform(input)
        }
    }

    /// Waits for every queued sync to finish. For tests.
    func waitForSync() async {
        await chain?.value
    }

    private func perform(_ input: ReminderInput) async {
        let existing = await center.pendingRequestIDs().filter { $0.hasPrefix(ReminderPlanner.idPrefix) }
        center.removePending(ids: existing)

        var status = await center.authorizationStatus()
        // Permission is asked for only when reminders are on, never just by opening the app.
        if input.tracksWater, input.settings.isEnabled, status == .notDetermined {
            status = await center.requestAuthorization() ? .authorized : .denied
        }
        let finalStatus = status
        await MainActor.run { self.authorization = finalStatus }

        guard input.tracksWater, input.settings.isEnabled, finalStatus == .authorized else { return }
        let plan = ReminderPlanner.plan(
            settings: input.settings, todayGoalMet: input.todayGoalMet, now: input.now, calendar: input.calendar
        )
        for request in plan {
            try? await center.add(request)
        }
    }
}
