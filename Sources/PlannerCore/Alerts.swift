import Foundation

struct AlertPlan: Equatable, Identifiable, Sendable {
    let id: String
    let type: AlertType
    let date: Date
    var item: UUID?

    static func queue(_ book: Book, now: Date, limit: Int = 60) -> [AlertPlan] {
        let c = book.calendar
        var result: [AlertPlan] = []
        let enabled = book.prefs.alerts
        if let end = book.clock.end, end > now, enabled.contains(.focus) {
            result.append(.init(id: "focus", type: .focus, date: end))
        }
        for offset in 0..<28 {
            let day = c.addDays(offset, to: c.startOfDay(for: now))
            for type in [AlertType.morning, .evening] where enabled.contains(type) {
                let minutes = type == .morning ? book.prefs.morning : book.prefs.evening
                if let fire = c.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day), fire > now
                {
                    result.append(.init(id: "\(type.rawValue)-\(c.dayKey(day))", type: type, date: fire))
                }
            }
        }
        for item in book.items where !item.archived && !item.done && !item.reminders.isEmpty {
            let type: AlertType = item.kind == .habit ? .habit : item.kind == .goal ? .goal : .task
            guard enabled.contains(type), item.kind != .goal || book.fraction(item) < 1 else { continue }
            for reminder in item.reminders {
                let id = "\(item.id)-\(reminder.id)"
                if item.kind == .habit && !reminder.snoozed {
                    for i in 0..<28 {
                        let day = c.addDays(i, to: now)
                        let fire = c.atTime(of: reminder.date, on: day)
                        if fire > now, item.scheduled(day, c), item.habit.amount(day, c) < item.habit.target {
                            result.append(.init(id: "\(id)-\(c.dayKey(day))", type: type, date: fire, item: item.id))
                        }
                    }
                } else if reminder.date > now {
                    result.append(.init(id: id, type: type, date: reminder.date, item: item.id))
                }
            }
        }
        let sorted = result.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var queue = Array(sorted.prefix(max(0, min(60, limit))))
        if !queue.isEmpty, let focus = sorted.first(where: { $0.type == .focus }), !queue.contains(focus) {
            queue[queue.count - 1] = focus
        }
        return queue
    }
}
