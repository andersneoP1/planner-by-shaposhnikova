import SwiftUI
import EventKit
import CoreData
import Combine

@main
struct PlannerApp: App {
    @State private var app = Planner.shared

    init() {
        if !Planner.shared.testing { NotificationService.shared.configure() }
    }

    var body: some Scene {
        WindowGroup {
            Root().modifier(ThemeEngine(prefs: app.prefs)).environment(app)
        }
    }
}

struct Root: View {
    @Environment(Planner.self) private var app
    @Environment(\.scenePhase) private var phase
    @SceneStorage("selectedPage") private var saved = Page.today.rawValue
    @State private var reloadTask: Task<Void, Never>?

    // Store notifications can arrive on the saving actor. Deliver them on the UI queue before SwiftUI observes them.
    private func notifications(_ name: Notification.Name) -> some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: name).receive(on: DispatchQueue.main)
    }

    var body: some View {
        @Bindable var model = app
        Group {
            if app.ready {
                TabView(selection: $model.page) {
                    Tab(localized("today"), systemImage: Page.today.symbol, value: Page.today) { TodayView() }
                    Tab(localized("calendar"), systemImage: Page.calendar.symbol, value: Page.calendar) {
                        CalendarView()
                    }
                    Tab(localized("plan"), systemImage: Page.plan.symbol, value: Page.plan) { PlanningView() }
                    Tab(localized("progress"), systemImage: Page.progress.symbol, value: Page.progress) {
                        AnalyticsView()
                    }
                    Tab(localized("profile"), systemImage: Page.profile.symbol, value: Page.profile) { SettingsView() }
                }
                .id(app.resetKey)
                .tabBarMinimizeBehavior(.onScrollDown)
                .onChange(of: app.page) { _, value in saved = value.rawValue }
                .sheet(item: $model.sheet) { sheet in
                    SheetContent(sheet: sheet)
                        .modifier(ThemeEngine(prefs: app.prefs))
                        .modifier(IssueAlert())
                        .modifier(PrivacyCover())
                }
                .fullScreenCover(isPresented: $model.onboarding) {
                    Onboarding().interactiveDismissDisabled()
                        .modifier(ThemeEngine(prefs: app.prefs)).modifier(IssueAlert()).modifier(PrivacyCover())
                }
                .safeAreaInset(edge: .top) {
                    if app.pendingSave && app.saveFailed {
                        Button(app.conflict ? localized("reloadChanges") : localized("Retry")) {
                            if app.conflict { app.issue = localized("conflictError") } else { app.save() }
                        }.buttonStyle(.bordered)
                    }
                }
                .sensoryFeedback(.success, trigger: app.feedback)
            } else if app.failed {
                ErrorStateView { Task { await app.boot() } }
            } else {
                LoadingStateView()
            }
        }
        .modifier(IssueAlert(root: true))
        .modifier(PrivacyCover())
        .task {
            if !app.ready { app.page = Page(rawValue: saved) ?? .today }
            await app.boot()
        }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                app.tick()
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
        .task(id: app.book.clock.end) {
            guard let end = app.book.clock.end else { return }
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) } catch { return }
            app.tick()
        }
        .onChange(of: phase) { _, value in
            app.active = value == .active
            if value == .background {
                app.unlocked = false
                Task { await app.flush() }
            }
            if value == .active { Task { await app.refresh() } }
        }
        .onChange(of: app.selected) { _, day in app.events.reload(day, prefs: app.prefs) }
        .onOpenURL { url in Task { await app.route(url) } }
        .onReceive(notifications(.EKEventStoreChanged)) { _ in
            app.events.reload(app.selected, prefs: app.prefs, force: true)
        }
        .onReceive(notifications(.NSPersistentStoreRemoteChange)) { _ in
            guard app.usesCloud else { return }
            reloadTask?.cancel()
            reloadTask = Task {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                await app.refresh()
            }
        }
        .onReceive(notifications(UIApplication.significantTimeChangeNotification)) { _ in
            Task { await app.refresh() }
        }
    }
}

struct PrivacyCover: ViewModifier {
    @Environment(\.scenePhase) var phase
    @Environment(\.palette) var p
    func body(content: Content) -> some View {
        content.overlay {
            if phase != .active {
                ZStack {
                    p.background.ignoresSafeArea()
                    Label(Product.name, systemImage: "lock.fill").font(.title2.bold())
                }.accessibilityElement(children: .combine)
            }
        }
    }
}

struct IssueAlert: ViewModifier {
    @Environment(Planner.self) var app
    var root = false
    func body(content: Content) -> some View {
        let visible = Binding(
            get: { app.issue != nil && (!root || (app.sheet == nil && !app.onboarding)) },
            set: { if !$0 { app.issue = nil } })
        content.alert(Product.name, isPresented: visible) {
            if app.conflict {
                Button(localized("reloadChanges"), role: .destructive) { Task { await app.discardConflict() } }
            } else if app.pendingSave {
                Button(localized("Retry")) { app.save() }
            }
            Button(localized("Close"), role: .cancel) {}
        } message: {
            Text(app.issue ?? "")
        }
    }
}

struct SheetContent: View {
    let sheet: Sheet
    @Environment(Planner.self) var app
    var body: some View {
        NavigationStack {
            switch sheet {
            case .editor(let item): ItemEditor(item: item)
            case .search: GlobalSearch()
            case .focus: FocusView()
            case .organize: OrganizeView()
            case .customize: HomeSettings()
            case .preferences: NotificationSettings()
            }
        }
        .accessibilityHidden(needsUnlock)
        .disabled(needsUnlock)
        .overlay {
            if needsUnlock {
                ZStack {
                    Color(uiColor: .systemBackground).ignoresSafeArea()
                    VStack {
                        Label(localized("Locked"), systemImage: "lock")
                        Button(localized("Unlock")) { Task { await app.authenticate() } }.buttonStyle(
                            .borderedProminent)
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var needsUnlock: Bool {
        if case .editor(let item) = sheet { return !app.canRead(item.kind) }
        return false
    }
}

struct CloseButton: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        Button(localized("Close"), systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
    }
}
