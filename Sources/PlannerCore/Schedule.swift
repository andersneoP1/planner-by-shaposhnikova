import Foundation

extension Calendar {
    func dayKey(_ date: Date) -> Int {
        component(.year, from: date) * 10000 + component(.month, from: date) * 100 + component(.day, from: date)
    }
    func addDays(_ days: Int, to date: Date) -> Date {
        self.date(byAdding: .day, value: days, to: date) ?? date
    }
    func daysBetween(_ a: Date, _ b: Date) -> Int {
        dateComponents([.day], from: startOfDay(for: a), to: startOfDay(for: b)).day ?? 0
    }
    func week(_ date: Date) -> [Date] {
        let offset = (component(.weekday, from: date) - firstWeekday + 7) % 7
        return (0..<7).map { addDays($0 - offset, to: startOfDay(for: date)) }
    }
    func atTime(of time: Date, on day: Date) -> Date {
        date(
            bySettingHour: component(.hour, from: time), minute: component(.minute, from: time),
            second: 0, of: day, matchingPolicy: .nextTimePreservingSmallerComponents,
            repeatedTimePolicy: .first) ?? day
    }
}

enum Frequency: String, Codable, CaseIterable, Sendable {
    case never, daily, weekdays, weekly, monthly, yearly, custom
}

struct RecurrenceRule: Codable, Equatable, Sendable {
    var frequency = Frequency.never
    var interval = 1
    var weekdays = Set(2...6)
    var until: Date?
    var anchor: Date?

    func next(after date: Date, in cal: Calendar) -> Date? {
        guard (1...365).contains(interval), frequency != .never else { return nil }
        let base = anchor ?? date
        var next: Date?
        switch frequency {
        case .never: return nil
        case .daily, .weekly:
            next = cal.addDays(interval * (frequency == .weekly ? 7 : 1), to: date)
        case .weekdays, .custom:
            let allowed = frequency == .weekdays ? Set(2...6) : weekdays
            guard !allowed.isEmpty else { return nil }
            let start = cal.week(base)[0]
            for i in 1...(7 * interval + 7) {
                let candidate = cal.addDays(i, to: date)
                if allowed.contains(cal.component(.weekday, from: candidate)),
                    (cal.daysBetween(start, candidate) / 7) % interval == 0
                {
                    next = candidate
                    break
                }
            }
        case .monthly, .yearly:
            guard let start = cal.dateInterval(of: .month, for: date)?.start,
                let target = cal.date(byAdding: .month, value: interval * (frequency == .yearly ? 12 : 1), to: start),
                let days = cal.range(of: .day, in: .month, for: target)?.count
            else { return nil }
            next = cal.addDays(min(cal.component(.day, from: base), days) - 1, to: target)
        }
        guard let next else { return nil }
        let result = cal.atTime(of: base, on: next)
        guard result > date else { return nil }
        if let until, cal.startOfDay(for: result) > cal.startOfDay(for: until) { return nil }
        return result
    }
}
