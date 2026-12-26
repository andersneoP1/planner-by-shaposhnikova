import SwiftUI

struct TodayView: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bloom = PeonyBloom()

    var body: some View {
        let visible = phase == .active && app.page == .today && !app.onboarding
        let day = app.selected
        let c = app.calendar
        let today = c.isDate(day, inSameDayAs: app.now)
        let tasks = app.book.active(.task).filter { $0.scheduled(day, c) }.sorted {
            ($0.date ?? day) < ($1.date ?? day)
        }
        let total = tasks.count
        let done = tasks.filter(\.done).count
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: p.gap) {
                    PageHeading(
                        title: title(for: day, today: today), motif: .dayBloom,
                        eyebrow: app.prefs.format(day, today ? "day" : "date"),
                        signature: today && !app.prefs.name.clean.isEmpty ? app.prefs.name.clean : nil,
                        bloom: app.prefs.motion && !reduceMotion ? bloom : nil)
                    WeekStrip(day: day)
                        .padding(.vertical, 9)
                        .overlay(alignment: .top) { Divider() }
                        .overlay(alignment: .bottom) { Divider() }
                    DaySummary(day: day, total: total, done: done)
                    ForEach(app.prefs.order.filter { !app.prefs.hidden.contains($0) }, id: \.self) { part in
                        section(part, tasks: tasks, today: today)
                    }
                }.padding(.horizontal, Layout.gutter).padding(.bottom, 28)
            }
            .notebook(.cosmos)
            .safeAreaInset(edge: .bottom, alignment: .trailing) {
                GlassToolbar(date: day).padding(.trailing, Layout.gutter).padding(.bottom, 6)
            }
            .journalTitle(localized("today"), brand: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if today {
                        Button(localized("Customize"), systemImage: "slider.horizontal.3") { app.sheet = .customize }
                    } else {
                        Button(localized("today")) { app.selected = app.now }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localized("Search"), systemImage: "magnifyingglass") { app.sheet = .search }
                }
            }
        }
        .onChange(of: visible, initial: true) { _, showing in
            if showing { bloom.start(at: .now) }
        }
        .onChange(of: phase) { _, value in
            if value == .background { bloom = PeonyBloom() }
        }
    }

    private func title(for day: Date, today: Bool) -> String {
        if !today { return app.prefs.format(day, "weekday").capitalized }
        let hour = app.calendar.component(.hour, from: app.now)
        let hello = localized(hour < 12 ? "helloMorning" : hour < 18 ? "helloDay" : "helloEvening")
        return app.prefs.name.clean.isEmpty ? hello : hello + ","
    }

    @ViewBuilder private func section(_ part: HomeSection, tasks: [Item], today: Bool) -> some View {
        let c = app.calendar
        let day = app.selected
        let overdue = app.book.tasks(.overdue, now: app.now)
        let high = tasks.filter { $0.task.priority == .high && !$0.done }
        switch part {
        case .tasks:
            let regular = tasks.filter { item in
                (app.prefs.hidden.contains(.important) || !high.contains(where: { $0.id == item.id }))
                    && (!today || app.prefs.hidden.contains(.overdue) || !item.late(app.now, c))
            }
            rows("tasks", regular)
        case .important:
            rows("important", high.filter { !today || app.prefs.hidden.contains(.overdue) || !$0.late(app.now, c) })
        case .overdue:
            if today { rows("overdue", overdue) }
        case .agenda:
            let local = app.book.active(.event).filter {
                $0.scheduled(day, c) && (!today || ($0.end ?? .distantFuture) > app.now)
            }
            let outside = app.events.on(day, c).filter { !today || $0.end > app.now }
            if !local.isEmpty || !outside.isEmpty {
                SectionHeader("agenda")
                VStack(spacing: 10) {
                    ForEach(local.sorted { ($0.date ?? day) < ($1.date ?? day) }) { TaskRow(item: $0, showDate: false) }
                    ForEach(outside) { OutsideRow(event: $0) }
                }.surface()
            }
        case .habits:
            let habits = app.book.active(.habit).filter { $0.scheduled(day, c) }
            if !habits.isEmpty {
                SectionHeader("habits")
                VStack(spacing: 16) { ForEach(habits) { HabitCard(item: $0, day: day) } }.surface()
            }
        case .goals:
            let goals = app.book.active(.goal).filter { app.book.fraction($0) < 1 }
            if !goals.isEmpty {
                SectionHeader("goals")
                ForEach(goals) { GoalCard(item: $0).surface() }
            }
        case .summary:
            let seconds = app.book.sessions.filter { $0.phase == .work && c.isDate($0.finish, inSameDayAs: day) }
                .reduce(0) { $0 + $1.seconds }
            Button {
                app.sheet = .focus
            } label: {
                HStack {
                    TintedSymbol(symbol: "timer", pigment: PaperTone.meadow.pigment)
                    Text(localized("focus")).font(Layout.subheading)
                    Spacer()
                    Text("\(seconds / 60) \(localized("min"))").font(.subheadline.monospacedDigit())
                        .foregroundStyle(p.muted)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted)
                }.surface(compact: true)
            }.buttonStyle(.plain).accessibilityIdentifier("dayFocus")
        case .review:
            if c.startOfDay(for: day) <= app.now {
                Button {
                    if let entry = app.book.active(.journal).first(where: { $0.scheduled(day, c) }) {
                        app.open(entry)
                    } else {
                        app.create(.journal, date: day)
                    }
                } label: {
                    HStack {
                        TintedSymbol(symbol: "moon.stars", pigment: PaperTone.cosmos.pigment)
                        Text(localized("review")).font(Layout.subheading)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted)
                    }.surface(compact: true)
                }.buttonStyle(.plain).accessibilityIdentifier("dayReview")
            }
        }
    }

    @ViewBuilder private func rows(_ key: String, _ values: [Item]) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(key, count: values.count)
                TaskCard(items: values)
            }
        }
    }
}

private struct DaySummary: View {
    let day: Date
    let total: Int
    let done: Int
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let stack =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 18))
        stack {
            if total == 0 {
                if !type.isAccessibilitySize {
                    BotanicalArt(motif: .openDayBloom).frame(width: 77)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(localized("openDay")).font(Layout.heading).foregroundStyle(p.ink)
                    Button {
                        app.create(.task, date: day)
                    } label: {
                        Label(localized("Add a task"), systemImage: "plus").foregroundStyle(p.onAccent)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }
            } else {
                ProgressRing(value: Double(done) / Double(total))
                VStack(alignment: .leading, spacing: 5) {
                    Text(localized(total == done ? "allDone" : total - done > 9 ? "busyDay" : "dayProgress"))
                        .font(Layout.heading).foregroundStyle(p.ink)
                    Text(
                        "\(localized("completed")) \(done) · "
                            + String.localizedStringWithFormat(localized("%lld tasks left"), Int64(total - done))
                    )
                    .font(.subheadline).foregroundStyle(p.muted)
                }
            }
        }.padding(.vertical, total == 0 ? 5 : 0).surface()
    }
}
