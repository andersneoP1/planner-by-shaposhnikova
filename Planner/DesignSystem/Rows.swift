import SwiftUI

struct TaskRow: View {
    let item: Item
    var showDate = true
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @State private var removing = false
    @State private var moving = false
    @State private var day = Date()
    private var color: Color {
        let custom = item.color ?? app.book.categories.first { $0.id == item.category }?.color
        return custom.map { Color(rgb: $0) } ?? p.accent
    }

    var body: some View {
        HStack(spacing: 8) {
            if item.kind == .task {
                Button {
                    app.complete(item)
                } label: {
                    Image(
                        systemName: item.done
                            ? "checkmark.circle.fill" : item.task.underway ? "circle.dotted" : "circle"
                    )
                    .font(.title2).foregroundStyle(item.done ? p.positive : p.accent)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(localized(item.done ? "Reopen" : "Complete") + " " + item.title)
                    .accessibilityIdentifier("complete.\(item.title)")
            }
            Button {
                app.open(item)
            } label: {
                HStack(spacing: 10) {
                    if item.kind != .task {
                        TintedSymbol(symbol: item.symbol, pigment: Botanical.page(for: item.kind).pigment)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.title).font(.body.weight(.medium)).strikethrough(item.done)
                            .foregroundStyle(item.done ? p.muted : p.ink).multilineTextAlignment(.leading)
                        if let line = caption {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                if item.color != nil || item.category != nil {
                                    Circle().fill(color).frame(width: 8, height: 8)
                                }
                                Text(line).font(.caption).foregroundStyle(
                                    item.late(app.now, app.calendar) ? p.warning : p.muted)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    if item.task.priority == .high {
                        Image(systemName: "flag.fill").foregroundStyle(p.warning).accessibilityLabel(localized("high"))
                    }
                    if item.note.pinned { Image(systemName: "pin.fill").accessibilityLabel(localized("Pin")) }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .swipeActions(edge: .leading) {
            if item.kind == .task {
                Button(localized(item.done ? "Reopen" : "Complete"), systemImage: "checkmark") { app.complete(item) }
                    .tint(p.positive)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(localized("Delete"), systemImage: "trash", role: .destructive) { removing = true }
            Button(localized(item.archived ? "Restore" : "Archive"), systemImage: "archivebox") { archive() }
        }
        .contextMenu {
            Button(localized("Edit"), systemImage: "pencil") { app.open(item) }
            Button(localized("Duplicate"), systemImage: "plus.square.on.square") {
                app.open(item.copyForCreation(now: .now))
            }
            if [.task, .event].contains(item.kind) {
                Button(localized("Move"), systemImage: "calendar") {
                    day = item.date ?? app.now; moving = true
                }
            }
            Button(localized(item.archived ? "Restore" : "Archive"), systemImage: "archivebox") { archive() }
            Button(localized("Delete"), systemImage: "trash", role: .destructive) { removing = true }
        }
        .confirmRemoval($removing) { app.change { $0.delete([item.id]) } }
        .sheet(isPresented: $moving) {
            NavigationStack {
                DatePicker(localized("Move"), selection: $day, displayedComponents: .date).datePickerStyle(.graphical)
                    .padding().notebook(.blue).toolbar {
                        ToolbarItem(placement: .cancellationAction) { CloseButton() }
                        ToolbarItem(placement: .confirmationAction) {
                            Button(localized("Move")) {
                                var copy = item
                                copy.move(to: day, in: app.calendar)
                                copy.task.rule.anchor = nil
                                app.change { $0.upsert(copy) }
                                moving = false
                            }
                        }
                    }
            }.presentationDetents([.medium, .large])
        }
    }

    private func archive() {
        var copy = item
        copy.archived.toggle()
        app.change { $0.upsert(copy) }
    }

    private var caption: String? {
        var parts: [String] = []
        if item.late(app.now, app.calendar) { parts.append(localized("overdue")) }
        if let date = item.due {
            if showDate { parts.append(app.prefs.format(date)) }
            if item.timed { parts.append(app.prefs.format(date, "time")) }
        }
        if let name = app.book.categories.first(where: { $0.id == item.category })?.name { parts.append(name) }
        if item.task.rule.frequency != .never { parts.append(localized(item.task.rule.frequency.rawValue)) }
        let steps = item.task.subtasks + item.checklist
        if !steps.isEmpty { parts.append("\(steps.filter(\.done).count)/\(steps.count)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct TaskCard: View {
    let items: [Item]
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                if item.id != items.first?.id { Divider() }
                TaskRow(item: item, showDate: false).draggable(item.id.uuidString)
            }
        }.surface(compact: true)
    }
}

struct HabitCard: View {
    let item: Item
    let day: Date
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    var body: some View {
        let amount = item.habit.amount(day, app.calendar)
        let done = amount >= item.habit.target
        HStack(spacing: 12) {
            Button {
                app.open(item)
            } label: {
                HStack {
                    TintedSymbol(
                        symbol: item.symbol,
                        pigment: item.color.map { Color(rgb: $0) }
                            ?? Botanical.eucalyptus.pigment)
                    VStack(alignment: .leading) {
                        Text(item.title).font(.body.weight(.medium))
                        Text("\(amount) / \(item.habit.target) \(item.habit.unit)").font(.caption).foregroundStyle(
                            p.muted)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if item.scheduled(day, app.calendar), app.calendar.startOfDay(for: day) <= app.now {
                Button {
                    app.mark(item, day: day)
                } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "plus.circle").font(.title)
                        .foregroundStyle(done ? p.positive : p.accent).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel(localized(done ? "Reset count" : "Add") + " " + item.title)
            }
        }
    }
}

struct GoalCard: View {
    let item: Item
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    var body: some View {
        let value = app.book.fraction(item)
        Button {
            app.open(item)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TintedSymbol(symbol: item.symbol, pigment: Botanical.meadow.pigment)
                    Text(item.title).font(.body.weight(.medium))
                    Spacer()
                    Text(value, format: .percent.precision(.fractionLength(0))).foregroundStyle(p.muted)
                }
                ProgressBar(value: value)
                if let date = item.deadline { Text(app.prefs.format(date)).font(.caption) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
