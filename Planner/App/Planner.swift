import SwiftUI
import WidgetKit
@preconcurrency import LocalAuthentication
import CloudKit

enum Page: String, CaseIterable {
    case today, calendar, plan, progress, profile
    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .calendar: "calendar"
        case .plan: "square.stack.3d.up"
        case .progress: "chart.xyaxis.line"
        case .profile: "person.crop.circle"
        }
    }
}

enum Sheet: Identifiable {
    case editor(Item), search, focus, customize, organize, preferences
    var id: String {
        switch self {
        case .editor(let item): item.id.uuidString
        case .search: "search"
        case .focus: "focus"
        case .customize: "customize"
        case .organize: "organize"
        case .preferences: "preferences"
        }
    }
}

@Observable @MainActor final class Planner {
    static let shared = Planner()
    private let repository: any Repository
    private let scheduler: any Scheduling
    let events = SystemCalendar()
    let testing: Bool
    let usesCloud: Bool
    var cloudPending: Bool
    private(set) var book = Book()
    var prefs: UserPreferences { book.prefs }
    var calendar: Calendar { book.calendar }
    var page = Page.today
    var selected = Date.now
    var now = Date.now
    var sheet: Sheet?
    var onboarding = false
    var issue: String?
    var active = true
    var unlocked = false
    var ready = false
    var failed = false
    var pendingSave = false
    var conflict = false
    var feedback = 0
    var resetKey = UUID()
    private var revision = 0
    @ObservationIgnored private var persisted = Book()
    private var replaceRevision: Int?
    var saveFailed = false
    @ObservationIgnored private var writer: Task<Void, Never>?
    @ObservationIgnored private var starter: Task<Void, Never>?
    @ObservationIgnored private var effects: Task<Void, Never>?
    @ObservationIgnored private var refreshing = false

    init(repository: (any Repository)? = nil, scheduler: any Scheduling = NotificationService.shared) {
        #if DEBUG
            let testing =
                ProcessInfo.processInfo.arguments.contains("-ui-testing")
                || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
            let testing = false
        #endif
        let cloud = !testing && Product.setting("CloudCapable") == "YES" && UserDefaults.standard.bool(forKey: "cloud")
        self.testing = testing
        usesCloud = cloud
        cloudPending = cloud
        self.repository = repository ?? Database(cloudID: cloud ? Product.setting("CloudID") : nil, ephemeral: testing)
        self.scheduler = scheduler
    }

    func boot() async {
        if ready { return }
        if let starter { await starter.value; return }
        failed = false
        let task = Task { @MainActor in
            do {
                book = try await repository.load()
                persisted = book
                now = .now
                ready = true
                onboarding = !prefs.onboarded
                syncLanguage()
                tick()
                refreshEffects()
            } catch { failed = true }
        }
        starter = task
        await task.value
        starter = nil
    }

    func tick() {
        if ready && active && !testing, let group = Product.group,
            let request = group.dictionary(forKey: "pendingAction") as? [String: String],
            let key = request["id"], let id = UUID(uuidString: key), let raw = request["day"],
            let date = ISO8601DateFormatter().date(from: raw)
        {
            group.removeObject(forKey: "pendingAction")
            Task {
                do { try await fromWidget(id, day: date) } catch { issue = localized("intentUnavailable") }
            }
        }
        let fresh = Date.now
        let midnight = !calendar.isDate(fresh, inSameDayAs: now)
        if midnight && calendar.isDate(selected, inSameDayAs: now) { selected = fresh }
        now = fresh
        if let end = book.clock.end, end <= now {
            let time = now
            change { $0.settle(at: time) }
        } else if midnight {
            refreshEffects()
        }
    }

    func refresh() async {
        guard ready, active, !refreshing else { return }
        tick()
        events.reload(selected, prefs: prefs, force: true)
        guard usesCloud, !pendingSave, writer == nil, sheet == nil else { refreshEffects(); return }
        refreshing = true
        let start = revision
        defer { refreshing = false }
        do {
            let fresh = try await repository.load()
            if revision == start { book = fresh; persisted = fresh }
            refreshEffects()
        } catch { issue = localized("readError") }
    }

