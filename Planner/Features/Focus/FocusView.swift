import SwiftUI

struct FocusView: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @State private var stop = false
    @State private var historyCount = 20

    var body: some View {
        let clock = app.book.clock
        let config = app.prefs.focus
        let tasks = app.book.items.filter { $0.kind == .task && ((!$0.done && !$0.archived) || $0.id == clock.taskID) }
        Form {
            Section {
                VStack(spacing: 14) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining =
                            clock.active ? clock.remaining(at: context.date) : config.duration(clock.phase) * 60
                        FocusDial(
                            phase: clock.phase, seconds: remaining,
                            fraction: clock.active ? Double(remaining) / Double(max(1, clock.total)) : 1)
                    }
                    Text("\(localized("Cycles")) · \(clock.count) / \(config.cycles)").foregroundStyle(p.muted)
                    HStack {
                        Button {
                            app.change { book in
                                let now = Date.now
                                if !clock.active {
                                    book.clock.start(at: now, settings: config)
                                } else if clock.paused != nil {
                                    book.clock.resume(at: now)
                                } else {
                                    book.clock.pause(at: now)
                                }
                            }
                            app.pulse()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: clock.end == nil ? "play.fill" : "pause.fill")
                                    .font(.subheadline).accessibilityHidden(true)
                                Text(localized(!clock.active ? "Start" : clock.paused == nil ? "Pause" : "Resume"))
                            }.foregroundStyle(p.onAccent)
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                        if clock.active {
                            Button(localized("Stop"), systemImage: "stop.fill", role: .destructive) { stop = true }
                                .buttonStyle(.bordered).controlSize(.large)
                        }
                    }
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                Picker(
                    localized("task"),
                    selection: Binding(
                        get: { app.book.clock.taskID },
                        set: { id in app.change { $0.clock.taskID = id } })
                ) {
                    Text(localized("None")).tag(nil as UUID?)
                    ForEach(tasks) { Text($0.title).tag(Optional($0.id)) }
                }.disabled(clock.active).paperRow()
            }
            if !clock.active {
                if clock.phase != .work {
                    Button(localized("Skip break")) {
                        app.change { book in
                            if clock.phase == .long { book.clock.count = 0 }
                            book.clock.phase = .work
                        }
                    }
                }
                FocusSettingsFields()
            }
            Section(localized("History")) {
                let sessions = app.book.sessions
                let seconds = sessions.filter { $0.phase == .work }.reduce(0) { $0 + $1.seconds }
                LabeledContent(localized("focus"), value: "\(seconds / 60) \(localized("min"))")
                ForEach(sessions.reversed().prefix(historyCount)) { session in
                    VStack(alignment: .leading) {
                        Text(app.book.item(session.taskID)?.title ?? localized(session.phase.rawValue)).font(.headline)
                        Text(
                            "\(localized(session.phase.rawValue)) · \(app.prefs.format(session.finish)) · \(session.seconds / 60) \(localized("min"))"
                        )
                        .font(.caption).foregroundStyle(p.muted)
                    }
                }
                if sessions.count > historyCount { Button(localized("More")) { historyCount += 20 } }
            }.paperRow()
        }
        .notebook(.eucalyptus)
        .journalTitle(localized("focus")).toolbar { CloseButton() }
        .confirmationDialog(localized("stopPrompt"), isPresented: $stop, titleVisibility: .visible) {
            Button(localized("Stop"), role: .destructive) { app.change { $0.settle(stop: true) } }
        }
    }
}

struct FocusSettingsFields: View {
    @Environment(Planner.self) var app
    var body: some View {
        Section(localized("Pomodoro")) {
            duration("work", app.pref(\.focus.work))
            duration("short", app.pref(\.focus.short))
            duration("long", app.pref(\.focus.long))
            Stepper("\(localized("Cycles")) · \(app.prefs.focus.cycles)", value: app.pref(\.focus.cycles), in: 1...12)
        }.paperRow()
    }

    private func duration(_ key: String, _ amount: Binding<Int>) -> some View {
        Stepper("\(localized(key)) · \(amount.wrappedValue) \(localized("min"))", value: amount, in: 1...180)
    }
}

private struct FocusDial: View {
    let phase: Phase
    let seconds: Int
    let fraction: Double
    @Environment(\.palette) private var p
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ZStack {
            Circle().fill(p.sheet)
            Circle().strokeBorder(p.rule, lineWidth: 5)
            Circle().inset(by: 2.5).trim(from: 0, to: CGFloat(min(1, max(0, fraction))))
                .stroke(p.accent.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 3) {
                Text(localized(phase.rawValue)).font(Layout.subheading)
                    .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .font(Layout.serif(57, relativeTo: .largeTitle))
                    .minimumScaleFactor(0.35).lineLimit(1).monospacedDigit()
                    .accessibilityLabel(Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds])))
            }.foregroundStyle(p.ink).padding(.horizontal, 30)
        }
        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 264)
        .overlay(alignment: .bottomLeading) {
            if !type.isAccessibilitySize {
                BotanicalArt(motif: phase == .work ? .eucalyptus : .blue)
                    .frame(width: 89).rotationEffect(.degrees(-64)).offset(x: -5, y: 4)
            }
        }
    }
}
