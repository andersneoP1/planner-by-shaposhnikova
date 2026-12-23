import Foundation

struct Streak: Equatable, Sendable {
    var current = 0
    var best = 0
    var planned = 0
    var hits = 0
    var rate: Double { Double(hits) / Double(max(1, planned)) }

    init(_ item: Item, from: Date? = nil, through today: Date, calendar c: Calendar) {
        let start = c.startOfDay(for: max(item.date ?? item.created, from ?? .distantPast))
        let days = c.daysBetween(start, today)
        guard item.kind == .habit, days >= 0 else { return }
        let marks = Set(item.habit.marks.filter { $0.amount >= item.habit.target }.map(\.day))
        for i in 0...days {
            let day = c.addDays(i, to: start)
            guard item.habit.weekdays.contains(c.component(.weekday, from: day)) else { continue }
            planned += 1
            if marks.contains(c.dayKey(day)) {
                hits += 1
                current += 1
                best = max(best, current)
            } else if i < days {
                current = 0
            }
        }
    }
}

enum Period: String, CaseIterable, Sendable {
    case day, week, month, quarter, year, custom

    func range(now: Date, start: Date, end: Date, in c: Calendar) -> Range<Date> {
        let today = c.startOfDay(for: now)
        let first: Date
        switch self {
        case .day: first = today
        case .week: first = c.week(today)[0]
        case .month: first = c.dateInterval(of: .month, for: today)?.start ?? today
        case .quarter:
            let month = c.dateInterval(of: .month, for: today)?.start ?? today
            first = c.date(byAdding: .month, value: -((c.component(.month, from: today) - 1) % 3), to: month) ?? today
        case .year: first = c.dateInterval(of: .year, for: today)?.start ?? today
        case .custom:
            let last = min(today, c.startOfDay(for: max(start, end)))
            return min(c.startOfDay(for: min(start, end)), last)..<c.addDays(1, to: last)
        }
        return first..<c.addDays(1, to: today)
    }
}

struct DayPoint: Identifiable, Equatable, Sendable {
    var id: Date { date }
    let date: Date
    var done = 0
    var planned = 0
    var minutes = 0
    var mood: Int?
}

struct Report: Sendable {
    var days: [DayPoint]
    var done = 0
    var planned = 0
    var fulfilled = 0
    var late = 0
    var seconds = 0
    var previous = 0
    var categories: [UUID: Int] = [:]
    var uncategorized = 0
    var weekdays = Array(repeating: 0, count: 7)
    var habits: [UUID: Streak] = [:]
    var rate: Double { Double(fulfilled) / Double(max(planned, 1)) }

    init(_ book: Book, range: Range<Date>, now: Date, unlocked: Bool) {
        let c = book.calendar
        let count = max(0, c.daysBetween(range.lowerBound, range.upperBound))
        let prior = c.addDays(-count, to: range.lowerBound)..<range.lowerBound
        days = (0..<count).map { DayPoint(date: c.addDays($0, to: range.lowerBound)) }
        func index(_ date: Date) -> Int { c.daysBetween(range.lowerBound, date) }
        for item in book.items {
            if item.kind == .task {
                if let due = item.due, range.contains(due) {
                    planned += 1
                    days[index(due)].planned += 1
                    if item.done { fulfilled += 1 }
                    if item.late(now, c) { late += 1 }
                }
                guard let date = item.task.completion?.date else { continue }
                if prior.contains(date) { previous += 1 }
                if range.contains(date) {
                    done += 1
                    days[index(date)].done += 1
                    weekdays[c.component(.weekday, from: date) - 1] += 1
                    if let id = item.category { categories[id, default: 0] += 1 } else { uncategorized += 1 }
                }
            } else if item.kind == .journal, unlocked || !book.prefs.protectJournal,
                let date = item.date, range.contains(date), let mood = item.journal.mood
            {
                days[index(date)].mood = mood
            } else if item.kind == .habit, !item.archived {
                habits[item.id] = Streak(
                    item, from: range.lowerBound,
                    through: c.addDays(-1, to: range.upperBound), calendar: c)
            }
        }
        for session in book.sessions where session.phase == .work && range.contains(session.finish) {
            seconds += session.seconds
            days[index(session.finish)].minutes += session.seconds
        }
        for index in days.indices { days[index].minutes /= 60 }
    }
}
