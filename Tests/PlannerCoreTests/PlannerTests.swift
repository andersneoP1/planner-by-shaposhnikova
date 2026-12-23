import Foundation
import Testing
#if SWIFT_PACKAGE
    @testable import PlannerCore
#else
    @testable import Luma
#endif

let fixed = Date(timeIntervalSince1970: 1_735_732_800)

@Test func taskLifecycle() throws {
    var book = Book()
    var item = Item(.task, title: "Test", date: fixed)
    item.task.rule.frequency = .monthly
    book.upsert(item)
    book.setDone(item.id, true)
    book.setDone(item.id, true)
    #expect(book.items.count == 2)
    let next = try #require(book.items.last)
    #expect(next.date != item.date)
    #expect(book.items.first?.done == true)
    book.setDone(item.id, false)
    #expect(book.items.count == 1)
    book.setDone(item.id, true)
    var edited = try #require(book.items.last)
    edited.title = "Edit"
    book.upsert(edited, now: Date.now.addingTimeInterval(10))
    book.setDone(item.id, false)
    book.setDone(item.id, true)
    #expect(book.items.count == 2)
    #expect(book.tasks(.inbox, now: fixed).first?.title == "Edit")
}

@Test func recurrence() throws {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    let start = try #require(c.date(from: DateComponents(year: 2024, month: 1, day: 31, hour: 9)))
    let rule = RecurrenceRule(frequency: .monthly, anchor: start)
    let feb = try #require(rule.next(after: start, in: c))
    let mar = try #require(rule.next(after: feb, in: c))
    #expect(c.dayKey(feb) == 20240229)
    #expect(c.dayKey(mar) == 20240331)
    #expect(c.component(.hour, from: mar) == 9)
    let daylight = try #require(c.date(from: DateComponents(year: 2024, month: 3, day: 9, hour: 2, minute: 30)))
    let daily = RecurrenceRule(frequency: .daily, anchor: daylight)
    let next = try #require(daily.next(after: daylight, in: c))
    #expect(c.component(.hour, from: next) == 3)
    let after = try #require(daily.next(after: next, in: c))
    #expect(c.component(.hour, from: after) == 2)
}

@Test func focusRestoration() throws {
    var b = Book()
    b.clock.start(at: fixed, settings: b.prefs.focus)
    b.clock.pause(at: fixed.addingTimeInterval(300))
    b = try JSONDecoder().decode(Book.self, from: JSONEncoder().encode(b))
    #expect(b.clock.remaining(at: fixed.addingTimeInterval(5000)) == 1200)
    b.clock.resume(at: fixed.addingTimeInterval(5000))
    b.settle(at: fixed.addingTimeInterval(7000))
    b.settle(at: fixed.addingTimeInterval(7000))
    #expect(b.sessions.count == 1)
    #expect(b.sessions.first?.seconds == 1500)
    #expect(b.clock.phase == .short)
}
