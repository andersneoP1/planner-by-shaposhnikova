import SwiftUI

struct HabitFields: View {
    @Binding var item: Item
    @Environment(Planner.self) var app
    @State private var date = Date()
    var body: some View {
        Section(localized("Target")) {
            Stepper("\(localized("Target")) · \(item.habit.target)", value: $item.habit.target, in: 1...10000)
            TextField(localized("Unit"), text: $item.habit.unit)
            DisclosureGroup(localized("Weekdays")) { WeekdayPicker(days: $item.habit.weekdays) }
        }.paperRow()
        let c = app.calendar
        if let day = item.date, c.startOfDay(for: day) <= app.now {
            let streak = Streak(item, through: app.now, calendar: c)
            Section(localized("History")) {
                LabeledContent(localized("Streak"), value: "\(streak.current) · \(localized("Best")) \(streak.best)")
                ProgressBar(value: streak.rate)
                MarkedMonth(
                    date: $date, start: day, end: app.now,
                    marked: Set(item.habit.marks.filter { $0.amount >= item.habit.target }.map(\.day)))
                if item.scheduled(date, c) {
                    let amount = item.habit.amount(date, c)
                    Stepper(
                        "\(amount) / \(item.habit.target) \(item.habit.unit)",
                        value: Binding(get: { amount }, set: { item.habit.mark(date, amount: $0, in: c) }),
                        in: 0...1_000_000)
                } else {
                    Text(localized("Rest day")).foregroundStyle(.secondary)
                }
                let marks = item.habit.marks.sorted { $0.day > $1.day }
                ForEach(marks) { mark in
                    let parts = DateComponents(year: mark.day / 10000, month: mark.day / 100 % 100, day: mark.day % 100)
                    if let day = c.date(from: parts) {
                        Button {
                            date = day
                        } label: {
                            LabeledContent(app.prefs.format(day), value: "\(mark.amount) \(item.habit.unit)")
                        }
                    }
                }
            }.paperRow()
        }
    }
}

struct GoalFields: View {
    @Binding var item: Item
    @Environment(Planner.self) var app
    var body: some View {
        Section(localized("progress")) {
            let fraction = app.book.fraction(item)
            ProgressBar(value: fraction)
            Text(fraction, format: .percent.precision(.fractionLength(0)))
            Toggle(localized("Automatic"), isOn: $item.goal.automatic)
            if !item.goal.automatic {
                Stepper("\(localized("Target")) · \(item.goal.target)", value: $item.goal.target, in: 1...1_000_000)
                    .onChange(of: item.goal.target) { _, value in item.goal.value = min(item.goal.value, value) }
                Stepper(
                    "\(localized("Current")) · \(item.goal.value)", value: $item.goal.value, in: 0...item.goal.target)
                Button(localized("Complete"), systemImage: "flag.checkered") { item.goal.value = item.goal.target }
                    .disabled(item.goal.value >= item.goal.target)
            } else {
                Text(localized("goalFormula")).font(.footnote).foregroundStyle(.secondary)
            }
        }.paperRow()
        Section(localized("Milestones")) {
            ForEach($item.goal.milestones) { $step in
                Toggle(isOn: $step.done) { TextField(localized("Title"), text: $step.title) }
            }.onDelete { item.goal.milestones.remove(atOffsets: $0) }
            Button(localized("Add"), systemImage: "plus") { item.goal.milestones.append(GoalMilestone()) }
        }.paperRow()
        Section(localized("Linked tasks")) {
            let tasks = app.book.linked(item.id)
            if tasks.isEmpty { Text(localized("linkHint")).foregroundStyle(.secondary) }
            ForEach(tasks) { task in Label(task.title, systemImage: task.done ? "checkmark.circle.fill" : "circle") }
        }.paperRow()
        if !item.goal.history.isEmpty {
            Section(localized("History")) {
                ForEach(item.goal.history.reversed()) { change in
                    LabeledContent(
                        app.prefs.format(change.date),
                        value: change.fraction.formatted(.percent.precision(.fractionLength(1))))
                }
            }.paperRow()
        }
    }
}

struct JournalFields: View {
    @Binding var entry: JournalEntry
    var body: some View {
        Section(localized("Reflection")) {
            Picker(localized("Mood"), selection: $entry.mood) {
                Text(localized("None")).tag(nil as Int?)
                ForEach(1...5, id: \.self) { Text(localized("mood.\($0)")).tag(Optional($0)) }
            }
            TextField(localized("Gratitude"), text: $entry.gratitude, axis: .vertical)
            TextField(localized("review"), text: $entry.reflection, axis: .vertical)
            TextField(localized("Thoughts"), text: $entry.thoughts, axis: .vertical)
        }.paperRow()
    }
}
