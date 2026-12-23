import Foundation
import UserNotifications

protocol Scheduling: Sendable {
    func replace(_ plans: [AlertPlan], tasks: Set<UUID>) async throws
}

final class NotificationService: NSObject, UNUserNotificationCenterDelegate, Scheduling, Sendable {
    static let shared = NotificationService()

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let complete = UNNotificationAction(
            identifier: "done", title: localized("Complete"), options: [.authenticationRequired])
        let later = UNNotificationAction(
            identifier: "later", title: localized("In 10 minutes"), options: [.authenticationRequired])
        let open = UNNotificationAction(identifier: "open", title: localized("Open"), options: [.foreground])
        let actions = UNNotificationCategory(
            identifier: "task", actions: [complete, later, open],
            intentIdentifiers: [], options: [])
        center.setNotificationCategories([actions])
    }

    func request() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func replace(_ plans: [AlertPlan], tasks: Set<UUID>) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let queue = await center.pendingNotificationRequests()
        let ids = Set(plans.map(\.id))
        let stale = queue.map(\.identifier).filter { !ids.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        if settings.authorizationStatus == .denied || settings.authorizationStatus == .notDetermined { return }
        for plan in plans where plan.date > Date.now {
            let body = localized("alert." + plan.type.rawValue)
            if let old = queue.first(where: { $0.identifier == plan.id }),
                let trigger = old.trigger as? UNCalendarNotificationTrigger,
                let date = trigger.nextTriggerDate(), abs(date.timeIntervalSince(plan.date)) < 1,
                old.content.body == body
            {
                continue
            }
            let content = UNMutableNotificationContent()
            content.title = Product.name
            content.body = body
            content.sound = .default
            if let item = plan.item {
                content.userInfo = ["item": item.uuidString]
                if tasks.contains(item) { content.categoryIdentifier = "task" }
            } else {
                content.userInfo = ["route": plan.type.rawValue]
            }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plan.date)
            parts.timeZone = .gmt
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try await center.add(UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger))
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let id = (info["item"] as? String).flatMap(UUID.init(uuidString:))
        let action = response.actionIdentifier
        let route = info["route"] as? String
        await Planner.shared.respond(action, id: id, route: route)
    }
}
