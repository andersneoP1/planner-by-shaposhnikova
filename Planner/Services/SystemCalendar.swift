@preconcurrency import EventKit
import Observation
import Foundation

struct OutsideEvent: Identifiable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendar: String
}

struct OutsideCalendar: Sendable {
    let calendarIdentifier: String
    let title: String
}

private actor EventReader {
    private let store = EKEventStore()

    func authorize() async throws -> Bool { try await store.requestFullAccessToEvents() }

    func read(_ selected: Date, prefs: UserPreferences) -> ([OutsideCalendar], [OutsideEvent]) {
        let sources = store.calendars(for: .event)
        let calendars = sources.map { OutsideCalendar(calendarIdentifier: $0.calendarIdentifier, title: $0.title) }
        let active = sources.filter { !prefs.hiddenCalendars.contains($0.calendarIdentifier) }
        guard !active.isEmpty else { return (calendars, []) }
        let c = prefs.calendar
        let query = store.predicateForEvents(
            withStart: c.addDays(-45, to: selected), end: c.addDays(46, to: selected), calendars: active)
        var seen = Set<String>()
        let events: [OutsideEvent] = store.events(matching: query).compactMap { event in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            let key = "\(event.calendarItemIdentifier)-\(start.timeIntervalSinceReferenceDate)"
            guard seen.insert(key).inserted else { return nil }
            return OutsideEvent(
                id: key, title: event.title ?? localized("event"), start: start, end: end,
                allDay: event.isAllDay, calendar: event.calendar.title)
        }
        return (calendars, events.sorted { $0.start < $1.start })
    }
}

@MainActor @Observable final class SystemCalendar {
    private let reader = EventReader()
    @ObservationIgnored private var current: Task<Void, Never>?
    @ObservationIgnored private var last: Query?
    private struct Query: Equatable {
        let day: Int
        let zone: String
        let hidden: Set<String>
    }
    var calendars: [OutsideCalendar] = []
    var events: [OutsideEvent] = []
    var denied = false

    func authorize() async throws -> Bool {
        let allowed = try await reader.authorize()
        denied = !allowed
        return allowed
    }

    func reload(_ selected: Date, prefs: UserPreferences, force: Bool = false) {
        guard prefs.appleCalendar, EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            current?.cancel()
            last = nil
            denied = prefs.appleCalendar
            calendars = []
            events = []
            return
        }
        denied = false
        let query = Query(
            day: prefs.calendar.dayKey(selected), zone: prefs.calendar.timeZone.identifier,
            hidden: prefs.hiddenCalendars)
        guard force || last != query else { return }
        last = query
        current?.cancel()
        current = Task {
            let result = await reader.read(selected, prefs: prefs)
            guard !Task.isCancelled else { return }
            calendars = result.0
            events = result.1
        }
    }

    func on(_ day: Date, _ c: Calendar) -> [OutsideEvent] {
        let start = c.startOfDay(for: day)
        let end = c.addDays(1, to: start)
        return events.filter { $0.start < end && $0.end > start }
    }
}
