import Foundation

protocol Entity: Identifiable, Codable, Equatable, Sendable where ID == UUID {
    var id: UUID { get }
}

enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
    case task, event, habit, goal, note, journal
    var id: Self { self }
    var symbol: String {
        switch self {
        case .task: "checkmark.circle"
        case .event: "calendar"
        case .habit: "leaf"
        case .goal: "flag"
        case .note: "note.text"
        case .journal: "book.closed"
        }
    }
}

struct Category: Entity {
    var id = UUID()
    var name: String
    var color: Int = 0x396DA8
}

struct Tag: Entity {
    var id = UUID()
    var name: String
}

struct Reminder: Entity {
    var id = UUID()
    var date: Date
    var snoozed = false
}

struct AttachmentMetadata: Entity {
    var id = UUID()
    var jpeg: Data
}

struct Subtask: Entity {
    var id = UUID()
    var title = ""
    var done = false
    var level = 0
}

struct TaskCompletion: Entity {
    var id = UUID()
    var date: Date
    var next: UUID?
}

enum Priority: String, Codable, CaseIterable, Sendable {
    case high, normal, low
    var rank: Int { self == .high ? 0 : self == .normal ? 1 : 2 }
}

struct PlannerTask: Codable, Equatable, Sendable {
    var priority = Priority.normal
    var underway = false
    var subtasks: [Subtask] = []
    var estimate = 0
    var actual = 0
    var goalID: UUID?
    var series: UUID?
    var rule = RecurrenceRule()
    var completion: TaskCompletion?
}

struct HabitCompletion: Entity {
    var id = UUID()
    var day: Int
    var amount: Int
}

struct Habit: Codable, Equatable, Sendable {
    var target = 1
    var unit = ""
    var weekdays = Set(1...7)
    var marks: [HabitCompletion] = []

    func amount(_ date: Date, _ cal: Calendar) -> Int {
        marks.first { $0.day == cal.dayKey(date) }?.amount ?? 0
    }

    mutating func mark(_ date: Date, amount: Int, in cal: Calendar) {
        let day = cal.dayKey(date)
        if let index = marks.firstIndex(where: { $0.day == day }) {
            if amount <= 0 { marks.remove(at: index) } else { marks[index].amount = amount }
        } else if amount > 0 {
            marks.append(HabitCompletion(day: day, amount: amount))
        }
    }
}

struct GoalMilestone: Entity {
    var id = UUID()
    var title = ""
    var done = false
}

struct GoalChange: Entity {
    var id = UUID()
    var date: Date
    var fraction: Double
}

struct Goal: Codable, Equatable, Sendable {
    var target = 100
    var value = 0
    var automatic = false
    var milestones: [GoalMilestone] = []
    var history: [GoalChange] = []
}

struct JournalEntry: Codable, Equatable, Sendable {
    var mood: Int?
    var gratitude = ""
    var reflection = ""
    var thoughts = ""
}

struct Note: Codable, Equatable, Sendable {
    var pinned = false
}

enum Details: Codable, Equatable, Sendable {
    case task(PlannerTask), habit(Habit), goal(Goal), note(Note), journal(JournalEntry), event
}

/// Shared schedule, metadata and media belong to a single aggregate, never to separate mutable copies.
struct Item: Entity {
    var id = UUID()
    var created: Date
    var modified: Date
    var title = ""
    var text = ""
    var archived = false
    var category: UUID?
    var tags: [UUID] = []
    var date: Date?
    var timed = false
    var end: Date?
    var deadline: Date?
    var reminders: [Reminder] = []
    var checklist: [Subtask] = []
    var photos: [AttachmentMetadata] = []
    var symbol: String
    var color: Int?
    private var details: Details

    init(_ kind: Kind, title: String = "", date: Date? = nil, now: Date = .now) {
        created = now
        modified = now
        self.title = title
        self.date = date
        symbol = kind.symbol
        switch kind {
        case .task: details = .task(PlannerTask())
        case .habit: details = .habit(Habit())
        case .goal: details = .goal(Goal())
        case .note: details = .note(Note())
        case .journal: details = .journal(JournalEntry())
        case .event: details = .event
        }
        if [.event, .journal, .habit].contains(kind) && date == nil { self.date = now }
    }

    var kind: Kind {
        switch details {
        case .task: .task
        case .event: .event
        case .goal: .goal
        case .habit: .habit
        case .journal: .journal
        case .note: .note
        }
    }
    var task: PlannerTask {
        get { if case let .task(t) = details { return t }; return PlannerTask() }
        set { if kind == .task { details = .task(newValue) } }
    }
    var habit: Habit {
        get { if case let .habit(h) = details { return h }; return Habit() }
        set { if kind == .habit { details = .habit(newValue) } }
    }
    var goal: Goal {
        get { if case let .goal(g) = details { return g }; return Goal() }
        set { if kind == .goal { details = .goal(newValue) } }
    }
    var journal: JournalEntry {
        get { if case let .journal(j) = details { return j }; return JournalEntry() }
        set { if kind == .journal { details = .journal(newValue) } }
    }
    var note: Note {
        get { if case let .note(n) = details { return n }; return Note() }
        set { if kind == .note { details = .note(newValue) } }
    }
    var done: Bool { task.completion != nil }
    var due: Date? { date ?? deadline }
    func late(_ now: Date, _ c: Calendar) -> Bool {
        guard kind == .task, !done, !archived else { return false }
        if let deadline { return deadline < now }
        return date.map { $0 < c.startOfDay(for: now) } ?? false
    }
    func scheduled(_ day: Date, _ c: Calendar) -> Bool {
        guard let start = due else { return false }
        if kind == .habit {
            return c.startOfDay(for: start) <= c.startOfDay(for: day)
                && habit.weekdays.contains(c.component(.weekday, from: day))
        }
        if kind == .event, let end {
            return start < c.addDays(1, to: c.startOfDay(for: day)) && end > c.startOfDay(for: day)
        }
        return c.isDate(start, inSameDayAs: day)
    }

    mutating func move(to day: Date, in c: Calendar) {
        let from = date ?? deadline ?? day
        let delta = c.daysBetween(from, day)
        let newDate = c.addDays(delta, to: from)
        date = newDate
        if let finish = end {
            let moved = c.addDays(delta, to: finish)
            end = moved > newDate ? moved : newDate.addingTimeInterval(max(60, finish.timeIntervalSince(from)))
        }
        deadline = deadline.map { c.addDays(delta, to: $0) }
        reminders = reminders.map {
            var reminder = $0
            reminder.date = c.addDays(delta, to: reminder.date)
            return reminder
        }
    }

    func copyForCreation(now: Date) -> Item {
        var item = self
        item.id = UUID()
        item.created = now
        item.modified = now
        item.archived = false
        item.task.completion = nil
        item.task.series = nil
        item.task.actual = 0
        item.task.underway = false
        item.goal.history = []
        item.habit.marks = []
        item.reminders.removeAll { $0.snoozed }
        for i in item.checklist.indices { item.checklist[i].done = false }
        for i in item.task.subtasks.indices { item.task.subtasks[i].done = false }
        return item
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