    func change(_ update: (inout Book) -> Void, replace: Bool = false) {
        guard ready else { return }
        var copy = book
        update(&copy)
        if prefs.language != copy.prefs.language || prefs.alerts != copy.prefs.alerts {
            book = copy
            syncLanguage()
        } else {
            book = copy
        }
        revision += 1
        pendingSave = true
        if replace { replaceRevision = revision }
        save()
    }

    func save() {
        guard writer == nil, pendingSave else { return }
        writer = Task { @MainActor in
            defer { writer = nil }
            while pendingSave {
                let start = revision
                do {
                    let snapshot = book
                    let replacement = replaceRevision
                    try await repository.save(snapshot, since: persisted, replacing: replacement != nil)
                    persisted = snapshot
                    if replacement == replaceRevision { replaceRevision = nil }
                    saveFailed = false
                    conflict = false
                    pendingSave = revision != start
                } catch {
                    saveFailed = true
                    if case DataIssue.conflict = error { conflict = true }
                    issue = localized(conflict ? "conflictError" : "saveError")
                    return
                }
            }
            refreshEffects()
        }
    }

    func discardConflict() async {
        guard writer == nil else { return }
        do {
            let fresh = try await repository.load()
            book = fresh
            persisted = fresh
            pendingSave = false
            conflict = false
            replaceRevision = nil
            saveFailed = false
            syncLanguage()
            refreshEffects()
        } catch { issue = localized("readError") }
    }

    func flush() async { await writer?.value }

    private func syncLanguage() {
        if !testing { UserDefaults.standard.set(prefs.language.rawValue, forKey: "interfaceLanguage") }
        if !testing { NotificationService.shared.configure() }
    }

    private func refreshEffects() {
        events.reload(selected, prefs: prefs)
        guard !testing else { return }
        let prior = effects
        let snapshot = book
        let version = revision
        effects = Task { @MainActor in
            await prior?.value
            guard version == revision else { return }
            do { try await LiveFocus.update(snapshot.clock, canStart: active) } catch { issue = localized("liveError") }
            let plans = await Task.detached { AlertPlan.queue(snapshot, now: .now) }.value
            do { try await scheduler.replace(plans, tasks: Set(snapshot.active(.task).map(\.id))) } catch {
                issue = localized("alertError")
            }
            if version == revision { await updateWidgets(snapshot) }
        }
    }

    private nonisolated static func widgetPayload(_ snapshot: Book) throws -> Data {
        let cal = snapshot.calendar
        var data = WidgetData()
        data.language = snapshot.prefs.language.rawValue
        for item in snapshot.items where !item.archived {
            guard item.kind != .note && item.kind != .journal else { continue }
            let name = snapshot.prefs.widgetTitles ? String(item.title.prefix(96)) : localized(item.kind.rawValue)
            var entry = PublicEntry(
                id: item.id, title: name, date: item.timed ? item.date : nil, done: item.done,
                fraction: item.done ? 1 : 0)
            if item.kind == .goal {
                if data.goals.isEmpty {
                    entry.fraction = snapshot.fraction(item)
                    if entry.fraction < 1 { data.goals.append(entry) }
                }
            } else if item.scheduled(data.date, cal) {
                switch item.kind {
                case .event: data.events.append(entry)
                case .task: data.tasks.append(entry)
                case .habit:
                    entry.fraction = min(1, Double(item.habit.amount(data.date, cal)) / Double(item.habit.target))
                    entry.done = entry.fraction == 1
                    data.habits.append(entry)
                default: break
                }
            }
        }
        data.tasks.sort { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        data.minutes =
            snapshot.sessions.filter { $0.phase == .work && cal.isDateInToday($0.finish) }
            .reduce(0) { $0 + $1.seconds } / 60
        data.taskCount = data.tasks.count
        data.doneCount = data.tasks.filter(\.done).count
        data.next = data.tasks.first { !$0.done && ($0.date ?? .distantFuture) >= data.date }
        data.tasks = Array(data.tasks.prefix(20))
        data.habits = Array(data.habits.prefix(7))
        data.events = Array(data.events.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }.prefix(7))
        return try JSONEncoder().encode(data)
    }

