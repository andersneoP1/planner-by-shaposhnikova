import Foundation

enum TaskList: String, CaseIterable, Sendable {
    case inbox, today, tomorrow, upcoming, overdue, completed, archive, undated, category
}
enum SortOrder: String, CaseIterable, Sendable { case schedule, priority, newest, alphabet }

struct Book: Codable, Equatable, Sendable {
    var items: [Item] = []
    var categories: [Category] = []
    var tags: [Tag] = []
    var sessions: [FocusSession] = []
    var prefs = UserPreferences()
    var clock = FocusClock()

    var calendar: Calendar { prefs.calendar }
    func item(_ id: UUID?) -> Item? { items.first { $0.id == id } }
    func active(_ kind: Kind) -> [Item] { items.filter { !$0.archived && $0.kind == kind } }
    func linked(_ id: UUID) -> [Item] { items.filter { $0.kind == .task && $0.task.goalID == id } }
    func fraction(_ item: Item) -> Double {
        let goal = item.goal
        if !goal.automatic { return min(1, Double(goal.value) / Double(max(1, goal.target))) }
        let tasks = linked(item.id)
        let total = tasks.count + goal.milestones.count
        let done = tasks.filter(\.done).count + goal.milestones.filter(\.done).count
        return Double(done) / Double(max(total, 1))
    }

    mutating func recordProgress(at now: Date) {
        for index in items.indices where items[index].kind == .goal {
            let progress = fraction(items[index])
            if items[index].goal.history.last?.fraction != progress {
                items[index].goal.history.append(.init(date: now, fraction: progress))
                items[index].modified = now
            }
        }
    }

    mutating func upsert(_ item: Item, now: Date = .now) {
        var value = item
        value.modified = now
        if let i = items.firstIndex(where: { $0.id == item.id }) { items[i] = value } else { items.append(value) }
        if [.goal, .task].contains(item.kind) { recordProgress(at: now) }
    }

    mutating func delete(_ ids: Set<UUID>, now: Date = .now) {
        items.removeAll { ids.contains($0.id) }
        if let task = clock.taskID, ids.contains(task) { clock.taskID = nil }
        for i in items.indices where items[i].kind == .task {
            if let goal = items[i].task.goalID, ids.contains(goal) { items[i].task.goalID = nil }
            if let next = items[i].task.completion?.next, ids.contains(next) {
                items[i].task.completion?.next = nil
            }
        }
        for i in sessions.indices {
            if let id = sessions[i].taskID, ids.contains(id) { sessions[i].taskID = nil }
        }
        recordProgress(at: now)
    }

    mutating func setDone(_ id: UUID, _ done: Bool, now: Date = .now) {
        guard var current = item(id), current.kind == .task, current.done != done else { return }
        if done {
            var mark = TaskCompletion(date: now)
            if let start = current.date, current.task.rule.frequency != .never {
                current.task.series = current.task.series ?? id
                if current.task.rule.anchor == nil { current.task.rule.anchor = start }
                let alreadyOpen = items.contains { $0.id != id && !$0.done && $0.task.series == current.task.series }
                if !alreadyOpen, let next = current.task.rule.next(after: start, in: calendar),
                    !items.contains(where: {
                        $0.task.series == current.task.series && ($0.date ?? .distantPast) >= next
                    })
                {
                    var successor = current.copyForCreation(now: now)
                    successor.task.series = current.task.series
                    successor.move(to: next, in: calendar)
                    successor.date = next
                    if let end = successor.end, end <= next, let initialEnd = current.end {
                        successor.end = next.addingTimeInterval(max(60, initialEnd.timeIntervalSince(start)))
                    }
                    mark.next = successor.id
                    items.append(successor)
                }
            }
            current.task.completion = mark
            current.task.underway = false
        } else {
            if let next = item(current.task.completion?.next), !next.done,
                next.created == next.modified, clock.taskID != next.id,
                !sessions.contains(where: { $0.taskID == next.id })
            {
                items.removeAll { $0.id == next.id }
            }
            current.task.completion = nil
        }
        upsert(current, now: now)
    }

    mutating func settle(at now: Date = .now, stop: Bool = false) {
        guard let session = clock.finish(at: now, settings: prefs.focus, stop: stop) else { return }
        sessions.append(session)
        if session.phase == .work, var item = item(session.taskID) {
            item.task.actual += session.seconds
            upsert(item, now: now)
        }
    }

    func tasks(_ list: TaskList, now: Date, category: UUID? = nil, sort: SortOrder = .schedule) -> [Item] {
        let c = calendar
        return items.filter { item in
            guard item.kind == .task else { return false }
            if list == .archive { return item.archived }
            guard !item.archived else { return false }
            if list == .completed { return item.done }
            guard !item.done else { return false }
            switch list {
            case .inbox: return true
            case .today: return item.scheduled(now, c)
            case .tomorrow: return item.scheduled(c.addDays(1, to: now), c)
            case .upcoming: return (item.due ?? .distantPast) >= c.startOfDay(for: c.addDays(1, to: now))
            case .overdue: return item.late(now, c)
            case .undated: return item.due == nil
            case .category: return item.category == category
            case .archive, .completed: return false
            }
        }.sorted { a, b in
            switch sort {
            case .schedule: (a.due ?? .distantFuture) < (b.due ?? .distantFuture)
            case .priority: a.task.priority.rank < b.task.priority.rank
            case .newest: a.created > b.created
            case .alphabet: a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
        }
    }

    func matches(_ item: Item, query: String, unlocked: Bool) -> Bool {
        guard unlocked || !prefs.protected(item.kind) else { return false }
        if query.clean.isEmpty { return true }
        var values = [item.title, item.text, item.journal.gratitude, item.journal.reflection, item.journal.thoughts]
        values += tags.filter { item.tags.contains($0.id) }.map(\.name)
        values += categories.filter { item.category == $0.id }.map(\.name)
        values += (item.checklist + item.task.subtasks).map(\.title)
        return values.contains { $0.localizedStandardContains(query.clean) }
    }
}
