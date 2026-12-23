import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct PlannerWidgets: WidgetBundle {
    var body: some Widget {
        DayWidget(style: .tasks)
        DayWidget(style: .next)
        DayWidget(style: .progress)
        DayWidget(style: .habits)
        DayWidget(style: .calendar)
        DayWidget(style: .goals)
        DayWidget(style: .summary)
        FocusActivity()
    }
}

enum WidgetStyle: String {
    case tasks, next, progress, habits, calendar, goals, summary
    var route: String {
        switch self {
        case .goals, .habits: "plan"
        case .calendar: "calendar"
        case .summary: "progress"
        default: "today"
        }
    }
}

struct Snapshot: TimelineEntry {
    let date: Date
    var data: WidgetData?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Snapshot { Snapshot(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) { completion(current()) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        let now = current()
        let c = Calendar.current
        let midnight =
            c.date(byAdding: .day, value: 1, to: c.startOfDay(for: now.date)) ?? now.date.addingTimeInterval(86400)
        let next = now.data?.tasks.compactMap(\.date).filter { $0 > now.date }.min() ?? midnight
        completion(Timeline(entries: [now, Snapshot(date: midnight)], policy: .after(min(next, midnight))))
    }

    private func current() -> Snapshot {
        guard let bytes = Product.group?.data(forKey: WidgetData.key) else { return Snapshot(date: .now) }
        do {
            let value = try JSONDecoder().decode(WidgetData.self, from: bytes)
            UserDefaults.standard.set(value.language, forKey: "interfaceLanguage")
            return Snapshot(date: .now, data: Calendar.current.isDateInToday(value.date) ? value : nil)
        } catch { return Snapshot(date: .now) }
    }
}

struct DayWidget: Widget {
    let style: WidgetStyle

    init() { self.init(style: .tasks) }
    init(style: WidgetStyle) { self.style = style }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "planner." + style.rawValue, provider: Provider()) { snapshot in
            WidgetBody(entry: snapshot, style: style)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName(Text(localized("widget." + style.rawValue)))
        .description(Text(localized("widgetHint")))
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline,
        ])
    }
}

struct WidgetBody: View {
    let entry: Snapshot
    let style: WidgetStyle
    @Environment(\.widgetFamily) private var family

    private func rows(_ data: WidgetData) -> [PublicEntry] {
        switch style {
        case .goals: Array(data.goals.prefix(1))
        case .habits: data.habits
        case .calendar: (data.events + data.tasks).sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        case .next:
            Array(
                (data.tasks + [data.next].compactMap { $0 })
                    .filter { !$0.done && ($0.date ?? .distantFuture) >= entry.date }.prefix(1))
        default: data.tasks
        }
    }

    var body: some View {
        let data = entry.data ?? WidgetData()
        let values = rows(data)
        let isSummary = style == .summary || style == .progress || style == .tasks
        let count = isSummary ? data.doneCount : values.filter(\.done).count
        let total = isSummary ? data.taskCount : values.count
        let sum = isSummary ? Double(count) : values.reduce(0.0) { $0 + $1.fraction }
        let ratio = sum / Double(max(1, total))
        let header = localized("widget." + style.rawValue)
        let detail = values.first?.title ?? localized("No entries")
        let subtitle = style == .summary || style == .progress ? "\(count) / \(total)" : detail
        let target = values.first.map { "item/\($0.id)" } ?? style.route
        Group {
            if entry.data == nil {
                Label(localized(Product.group == nil ? "groupHint" : "Open planner"), systemImage: "calendar")
                    .font(.caption).minimumScaleFactor(0.65)
            } else if family == .accessoryInline {
                Text("\(header) · \(subtitle)").privacySensitive()
            } else if family == .accessoryCircular {
                Gauge(value: ratio) {
                    Image(systemName: "checkmark")
                } currentValueLabel: {
                    Text(ratio, format: .percent.precision(.fractionLength(0)))
                }.gaugeStyle(.accessoryCircular).accessibilityLabel(header)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(header).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if style == .summary || style == .progress {
                        Text(subtitle).font(.headline.monospacedDigit())
                        ProgressView(value: ratio)
                        if style == .summary {
                            Text("\(data.minutes) \(localized("min")) · \(localized("focus"))").font(.caption)
                        }
                    } else if values.isEmpty {
                        Text(localized("No entries")).font(.caption)
                    } else {
                        ForEach(values.prefix(family == .systemLarge ? 7 : family == .accessoryRectangular ? 1 : 3)) {
                            item in
                            HStack {
                                if (style == .tasks || style == .habits || style == .next) && !item.done {
                                    Button(intent: WidgetAction(id: item.id, day: data.date)) {
                                        Image(systemName: style == .habits ? "plus.circle" : "circle")
                                    }.buttonStyle(.plain).accessibilityLabel(localized("Check off") + " " + item.title)
                                } else if item.done {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                                Text(item.title).strikethrough(item.done).lineLimit(1).privacySensitive()
                                if let date = item.date { Text(date, style: .time).foregroundStyle(.secondary) }
                            }.font(.subheadline)
                            if style == .goals || style == .habits { ProgressView(value: item.fraction) }
                        }
                    }
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(Product.url([WidgetStyle.next, .goals].contains(style) ? target : style.route))
    }
}

struct FocusActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            HStack {
                Label(localized(context.attributes.phase), systemImage: "timer")
                Spacer()
                Countdown(state: context.state).font(.title2.bold())
            }.padding().widgetURL(Product.url("focus"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "timer") }
                DynamicIslandExpandedRegion(.trailing) { Countdown(state: context.state) }
                DynamicIslandExpandedRegion(.bottom) { Text(localized(context.attributes.phase)).font(.headline) }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                Countdown(state: context.state).frame(maxWidth: 64)
            } minimal: {
                Image(systemName: context.state.end == nil ? "pause.fill" : "timer")
            }.widgetURL(Product.url("focus"))
        }
    }
}

struct Countdown: View {
    let state: FocusAttributes.ContentState
    var body: some View {
        let now = Date.now
        if let end = state.end {
            Text(timerInterval: now...max(now, end), countsDown: true).monospacedDigit().multilineTextAlignment(
                .trailing)
        } else {
            Text(String(format: "%02d:%02d", state.left / 60, state.left % 60)).monospacedDigit()
        }
    }
}