    private func updateWidgets(_ snapshot: Book) async {
        guard let group = Product.group else { return }
        do {
            let bytes = try await Task.detached { try Self.widgetPayload(snapshot) }.value
            guard snapshot.prefs.widgetTitles == prefs.widgetTitles else { return }
            group.set(bytes, forKey: WidgetData.key)
            WidgetCenter.shared.reloadAllTimelines()
        } catch { issue = localized("widgetError") }
    }

    func pref<T>(_ key: WritableKeyPath<UserPreferences, T>) -> Binding<T> {
        Binding(get: { self.prefs[keyPath: key] }, set: { value in self.change { $0.prefs[keyPath: key] = value } })
    }

    func pulse() { if prefs.haptics { feedback += 1 } }
    func complete(_ item: Item) {
        change { $0.setDone(item.id, !item.done) }
        pulse()
    }
    func mark(_ habit: Item, day: Date, amount: Int? = nil) {
        guard var current = book.item(habit.id), current.kind == .habit,
            calendar.startOfDay(for: day) <= calendar.startOfDay(for: now), current.scheduled(day, calendar)
        else { return }
        let old = current.habit.amount(day, calendar)
        current.habit.mark(
            day, amount: min(1_000_000, amount ?? (old >= current.habit.target ? 0 : old + 1)), in: calendar)
        change { $0.upsert(current) }
        pulse()
    }

    func canRead(_ kind: Kind) -> Bool { unlocked || !prefs.protected(kind) }

    @discardableResult
    func authenticate() async -> Bool {
        let context = LAContext()
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication, localizedReason: localized("authReason"))
            unlocked = success
            return success
        } catch {
            issue = localized("authError")
            return false
        }
    }

    func open(_ item: Item) {
        if canRead(item.kind) {
            sheet = .editor(item)
        } else {
            Task { if await authenticate() { sheet = .editor(item) } }
        }
    }

    func create(_ kind: Kind, date: Date? = nil) {
        var item = Item(kind, date: date)
        if kind == .event { item.timed = true; item.end = item.date?.addingTimeInterval(3600) }
        open(item)
    }

    func route(_ url: URL) async {
        guard url.scheme == Product.setting("URLScheme") else { return }
        await boot()
        guard ready, !onboarding else { return }
        let id = UUID(uuidString: url.lastPathComponent)
        switch url.host {
        case "item": if let item = book.item(id) { open(item) }
        case "new": create(.task, date: .now)
        case "focus": sheet = .focus
        case "search": sheet = .search
        default:
            if let page = Page(rawValue: url.host ?? "") {
                selected = .now
                self.page = page
                resetKey = UUID()
                sheet = nil
            }
        }
    }

    func respond(_ action: String, id: UUID?, route: String?) async {
        await boot()
        guard ready else { return }
        if var item = book.item(id), !item.archived {
            switch action {
            case "done": change { $0.setDone(item.id, true) }
            case "later":
                item.reminders.removeAll { $0.snoozed }
                item.reminders.append(Reminder(date: Date.now.addingTimeInterval(600), snoozed: true))
                change { $0.upsert(item) }
            default: open(item)
            }
        } else if route == "focus" {
            sheet = .focus
        } else if route == "evening" {
            create(.journal, date: .now)
        } else {
            page = .today; selected = .now
        }
        await flush()
        await effects?.value
    }

    func setCloud(_ enabled: Bool) async {
        guard Product.setting("CloudCapable") == "YES" else { issue = localized("cloudSetup"); return }
        if enabled {
            do {
                let status = try await CKContainer(identifier: Product.setting("CloudID")).accountStatus()
                guard status == .available else { issue = localized("cloudError"); return }
            } catch { issue = localized("cloudError"); return }
        }
        cloudPending = enabled
        UserDefaults.standard.set(enabled, forKey: "cloud")
    }
}
