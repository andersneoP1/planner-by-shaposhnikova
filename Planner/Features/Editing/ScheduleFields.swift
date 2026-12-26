import SwiftUI

struct ScheduleFields: View {
    @Binding var item: Item
    @Environment(Planner.self) var app

    var body: some View {
        Section(localized("schedule")) {
            if item.kind == .task {
                Toggle(
                    localized("Date"),
                    isOn: Binding(
                        get: { item.date != nil },
                        set: {
                            item.date = $0 ? app.now : nil
                            if !$0 { item.end = nil; item.timed = false; item.task.rule = RecurrenceRule() }
                        }))
            }
            if item.date != nil && item.kind != .goal {
                if [.task, .event].contains(item.kind) {
                    Toggle(localized("Time"), isOn: $item.timed).onChange(of: item.timed) { _, on in
                        if !on {
                            item.end = nil
                        } else if item.kind == .event {
                            item.end = item.date?.addingTimeInterval(3600)
                        }
                    }
                }
                DatePicker(
                    localized("Start"),
                    selection: Binding(
                        get: { item.date ?? app.now },
                        set: { value in
                            let old = item.date ?? app.now
                            if let end = item.end { item.end = value.addingTimeInterval(end.timeIntervalSince(old)) }
                            item.date = value
                        }), displayedComponents: item.timed ? [.date, .hourAndMinute] : [.date])
                if item.timed {
                    OptionalDate(key: "End", date: $item.end, fallback: (item.date ?? app.now).addingTimeInterval(3600))
                    if let end = item.end, end <= (item.date ?? app.now) { Text(localized("endError")) }
                }
            }
            if [.task, .goal].contains(item.kind) {
                OptionalDate(
                    key: "Deadline", date: $item.deadline, fallback: (item.date ?? app.now).addingTimeInterval(3600))
            }
        }.paperRow()
        if item.kind == .task && item.date != nil {
            Section(localized("Repeat")) {
                Picker(localized("Repeat"), selection: $item.task.rule.frequency) {
                    ForEach(Frequency.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
                }
                if item.task.rule.frequency != .never {
                    Stepper(
                        "\(localized("Interval")) · \(item.task.rule.interval)", value: $item.task.rule.interval,
                        in: 1...365)
                    if item.task.rule.frequency == .custom { WeekdayPicker(days: $item.task.rule.weekdays) }
                    OptionalDate(
                        key: "Until", date: $item.task.rule.until,
                        fallback: app.calendar.addDays(30, to: item.date ?? app.now), timed: false)
                }
            }.paperRow()
        }
    }
}

struct OptionalDate: View {
    let key: String
    @Binding var date: Date?
    let fallback: Date
    var timed = true
    var body: some View {
        Toggle(localized(key), isOn: Binding(get: { date != nil }, set: { date = $0 ? fallback : nil }))
        if date != nil {
            DatePicker(
                localized(key), selection: Binding(get: { date ?? fallback }, set: { date = $0 }),
                displayedComponents: timed ? [.date, .hourAndMinute] : [.date])
        }
    }
}

struct WeekdayPicker: View {
    @Binding var days: Set<Int>
    @Environment(Planner.self) var app
    var body: some View {
        let c = app.calendar
        let labels = c.weekdaySymbols
        ForEach(c.week(app.now), id: \.self) { date in
            let i = c.component(.weekday, from: date)
            Toggle(
                labels[i - 1],
                isOn: Binding(
                    get: { days.contains(i) },
                    set: { value in
                        if value { days.insert(i) } else { days.remove(i) }
                    }))
        }
        if days.isEmpty { Text(localized("Select a day")).foregroundStyle(.secondary) }
    }
}

struct ReminderFields: View {
    @Binding var item: Item
    @Environment(Planner.self) var app
    var type: AlertType { item.kind == .habit ? .habit : item.kind == .goal ? .goal : .task }
    var body: some View {
        Section(localized("Reminders")) {
            ForEach($item.reminders) { $reminder in
                DatePicker(
                    localized("Time"), selection: $reminder.date,
                    displayedComponents: item.kind == .habit ? [.hourAndMinute] : [.date, .hourAndMinute])
            }.onDelete { item.reminders.remove(atOffsets: $0) }
            if item.reminders.count < 8 {
                Button(localized("Add reminder"), systemImage: "bell.badge") {
                    let date = max(item.due ?? app.now, Date.now.addingTimeInterval(600))
                    item.reminders.append(Reminder(date: date))
                }
            }
            if !item.reminders.isEmpty && !app.prefs.alerts.contains(type) {
                NavigationLink(localized("Enable alerts")) { NotificationSettings() }
            }
        }.paperRow()
    }
}

struct TaskFields: View {
    @Binding var item: Item
    @Environment(Planner.self) var app
    var body: some View {
        Section {
            Picker(localized("priority"), selection: $item.task.priority) {
                ForEach(Priority.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
            }
            if !item.done { Toggle(localized("Underway"), isOn: $item.task.underway) }
            Stepper(
                "\(localized("Estimate")) · \(item.task.estimate) \(localized("min"))", value: $item.task.estimate,
                in: 0...1440, step: 5)
            LabeledContent(localized("Actual"), value: "\(item.task.actual / 60) \(localized("min"))")
            Picker(localized("goal"), selection: $item.task.goalID) {
                Text(localized("None")).tag(nil as UUID?)
                ForEach(app.book.items.filter { $0.kind == .goal }) { Text($0.title).tag(Optional($0.id)) }
            }
            if let completion = item.task.completion {
                LabeledContent(localized("completed"), value: app.prefs.format(completion.date))
            }
            LabeledContent(localized("Created"), value: app.prefs.format(item.created))
        }.paperRow()
        Checklist(rows: $item.task.subtasks, nested: true)
    }
}
