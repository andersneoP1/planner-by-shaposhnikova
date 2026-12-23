import Foundation

enum DataIssue: Error { case unsupported, invalid, conflict }

struct Backup: Codable, Sendable {
    var version = 1
    var book: Book
    static let maxBytes = 128 * 1024 * 1024

    func encode() throws -> Data {
        try book.validate()
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maxBytes else { throw DataIssue.invalid }
        return data
    }

    static func decode(_ data: Data) throws -> Book {
        guard data.count <= maxBytes else { throw DataIssue.invalid }
        let decoder = JSONDecoder()
        struct Header: Decodable { let version: Int }
        struct Legacy: Decodable { var items: [Item] }
        let book: Book
        switch try decoder.decode(Header.self, from: data).version {
        case 0: book = Book(items: try decoder.decode(Legacy.self, from: data).items)
        case 1: book = try decoder.decode(Self.self, from: data).book
        default: throw DataIssue.unsupported
        }
        try book.validate()
        return book
    }
}

extension Book {
    func validate() throws {
        func unique<T: Entity>(_ entries: [T]) -> Bool { Set(entries.map(\.id)).count == entries.count }
        func validDate(_ date: Date) -> Bool { (-4_000_000_000...8_000_000_000).contains(date.timeIntervalSince1970) }
        let focus = prefs.focus
        let kinds = Dictionary(items.map { ($0.id, $0.kind) }, uniquingKeysWith: { first, _ in first })
        let colors = [prefs.theme] + prefs.custom
        guard items.count <= 100_000, unique(items), unique(categories), unique(tags), unique(sessions),
            unique(prefs.custom), (1...7).contains(prefs.firstDay),
            Set(prefs.order) == Set(HomeSection.allCases), prefs.order.count == HomeSection.allCases.count,
            [focus.work, focus.short, focus.long].allSatisfy({ (1...180).contains($0) }),
            (1...12).contains(focus.cycles), (0..<1440).contains(prefs.morning), (0..<1440).contains(prefs.evening),
            (0...12).contains(clock.count), (0...10800).contains(clock.total),
            (0...clock.total).contains(clock.paused ?? 0),
            clock.active == (clock.end != nil || clock.paused != nil), clock.end == nil || clock.paused == nil,
            [clock.started, clock.end].compactMap({ $0 }).allSatisfy(validDate),
            colors.allSatisfy({ (0...0xFFFFFF).contains($0.accent) }),
            sessions.allSatisfy({ (0...10800).contains($0.seconds) && validDate($0.start) && validDate($0.finish) })
        else { throw DataIssue.invalid }
        let tagIDs = Set(tags.map(\.id)), categoryIDs = Set(categories.map(\.id))
        for item in items {
            let rule = item.task.rule
            guard !item.title.clean.isEmpty, item.title.count <= 500,
                [
                    item.created, item.modified, item.date, item.end, item.deadline, item.task.completion?.date,
                    rule.until, rule.anchor,
                ].compactMap({ $0 }).allSatisfy(validDate),
                ![Kind.habit, .event, .journal].contains(item.kind) || item.date != nil,
                item.category.map({ categoryIDs.contains($0) }) ?? true, Set(item.tags).isSubset(of: tagIDs),
                item.task.goalID.map({ kinds[$0] == .goal }) ?? true,
                (item.end ?? .distantFuture) > (item.date ?? .distantPast),
                (1...365).contains(rule.interval), rule.frequency != .custom || !rule.weekdays.isEmpty,
                rule.weekdays.isSubset(of: Set(1...7)), (1...10000).contains(item.habit.target),
                !item.habit.weekdays.isEmpty, item.habit.weekdays.isSubset(of: Set(1...7)),
                unique(item.habit.marks), Set(item.habit.marks.map(\.day)).count == item.habit.marks.count,
                item.habit.marks.allSatisfy({ (1...1_000_000).contains($0.amount) }),
                (1...1_000_000).contains(item.goal.target), (0...1_000_000).contains(item.goal.value),
                (1...5).contains(item.journal.mood ?? 3), (0...10_000_000).contains(item.task.estimate),
                (0...1_000_000_000).contains(item.task.actual),
                unique(item.task.subtasks), unique(item.checklist), unique(item.goal.milestones),
                item.task.subtasks.allSatisfy({ (0...2).contains($0.level) }),
                unique(item.goal.history),
                item.goal.history.allSatisfy({ validDate($0.date) && (0...1).contains($0.fraction) }),
                unique(item.reminders), item.reminders.count <= 32, item.reminders.allSatisfy({ validDate($0.date) }),
                unique(item.photos), item.photos.count <= 8,
                item.photos.allSatisfy({ $0.jpeg.count <= 4_000_000 && $0.jpeg.starts(with: [255, 216]) })
            else { throw DataIssue.invalid }
        }
    }

