import SwiftUI

enum CalendarMode: String, CaseIterable { case day, week, month, list }

struct CalendarView: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @State private var mode = CalendarMode.month
    @State private var tasks = true
    @State private var events = true
    @State private var apple = true

    var body: some View {
        let c = app.calendar
        let date = app.selected
        let first = c.dateInterval(of: .month, for: date)?.start ?? date
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: p.gap) {
                    PageHeading(title: localized("calendar"), motif: .monthBloom)
                    Picker(localized("calendar"), selection: $mode) {
                        ForEach(CalendarMode.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
                    }.pickerStyle(.segmented)
                    VStack(spacing: 10) {
                        HStack {
                            Button {
                                move(-1)
                            } label: {
                                Image(systemName: "chevron.left").frame(width: 44, height: 44)
                            }.accessibilityLabel(localized("Previous"))
                            Spacer(minLength: 0)
                            Text(app.prefs.format(date, "month").capitalized).font(Layout.heading)
                                .foregroundStyle(p.ink).multilineTextAlignment(.center)
                            Spacer(minLength: 0)
                            Button {
                                move(1)
                            } label: {
                                Image(systemName: "chevron.right").frame(width: 44, height: 44)
                            }.accessibilityLabel(localized("Next"))
                        }
                        if mode == .month {
                            CalendarGrid(first: first, tasks: tasks, events: events, apple: apple)
                        } else if mode == .week {
                            WeekStrip(day: date, tasks: tasks, events: events, apple: apple)
                            weekLoad
                        } else if mode == .day {
                            @Bindable var model = app
                            DatePicker(localized("Date"), selection: $model.selected, displayedComponents: .date)
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 10)
                    .background(p.sheet, in: .rect(cornerRadius: Layout.radius))
                    .overlay { RoundedRectangle(cornerRadius: Layout.radius).strokeBorder(p.rule, lineWidth: 0.6) }
                    if mode == .list {
                        ForEach(0..<30, id: \.self) { offset in
                            agenda(c.addDays(offset, to: date), always: offset == 0)
                        }
                    } else {
                        agenda(date, always: true)
                    }
                }.padding(.horizontal, Layout.gutter).padding(.bottom, 22)
            }
            .notebook(.blue)
            .journalTitle(localized("calendar"), brand: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(localized("today")) { app.selected = app.now } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle(localized("tasks"), isOn: $tasks)
                        Toggle(localized("agenda"), isOn: $events)
                        if app.prefs.appleCalendar { Toggle(localized("Apple Calendar"), isOn: $apple) }
                        NavigationLink(localized("Calendars")) { CalendarSettings() }
                    } label: {
                        Label(localized("Filter"), systemImage: "line.3.horizontal.decrease")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        CreateMenu(date: date)
                    } label: {
                        Label(localized("Add"), systemImage: "plus")
                    }
                }
            }
        }
    }

    private func move(_ direction: Int) {
        let step: Calendar.Component = mode == .month ? .month : mode == .week ? .weekOfYear : .day
        let delta = mode == .list ? 30 * direction : direction
        if let date = app.calendar.date(byAdding: step, value: delta, to: app.selected) { app.selected = date }
    }

    private func entries(_ day: Date) -> [Item] {
        app.book.items.filter { item in
            !item.archived && ((item.kind == .event && events) || (item.kind == .task && tasks))
                && item.scheduled(day, app.calendar)
        }.sorted { ($0.date ?? day) < ($1.date ?? day) }
    }

    private var weekLoad: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(app.calendar.week(app.selected), id: \.self) { date in
                let count = entries(date).count + (apple ? app.events.on(date, app.calendar).count : 0)
                VStack {
                    Text("\(count)").font(.caption.monospacedDigit())
                    Capsule().fill(p.accent.gradient).frame(height: CGFloat(min(10, count) * 4 + 2))
                }.frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine).accessibilityLabel(app.prefs.format(date))
                    .accessibilityValue(String(count))
            }
        }
    }

    @ViewBuilder private func agenda(_ date: Date, always: Bool) -> some View {
        let local = entries(date)
        let system = apple ? app.events.on(date, app.calendar) : []
        let lines = (local.map { Line.local($0) } + system.map { Line.apple($0) }).sorted { $0.sort < $1.sort }
        if always || !lines.isEmpty {
            SectionHeaderDate(date: date)
            if lines.isEmpty { EmptyStateView(key: "No events", illustration: .freeDateBloom) }
            if mode == .day {
                DayLoad(lines: lines, date: date)
            }
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 4) {
                    if line.sort != Date.distantPast {
                        Text(line.time(app.prefs)).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(
                            p.accent)
                    } else {
                        Text(localized("All day")).font(.caption).foregroundStyle(p.muted)
                    }
                    switch line {
                    case .local(let item): TaskRow(item: item, showDate: false).draggable(item.id.uuidString)
                    case .apple(let external): OutsideRow(event: external)
                    }
                }.surface()
            }
        }
    }
}

private enum Line: Identifiable {
    case local(Item), apple(OutsideEvent)
    var id: String {
        switch self {
        case .local(let item): item.id.uuidString;
        case .apple(let event): event.id
        }
    }
    var sort: Date {
        switch self {
        case .local(let item): item.timed ? item.date ?? .distantPast : .distantPast
        case .apple(let event): event.allDay ? .distantPast : event.start
        }
    }
    var end: Date {
        switch self {
        case .local(let item): item.end ?? sort.addingTimeInterval(Double(max(item.task.estimate, 1)) * 60)
        case .apple(let event): event.end
        }
    }
    func time(_ prefs: UserPreferences) -> String {
        prefs.format(sort, "time") + " – " + prefs.format(end, "time")
    }
}

private struct DayLoad: View {
    let lines: [Line]
    let date: Date
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    var body: some View {
        let start = app.calendar.startOfDay(for: date)
        let end = app.calendar.addDays(1, to: start)
        let hours = Int(end.timeIntervalSince(start) / 3600)
        HStack(spacing: 2) {
            ForEach(0..<max(0, hours), id: \.self) { i in
                let hour = start.addingTimeInterval(Double(i * 3600))
                let count = lines.filter {
                    $0.sort != .distantPast && $0.sort < hour.addingTimeInterval(3600) && $0.end > hour
                }.count
                Capsule().fill(count > 1 ? p.warning : count == 1 ? p.accent : p.muted.opacity(0.18))
                    .frame(height: count > 0 ? 24 : 12)
                    .accessibilityLabel(app.prefs.format(hour, "time")).accessibilityValue(String(count))
            }
        }
        HStack {
            ForEach([0, 6, 12, 18], id: \.self) { h in
                Text(String(format: "%02d", h)).font(.caption2).monospacedDigit()
                Spacer()
            }
        }.accessibilityHidden(true)
    }
}

private struct SectionHeaderDate: View {
    let date: Date
    @Environment(Planner.self) var app
    var body: some View {
        HStack {
            let label = app.prefs.format(date, "day")
            Text(label.prefix(1).uppercased() + String(label.dropFirst())).font(Layout.subheading)
            Spacer()
            Button(localized("Add"), systemImage: "plus.circle") { app.create(.task, date: date) }.labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
    }
}

struct OutsideRow: View {
    let event: OutsideEvent
    @Environment(Planner.self) var app
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(event.title, systemImage: "calendar")
            Text((event.allDay ? localized("All day") : app.prefs.format(event.start, "time")) + " · " + event.calendar)
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
