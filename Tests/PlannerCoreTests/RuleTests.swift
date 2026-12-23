import Foundation
import Testing
#if SWIFT_PACKAGE
    @testable import PlannerCore
#else
    @testable import Luma
#endif

private func date(_ year: Int, _ month: Int, _ day: Int, in c: Calendar) throws -> Date {
    try #require(c.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
}

@Test func leapDayReturns() throws {
    let c = Book().calendar
    let day = try date(2024, 2, 29, in: c)
    let rule = RecurrenceRule(frequency: .yearly, anchor: day)
    var next = day
    for _ in 1...4 { next = try #require(rule.next(after: next, in: c)) }
    #expect(c.dayKey(next) == 20280229)
}

@Test func customRuleAndCutoff() throws {
    let c = Book().calendar
    let monday = try date(2025, 1, 6, in: c)
    let rule = RecurrenceRule(frequency: .custom, interval: 2, weekdays: [2, 5], anchor: monday)
    let thursday = try #require(rule.next(after: monday, in: c))
    #expect(c.daysBetween(monday, thursday) == 3)
    let next = try #require(rule.next(after: thursday, in: c))
    #expect(c.daysBetween(monday, next) == 14)
    let cutoff = RecurrenceRule(frequency: .weekly, until: c.addDays(6, to: monday))
    #expect(cutoff.next(after: monday, in: c) == nil)
    #expect(RecurrenceRule(frequency: .custom, weekdays: []).next(after: monday, in: c) == nil)
}

@Test func weekdayScheduleSkipsWeekend() throws {
    let c = Book().calendar
    let friday = try date(2025, 1, 3, in: c)
    let monday = try #require(RecurrenceRule(frequency: .weekdays).next(after: friday, in: c))
    #expect(c.daysBetween(friday, monday) == 3)
    var habit = Item(.habit, title: "Walk", date: friday)
    habit.habit.target = 3
    habit.habit.weekdays = Set(2...6)
    habit.habit.mark(friday, amount: 3, in: c)
    habit.habit.mark(monday, amount: 2, in: c)
    #expect(Streak(habit, through: monday, calendar: c).current == 1)
    habit.habit.mark(monday, amount: 3, in: c)
    let streak = Streak(habit, through: monday, calendar: c)
    #expect(streak.best == 2 && streak.rate == 1)
    #expect(Streak(habit, through: c.addDays(2, to: monday), calendar: c).current == 0)
    habit.habit.mark(friday, amount: 0, in: c)
    #expect(habit.habit.marks.count == 1)
}

@Test func weekStartAndZone() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let local = try date(2025, 4, 6, in: cal)
    for weekday in 1...7 {
        cal.firstWeekday = weekday
        #expect(cal.component(.weekday, from: cal.week(local)[0]) == weekday)
    }
    cal.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(cal.dayKey(local) == 20250405)
}

@Test func goalLinkAndRemoval() throws {
    var book = Book()
    var goal = Item(.goal, title: "Trip")
    goal.goal.automatic = true
    goal.goal.milestones = [.init(title: "Plan", done: true)]
    var task = Item(.task, title: "Pack")
    task.task.goalID = goal.id
    book.upsert(goal)
    book.upsert(task)
    #expect(book.fraction(goal) == 0.5)
    book.setDone(task.id, true)
    #expect(book.fraction(goal) == 1)
    #expect(book.item(goal.id)?.goal.history.count == 3)
    book.delete([goal.id])
    #expect(book.item(task.id)?.task.goalID == nil)
    try book.validate()
}

@Test func inboxAndSort() {
    var book = Book()
    let c = book.calendar
    let category = Category(name: "Travel")
    book.categories = [category]
    var first = Item(.task, title: "Beta", date: fixed)
    first.category = category.id
    var second = Item(.task, title: "Alpha", date: c.addDays(1, to: fixed))
    second.task.priority = .high
    book.upsert(first)
    book.upsert(second)
    book.upsert(Item(.task, title: "Later"))
    #expect(book.tasks(.undated, now: fixed).count == 1)
    #expect(book.tasks(.tomorrow, now: fixed).first?.id == second.id)
    #expect(book.tasks(.inbox, now: fixed, sort: .priority).first?.id == second.id)
    #expect(book.tasks(.inbox, now: fixed, sort: .alphabet).first?.id == second.id)
    #expect(book.tasks(.category, now: fixed, category: category.id).first?.id == first.id)
    #expect(book.matches(first, query: "travel", unlocked: false))
    first.archived = true
    book.upsert(first)
    #expect(book.tasks(.archive, now: fixed).count == 1)
    #expect(book.tasks(.inbox, now: fixed).count == 2)
}

@Test func reminderReconciliation() {
    var book = Book()
    book.prefs.alerts = Set(AlertType.allCases)
    var item = Item(.task, title: "Pay")
    item.reminders = [Reminder(date: fixed.addingTimeInterval(-1)), Reminder(date: fixed.addingTimeInterval(400))]
    book.upsert(item)
    let before = AlertPlan.queue(book, now: fixed)
    #expect(before.filter { $0.item == item.id }.count == 1)
    #expect(AlertPlan.queue(book, now: fixed) == before)
    book.setDone(item.id, true, now: fixed)
    #expect(!AlertPlan.queue(book, now: fixed).contains { $0.item == item.id })
    book.prefs.alerts = []
    #expect(AlertPlan.queue(book, now: fixed).isEmpty)
}