    enum Export: String, CaseIterable, Sendable { case backup, tasksCSV, habitsCSV, statsCSV, markdown }

    func export(_ format: Export, now: Date = .now) throws -> Data {
        let c = calendar
        func row(_ fields: [String]) -> String {
            fields.map { field in
                let prefix = "=+-@\t\r\n".contains(field.clean.first ?? " ") ? "'" : ""
                return "\"" + prefix + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }.joined(separator: ",") + "\r\n"
        }
        var result = ""
        switch format {
        case .backup: return try Backup(book: self).encode()
        case .tasksCSV:
            result = row(["id", "title", "date", "completed", "seconds", "category", "priority"])
            for item in items where item.kind == .task {
                let name = categories.first { $0.id == item.category }?.name ?? ""
                result += row([
                    item.id.uuidString, item.title, item.date?.ISO8601Format() ?? "",
                    item.task.completion?.date.ISO8601Format() ?? "", "\(item.task.actual)", name,
                    item.task.priority.rawValue,
                ])
            }
        case .habitsCSV:
            result = row(["id", "habit", "target", "unit", "day", "amount"])
            for item in items where item.kind == .habit {
                let base = [item.id.uuidString, item.title, "\(item.habit.target)", item.habit.unit]
                if item.habit.marks.isEmpty { result += row(base + ["", ""]) }
                for mark in item.habit.marks { result += row(base + ["\(mark.day)", "\(mark.amount)"]) }
            }
        case .statsCSV:
            result = row(["day", "planned", "completed", "focus_minutes", "mood"])
            let dates =
                items.flatMap { [$0.created, $0.due, $0.task.completion?.date].compactMap { $0 } }
                + sessions.map(\.finish)
            let first = min(now, dates.min() ?? now)
            let range = c.startOfDay(for: first)..<c.addDays(1, to: c.startOfDay(for: now))
            for day in Report(self, range: range, now: now, unlocked: true).days {
                result += row([
                    "\(c.dayKey(day.date))", "\(day.planned)", "\(day.done)", "\(day.minutes)",
                    day.mood.map(String.init) ?? "",
                ])
            }
        case .markdown:
            for item in items where item.kind == .note || item.kind == .journal {
                result += "# \(item.title)\n\n\((item.date ?? item.created).ISO8601Format())\n\n\(item.text)\n\n"
                for check in item.checklist { result += "- [\(check.done ? "x" : " ")] \(check.title)\n" }
                if let mood = item.journal.mood { result += "\(mood)/5\n" }
                for line in [item.journal.gratitude, item.journal.reflection, item.journal.thoughts] where !line.isEmpty
                {
                    result += "\n\(line)\n"
                }
                result += "\n---\n\n"
            }
        }
        return Data(result.utf8)
    }
}

protocol Repository: Sendable {
    func load() async throws -> Book
    func save(_ book: Book, since baseline: Book, replacing: Bool) async throws
}

struct DeviceData: Codable, Sendable {
    var prefs: UserPreferences
    var clock: FocusClock
}

enum Record: Codable, Equatable, Sendable {
    case item(Item), category(Category), tag(Tag), session(FocusSession)

    static func index(_ book: Book) -> [String: Record] {
        var result: [String: Record] = [:]
        for value in book.items { result["i\(value.id)"] = .item(value) }
        for value in book.categories { result["c\(value.id)"] = .category(value) }
        for value in book.tags { result["t\(value.id)"] = .tag(value) }
        for value in book.sessions { result["s\(value.id)"] = .session(value) }
        return result
    }

    static func verifyWrite(existing: Data?, previous: Record?, target: Record?) throws {
        let current = try existing.map { try JSONDecoder().decode(Record.self, from: $0) }
        if current != previous && current != target { throw DataIssue.conflict }
    }
}
