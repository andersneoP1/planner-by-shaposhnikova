import SwiftUI
import Charts

struct AnalyticsView: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @State private var period = Period.week
    @State private var start = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var end = Date()
    @State private var selection: Date?
    @State private var report: Report?
    @State private var slice: Int?
    @State private var metric = 0

    private struct Input: Equatable {
        let book: Book
        let range: Range<Date>
        let unlocked: Bool
        let minute: Int
    }

    var body: some View {
        let range = period.range(now: app.now, start: start, end: end, in: app.calendar)
        let input = Input(
            book: app.book, range: range, unlocked: app.unlocked, minute: Int(app.now.timeIntervalSince1970 / 60))
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: p.gap) {
                    PageHeading(title: localized("progress"), motif: .reportBloom)
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Period.allCases, id: \.self) { value in
                                FilterChip(name: localized(value.rawValue), selected: value == period) {
                                    period = value
                                }
                            }
                        }
                    }.scrollIndicators(.hidden)
                    if period == .custom {
                        DatePicker(localized("Start"), selection: $start, in: ...app.now, displayedComponents: .date)
                        DatePicker(localized("End"), selection: $end, in: ...app.now, displayedComponents: .date)
                    }
                    if let report {
                        if app.book.items.isEmpty && app.book.sessions.isEmpty {
                            EmptyStateView(key: "No activity", illustration: .emptyReportGrass)
                        }
                        summary(report)
                        trend(report)
                        if report.done > 0 { distributions(report) }
                        if !report.habits.isEmpty {
                            SectionHeader("habits")
                            ForEach(app.book.active(.habit)) { item in
                                if let stats = report.habits[item.id] {
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(item.title).font(.headline)
                                        ProgressBar(value: stats.rate)
                                        Text(
                                            "\(stats.hits)/\(stats.planned) · \(localized("Streak")) \(stats.current) · \(localized("Best")) \(stats.best)"
                                        )
                                        .font(.footnote).foregroundStyle(p.muted)
                                    }.surface()
                                }
                            }
                        }
                        if !app.book.active(.goal).isEmpty {
                            SectionHeader("goals")
                            ForEach(app.book.active(.goal)) { GoalCard(item: $0).surface() }
                        }
                        if app.canRead(.journal), report.days.contains(where: { $0.mood != nil }) {
                            SectionHeader("Mood")
                            Chart(report.days) { point in
                                if let mood = point.mood {
                                    PointMark(
                                        x: .value(localized("Date"), point.date), y: .value(localized("Mood"), mood)
                                    )
                                    .foregroundStyle(p.accent).accessibilityLabel(app.prefs.format(point.date))
                                    .accessibilityValue(localized("mood.\(mood)"))
                                }
                            }.chartYScale(domain: 1...5).chartXSelection(value: $selection).frame(height: 145).surface()
                        }
                    } else {
                        LoadingStateView()
                    }
                }.padding(.horizontal, Layout.gutter).padding(.bottom, 24)
            }
            .notebook(.meadow)
            .journalTitle(localized("progress"), brand: true).accessibilityIdentifier("analytics")
            .task(id: input) {
                let now = app.now
                let value = await Task.detached {
                    Report(input.book, range: input.range, now: now, unlocked: input.unlocked)
                }.value
                if !Task.isCancelled { report = value; slice = nil; selection = nil }
            }
        }
    }

    private func summary(_ report: Report) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), alignment: .leading)], spacing: 16) {
                StatisticCard(key: "completed", value: "\(report.done)")
                StatisticCard(
                    key: "dayProgress",
                    value: report.planned > 0 ? report.rate.formatted(.percent.precision(.fractionLength(0))) : "—")
                StatisticCard(key: "overdue", value: String(report.late))
                StatisticCard(key: "focus", value: "\(report.seconds / 60) \(localized("min"))")
            }
            Divider()
            Text(
                "\(localized("Previous period")) · \(report.previous)  (\((report.done - report.previous).formatted(.number.sign(strategy: .always()))))"
            )
            .font(.subheadline).foregroundStyle(p.muted)
        }.surface()
    }

    @ViewBuilder private func trend(_ report: Report) -> some View {
        SectionHeader("Activity")
        VStack(alignment: .leading, spacing: 14) {
            Picker(localized("Activity"), selection: $metric) {
                Text(localized("tasks")).tag(0)
                Text(localized("focus")).tag(1)
            }.pickerStyle(.segmented)
            Chart(report.days) { point in
                let value = metric == 0 ? point.done : point.minutes
                let label = metric == 0 ? localized("completed") : localized("min")
                if app.prefs.theme.plot == .line && report.days.count > 1 {
                    LineMark(x: .value(localized("Date"), point.date, unit: .day), y: .value(label, value))
                        .foregroundStyle(p.accent)
                } else {
                    BarMark(x: .value(localized("Date"), point.date, unit: .day), y: .value(label, value))
                        .cornerRadius(6).foregroundStyle(p.accent.gradient)
                }
                if let selection, app.calendar.isDate(selection, inSameDayAs: point.date) {
                    RuleMark(x: .value(localized("Date"), point.date, unit: .day)).foregroundStyle(p.muted)
                }
            }.chartXSelection(value: $selection).frame(height: 180)
            if let date = selection,
                let point = report.days.first(where: { app.calendar.isDate(date, inSameDayAs: $0.date) })
            {
                Text(
                    "\(app.prefs.format(date)) · \(point.done) \(localized("completed")) · \(point.minutes) \(localized("min"))"
                )
                .font(.footnote.monospacedDigit())
            }
            ScrollView(.horizontal) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(16)), count: 7), spacing: 4) {
                    let first = report.days.first?.date ?? app.now
                    let padding = (app.calendar.component(.weekday, from: first) - app.calendar.firstWeekday + 7) % 7
                    ForEach(0..<padding, id: \.self) { _ in Color.clear.frame(width: 16) }
                    ForEach(report.days) { point in
                        RoundedRectangle(cornerRadius: 4).fill(p.accent.opacity(min(1, 0.08 + Double(point.done) / 5)))
                            .frame(width: 16, height: 16)
                            .accessibilityElement().accessibilityLabel(app.prefs.format(point.date)).accessibilityValue(
                                String(point.done))
                    }
                }
            }
        }.surface()
    }

    private struct Segment: Identifiable {
        let id: Int
        let label: String
        let count: Int
        let color: Color
    }

    @ViewBuilder private func distributions(_ report: Report) -> some View {
        let groups = segments(report)
        SectionHeader("Categories")
        VStack(alignment: .leading) {
            Chart(groups) { segment in
                SectorMark(
                    angle: .value(localized("completed"), segment.count), innerRadius: .ratio(0.67), angularInset: 2
                )
                .foregroundStyle(segment.color)
                .accessibilityLabel(segment.label).accessibilityValue(String(segment.count))
            }.chartAngleSelection(value: $slice).frame(height: 165)
            ForEach(groups) { segment in
                let start = groups.prefix(segment.id).reduce(0) { $0 + $1.count }
                let selected = (start..<(start + segment.count)).contains(slice ?? -1)
                LabeledContent {
                    Text("\(segment.count)")
                } label: {
                    HStack {
                        Circle().fill(segment.color).frame(width: 9, height: 9)
                        Text(segment.label)
                        if selected { Image(systemName: "checkmark") }
                    }
                }.fontWeight(selected ? .bold : .regular)
            }
        }.surface()
        SectionHeader("Weekdays")
        Chart(0..<7, id: \.self) { offset in
            let i = (app.calendar.firstWeekday - 1 + offset) % 7
            BarMark(
                x: .value(localized("day"), app.calendar.shortWeekdaySymbols[i]),
                y: .value(localized("completed"), report.weekdays[i])
            ).cornerRadius(6).foregroundStyle(p.accent.gradient)
        }.frame(height: 145).surface()
    }

    private func segments(_ report: Report) -> [Segment] {
        var groups: [Segment] = []
        for category in app.book.categories {
            if let count = report.categories[category.id] {
                groups.append(
                    Segment(id: groups.count, label: category.name, count: count, color: Color(rgb: category.color)))
            }
        }
        if report.uncategorized > 0 {
            groups.append(
                Segment(id: groups.count, label: localized("None"), count: report.uncategorized, color: p.muted))
        }
        return groups
    }
}