@Test func notificationBudgetAndFocus() {
    var b = Book()
    b.prefs.alerts = [.task, .focus]
    b.clock.start(at: fixed, settings: b.prefs.focus)
    for i in 1...70 {
        var item = Item(.task, title: "A")
        item.reminders = [Reminder(date: fixed.addingTimeInterval(Double(i)))]
        b.upsert(item)
    }
    let queue = AlertPlan.queue(b, now: fixed)
    #expect(queue.count == 60)
    #expect(queue.last?.type == .focus)
    #expect(Set(queue.map(\.id)).count == 60)
}

@Test func pomodoroCyclesAndPartialStop() {
    var b = Book()
    let task = Item(.task, title: "Focus")
    b.upsert(task)
    b.prefs.focus = FocusSettings(work: 1, short: 1, long: 3, cycles: 2)
    b.clock.taskID = task.id
    for i in 0..<3 {
        b.clock.start(at: fixed.addingTimeInterval(Double(i * 60)), settings: b.prefs.focus)
        b.settle(at: fixed.addingTimeInterval(Double((i + 1) * 60)))
    }
    #expect(b.clock.phase == .long)
    #expect(b.item(task.id)?.task.actual == 120)
    b.clock.start(at: fixed.addingTimeInterval(180), settings: b.prefs.focus)
    b.settle(at: fixed.addingTimeInterval(360))
    #expect(b.clock.phase == .work && b.clock.count == 0)
    b.clock.start(at: fixed.addingTimeInterval(360), settings: b.prefs.focus)
    b.settle(at: fixed.addingTimeInterval(380), stop: true)
    #expect(b.item(task.id)?.task.actual == 140)
    #expect(b.sessions.last?.full == false)
}

@Test func analyticsSeparatesPlanAndActivity() throws {
    var b = Book()
    let c = b.calendar
    let first = try date(2025, 1, 6, in: c)
    let today = c.addDays(1, to: first)
    let scheduled = Item(.task, title: "Day", date: first)
    let uncategorized = Item(.task, title: "Extra")
    let late = Item(.task, title: "Missed", date: first)
    var journal = Item(.journal, title: "Private", date: first)
    journal.journal.mood = 5
    b.items = [scheduled, uncategorized, late, journal]
    b.prefs.protectJournal = true
    b.setDone(scheduled.id, true, now: first)
    b.setDone(uncategorized.id, true, now: today)
    let range = Period.week.range(now: today, start: first, end: today, in: c)
    let report = Report(b, range: range, now: today, unlocked: false)
    #expect(report.done == 2 && report.rate == 0.5)
    #expect(report.days.count == 2 && report.late == 1)
    #expect(report.days.first?.mood == nil)
    #expect(!b.matches(journal, query: "Private", unlocked: false))
    #expect(Report(b, range: range, now: today, unlocked: true).days.first?.mood == 5)
    #expect(b.matches(journal, query: "Private", unlocked: true))
}

@Test func moveAcrossDSTPreservesPositiveDuration() throws {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    let start = try #require(c.date(from: DateComponents(year: 2025, month: 3, day: 8, hour: 2, minute: 30)))
    var item = Item(.event, title: "Meet", date: start)
    item.end = start.addingTimeInterval(3600)
    item.reminders = [.init(date: start.addingTimeInterval(-600))]
    item.move(to: c.addDays(1, to: start), in: c)
    let moved = try #require(item.date)
    let end = try #require(item.end)
    #expect(end > moved)
    #expect(c.dayKey(moved) == 20250309)
    #expect(c.dayKey(item.reminders[0].date) == 20250309)
}

@Test func completedDaysAreIndependentAcrossSeries() throws {
    var b = Book()
    var task = Item(.task, title: "Check in", date: fixed)
    task.task.rule.frequency = .daily
    task.task.subtasks = [Subtask(title: "Sign", done: true)]
    b.upsert(task, now: fixed)
    for i in 0..<14 {
        let open = try #require(b.tasks(.inbox, now: fixed).first)
        b.setDone(open.id, true, now: b.calendar.addDays(i, to: fixed))
    }
    #expect(b.tasks(.completed, now: fixed).count == 14)
    #expect(b.tasks(.inbox, now: fixed).count == 1)
    #expect(b.items.last?.task.subtasks.first?.done == false)
    #expect(b.items.first?.task.subtasks.first?.done == true)
    #expect(Set(b.items.compactMap(\.task.series)).count == 1)
    #expect(try Backup.decode(b.export(.backup)) == b)
}

@Test func replacingOrRemovingReminderRebuildsQueue() throws {
    var b = Book()
    b.prefs.alerts = [.habit]
    let day = try date(2026, 10, 5, in: b.calendar)
    var habit = Item(.habit, title: "Learn", date: day)
    habit.habit.weekdays = [2]
    habit.reminders = [Reminder(date: day.addingTimeInterval(3600))]
    b.upsert(habit)
    let planned = AlertPlan.queue(b, now: day)
    #expect(planned.count == 4)
    habit.habit.mark(day, amount: 1, in: b.calendar)
    b.upsert(habit)
    #expect(AlertPlan.queue(b, now: day).count == 3)
    b.delete([habit.id])
    #expect(AlertPlan.queue(b, now: day).isEmpty)
}

@Test func fullYearAndQuarter() throws {
    let c = Book().calendar
    let december = try date(2024, 12, 31, in: c)
    let year = Period.year.range(now: december, start: december, end: december, in: c)
    let quarter = Period.quarter.range(now: december, start: december, end: december, in: c)
    #expect(c.daysBetween(year.lowerBound, year.upperBound) == 366)
    #expect(c.dayKey(quarter.lowerBound) == 20241001)
    #expect(c.dayKey(quarter.upperBound) == 20250101)
    #expect(Report(Book(), range: year, now: december, unlocked: false).rate == 0)
}
