import AppIntents
import Foundation

enum IntentIssue: Error, LocalizedError {
    case unavailable, ambiguous, failed
    var errorDescription: String? {
        switch self {
        case .unavailable: localized("intentUnavailable")
        case .ambiguous: localized("intentAmbiguous")
        case .failed: localized("saveError")
        }
    }
}

extension Planner {
    static func forIntent() async throws -> Planner {
        let app = Planner.shared
        await app.boot()
        guard app.ready, !app.onboarding, !app.pendingSave else { throw IntentIssue.unavailable }
        return app
    }

    func intentItem(_ kind: Kind, matching title: String) throws -> Item {
        let options = book.active(kind).filter {
            !$0.done && $0.title.localizedCaseInsensitiveCompare(title.clean) == .orderedSame
        }
        guard options.count == 1, let item = options.first else { throw IntentIssue.ambiguous }
        return item
    }

    func checkWrite() async throws {
        await flush()
        guard !pendingSave else { throw IntentIssue.failed }
    }

    func fromWidget(_ id: UUID, day: Date) async throws {
        guard calendar.isDateInToday(day), let item = book.item(id), !item.archived, item.scheduled(.now, calendar)
        else {
            throw IntentIssue.unavailable
        }
        if item.kind == .task { change { $0.setDone(id, true) } }
        if item.kind == .habit && item.habit.amount(.now, calendar) < item.habit.target { mark(item, day: .now) }
        try await checkWrite()
    }
}

struct CreateTaskIntent: AppIntent {
    static var title: LocalizedStringResource { "Create a task" }
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Title") var name: String
    @MainActor func perform() async throws -> some IntentResult {
        let app = try await Planner.forIntent()
        guard !name.clean.isEmpty, name.count <= 500 else { throw IntentIssue.unavailable }
        app.change { $0.upsert(Item(.task, title: name.clean, date: .now)) }
        app.page = .today
        app.selected = .now
        try await app.checkWrite()
        return .result()
    }
}

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource { "Complete a task" }
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Title") var name: String
    @MainActor func perform() async throws -> some IntentResult {
        let app = try await Planner.forIntent()
        let item = try app.intentItem(.task, matching: name)
        app.change { $0.setDone(item.id, true) }
        try await app.checkWrite()
        return .result()
    }
}

struct MarkHabitIntent: AppIntent {
    static var title: LocalizedStringResource { "Log a habit" }
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @Parameter(title: "Title") var name: String
    @MainActor func perform() async throws -> some IntentResult {
        let app = try await Planner.forIntent()
        let item = try app.intentItem(.habit, matching: name)
        guard item.scheduled(.now, app.calendar) else { throw IntentIssue.unavailable }
        app.mark(item, day: .now, amount: item.habit.amount(.now, app.calendar) + 1)
        try await app.checkWrite()
        return .result()
    }
}

struct TodayIntent: AppIntent {
    static var title: LocalizedStringResource { "Show today" }
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        let app = try await Planner.forIntent()
        app.page = .today
        app.sheet = nil
        app.selected = .now
        return .result()
    }
}

struct FocusIntent: AppIntent {
    static var title: LocalizedStringResource { "Start focus" }
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        let app = try await Planner.forIntent()
        app.tick()
        app.change { book in
            if !book.clock.active {
                if book.clock.phase == .long { book.clock.count = 0 }
                book.clock.phase = .work
                book.clock.start(at: .now, settings: book.prefs.focus)
            } else if book.clock.paused != nil {
                book.clock.resume(at: .now)
            }
        }
        app.sheet = .focus
        try await app.checkWrite()
        return .result()
    }
}

struct OpenPlannerIntent: AppIntent {
    static var title: LocalizedStringResource { "Open planner" }
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        await Planner.shared.boot()
        Planner.shared.page = .plan
        Planner.shared.sheet = nil
        return .result()
    }
}

struct PlannerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CreateTaskIntent(), phrases: ["Create a task in \(.applicationName)"],
            shortTitle: "Create a task", systemImageName: "plus.circle")
        AppShortcut(
            intent: CompleteTaskIntent(), phrases: ["Complete a task in \(.applicationName)"],
            shortTitle: "Complete a task", systemImageName: "checkmark.circle")
        AppShortcut(
            intent: TodayIntent(), phrases: ["Show today in \(.applicationName)"],
            shortTitle: "Show today", systemImageName: "sun.max")
        AppShortcut(
            intent: MarkHabitIntent(), phrases: ["Log a habit in \(.applicationName)"],
            shortTitle: "Log a habit", systemImageName: "leaf")
        AppShortcut(
            intent: FocusIntent(), phrases: ["Start focus in \(.applicationName)"],
            shortTitle: "Start focus", systemImageName: "timer")
        AppShortcut(
            intent: OpenPlannerIntent(), phrases: ["Open my planner in \(.applicationName)"],
            shortTitle: "Open planner", systemImageName: "calendar")
    }
}
