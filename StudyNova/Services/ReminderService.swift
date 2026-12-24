//
//  ReminderService.swift
//  StudyNova
//
//  Local notifications. They are scheduled on the device, so reminders
//  arrive even when the app is closed or offline.
//  Sprint 17 (study planner)
//

import Foundation
import UserNotifications

enum ReminderService {
    private static let plannerPrefix = "planner-"

    /// Asks once; later calls just return the user's choice.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(id: String, title: String, body: String, at date: Date) async {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        // Adding a request with the same id replaces the earlier one.
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Used when the user logs out, so the next user doesn't get their reminders.
    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// Makes the scheduled reminders match the planner: removes reminders of
    /// deleted, finished or edited events and schedules the rest.
    static func sync(_ events: [StudyEvent]) async {
        let now = Date()
        // iOS keeps at most 64 pending notifications per app.
        let wanted = PlannerCalendar.upcoming(events, now: now)
            .filter { ($0.reminderDate ?? .distantPast) > now }
            .prefix(50)
        let wantedIds = Set(wanted.compactMap { $0.id.map { plannerPrefix + $0 } })
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        let stale = pending.filter { $0.hasPrefix(plannerPrefix) && !wantedIds.contains($0) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: stale)

        for event in wanted {
            guard let id = event.id, let date = event.reminderDate else { continue }
            let time = event.startsAt.formatted(date: .abbreviated, time: .shortened)
            let course = event.course.isEmpty ? "" : "\(event.course) · "
            await schedule(id: plannerPrefix + id, title: "\(event.kind.title): \(event.title)", body: course + time, at: date)
        }
    }
}

/// Shows reminders as a banner even while the app is open.
@MainActor
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
