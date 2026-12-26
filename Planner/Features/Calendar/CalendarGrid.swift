import SwiftUI

struct WeekStrip: View {
    let day: Date
    var tasks = true
    var events = true
    var apple = true
    @Environment(Planner.self) var app
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 0) {
            ForEach(app.calendar.week(day), id: \.self) { date in
                CalendarDayCell(date: date, label: true, tasks: tasks, events: events, apple: apple)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 25).onEnded { value in
                if abs(value.translation.width) > abs(value.translation.height) {
                    app.selected = app.calendar.addDays(value.translation.width > 0 ? -7 : 7, to: day)
                }
            })
    }
}

struct CalendarGrid: View {
    let first: Date
    var tasks: Bool
    var events: Bool
    var apple: Bool
    @Environment(Planner.self) var app
    var body: some View {
        let c = app.calendar
        let leading = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        let count = c.range(of: .day, in: .month, for: first)?.count ?? 30
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 7), spacing: 2) {
            ForEach(c.week(first), id: \.self) { date in
                Text(app.prefs.format(date, "short")).foregroundStyle(.secondary).font(.caption)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 1) }
            ForEach(1...count, id: \.self) { day in
                CalendarDayCell(
                    date: c.addDays(day - 1, to: first), label: false, tasks: tasks, events: events, apple: apple)
            }
        }
    }
}

struct CalendarDayCell: View {
    let date: Date
    let label: Bool
    let tasks: Bool
    let events: Bool
    let apple: Bool
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    @State private var targeted = false
    var body: some View {
        let c = app.calendar
        let selected = c.isDate(date, inSameDayAs: app.selected)
        let hasTask = tasks && app.book.items.contains { !$0.archived && $0.kind == .task && $0.scheduled(date, c) }
        let hasEvent =
            (events && app.book.items.contains { !$0.archived && $0.kind == .event && $0.scheduled(date, c) })
            || (apple && !app.events.on(date, c).isEmpty)
        Button {
            app.selected = date
        } label: {
            VStack(spacing: 4) {
                if label {
                    Text(app.prefs.format(date, "short").uppercased()).font(.caption2.weight(.medium))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                Text("\(c.component(.day, from: date))").font(Layout.serif(label ? 21 : 18, relativeTo: .body))
                    .lineLimit(1).minimumScaleFactor(0.55).monospacedDigit()
                HStack(spacing: 3) {
                    if hasTask { Circle().fill(selected ? p.onAccent : p.accent).frame(width: 5, height: 5) }
                    if hasEvent { Rectangle().fill(selected ? p.onAccent : p.positive).frame(width: 5, height: 5) }
                }.frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: label ? 70 : 44)
            .foregroundStyle(selected ? p.onAccent : p.ink)
            .background(selected ? p.accent : targeted ? p.accent.opacity(0.18) : .clear, in: Capsule())
            .overlay { if c.isDateInToday(date) && !selected { Capsule().strokeBorder(p.accent) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(app.prefs.format(date, "day"))
        .accessibilityValue((hasTask ? localized("tasks") : "") + " " + (hasEvent ? localized("agenda") : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu { CreateMenu(date: date) }
        .dropDestination(for: String.self) { values, _ in
            guard let value = values.first, let id = UUID(uuidString: value), var item = app.book.item(id),
                [.task, .event].contains(item.kind)
            else { return false }
            item.move(to: date, in: c)
            item.task.rule.anchor = nil
            app.change { $0.upsert(item) }
            app.pulse()
            return true
        } isTargeted: {
            targeted = $0
        }
    }
}

struct MarkedMonth: View {
    @Binding var date: Date
    let start: Date?
    let end: Date?
    let marked: Set<Int>
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    private var c: Calendar { app.calendar }

    var body: some View {
        let first = c.dateInterval(of: .month, for: date)?.start ?? date
        let leading = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        let count = c.range(of: .day, in: .month, for: first)?.count ?? 30
        VStack {
            HStack {
                Button(localized("Previous"), systemImage: "chevron.left") { move(-1) }
                    .frame(width: 44, height: 44)
                    .disabled(start.map { first <= $0 } ?? false)
                Spacer()
                Text(app.prefs.format(date, "month").capitalized).font(Layout.subheading)
                Spacer()
                Button(localized("Next"), systemImage: "chevron.right") { move(1) }
                    .frame(width: 44, height: 44)
                    .disabled(end.map { c.addDays(count, to: first) > $0 } ?? false)
            }.labelStyle(.iconOnly)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(c.week(first), id: \.self) { value in
                    Text(app.prefs.format(value, "short")).font(.caption2).lineLimit(1).minimumScaleFactor(0.5)
                }
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(1...count, id: \.self) { number in
                    let value = c.addDays(number - 1, to: first)
                    let selected = c.isDate(value, inSameDayAs: date)
                    let markedDay = marked.contains(c.dayKey(value))
                    Button {
                        date = value
                    } label: {
                        VStack(spacing: 4) {
                            Text(String(number)).font(Layout.serif(17, relativeTo: .body)).minimumScaleFactor(0.6)
                                .lineLimit(1)
                            Circle().fill(markedDay ? p.positive : .clear).frame(width: 5, height: 5)
                        }.frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? p.accent.opacity(0.16) : .clear, in: Capsule())
                    }
                    .disabled(value < lower || value > upper)
                    .accessibilityLabel(app.prefs.format(value))
                    .accessibilityValue(markedDay ? localized("Entries") : "")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .buttonStyle(.borderless)
        .onAppear { date = min(upper, max(lower, date)) }
        .onChange(of: start) { _, _ in date = min(upper, max(lower, date)) }
    }

    private var upper: Date { end ?? .distantFuture }
    private var lower: Date { start.map { c.startOfDay(for: $0) } ?? .distantPast }
    private func move(_ step: Int) {
        if let value = c.date(byAdding: .month, value: step, to: date) { date = min(upper, max(lower, value)) }
    }
}
