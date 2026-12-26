import SwiftUI

struct PlanningView: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: p.gap) {
                    PageHeading(title: localized("plan"), motif: .planBloom)
                    NavigationLink {
                        TaskBrowser(initial: .inbox)
                    } label: {
                        HStack(spacing: 12) {
                            TintedSymbol(symbol: "checklist", pigment: PaperTone.eucalyptus.pigment)
                            Text(localized("tasks")).font(Layout.heading)
                            Spacer()
                            Text(String(app.book.tasks(.inbox, now: app.now).count)).font(Layout.value)
                                .foregroundStyle(p.accent)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted)
                        }.surface().contentShape(Rectangle())
                    }.accessibilityIdentifier("openTasks")
                    taskLists
                    SectionHeader("collections")
                    collections
                    HStack(spacing: 12) {
                        Button(localized("focus"), systemImage: "timer") { app.sheet = .focus }
                        Spacer()
                        NavigationLink {
                            OrganizeView()
                        } label: {
                            Label(localized("organize"), systemImage: "tag")
                        }
                    }.font(.subheadline).foregroundStyle(p.accent).frame(minHeight: 44)
                }.buttonStyle(.plain).padding(.horizontal, Layout.gutter).padding(.bottom, 20)
            }
            .notebook(.eucalyptus)
            .journalTitle(localized("plan"), brand: true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localized("Search"), systemImage: "magnifyingglass") { app.sheet = .search }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        CreateMenu()
                    } label: {
                        Label(localized("Add"), systemImage: "plus")
                    }
                }
            }
        }
    }

    private var taskLists: some View {
        VStack(spacing: 2) {
            ForEach([TaskList.tomorrow, .upcoming, .overdue, .undated], id: \.self) { list in
                if list != .tomorrow { Divider() }
                NavigationLink {
                    TaskBrowser(initial: list)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: symbol(for: list)).frame(width: 24)
                            .foregroundStyle(list == .overdue ? p.warning : p.accent)
                        Text(localized(list.rawValue))
                        Spacer()
                        Text(String(app.book.tasks(list, now: app.now).count))
                            .monospacedDigit().foregroundStyle(p.muted)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
            }
        }.surface()
    }

    private func symbol(for list: TaskList) -> String {
        switch list {
        case .tomorrow: "sunrise"
        case .upcoming: "calendar"
        case .overdue: "clock.badge.exclamationmark"
        default: "tray"
        }
    }

    private var collections: some View {
        let kinds: [Kind] = [.habit, .goal, .note, .journal, .event]
        let ordered = kinds.sorted { app.prefs.interests.contains($0) && !app.prefs.interests.contains($1) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: type.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(ordered) { kind in
                NavigationLink {
                    CollectionView(kind: kind)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            TintedSymbol(symbol: kind.symbol, pigment: PaperTone.page(for: kind).pigment)
                            Spacer()
                            if app.canRead(kind) {
                                Text(String(app.book.active(kind).count)).monospacedDigit().foregroundStyle(p.muted)
                            } else {
                                Image(systemName: "lock").accessibilityLabel(localized("Locked"))
                            }
                        }
                        Text(localized("all." + kind.rawValue)).font(.body.weight(.medium))
                    }.surface().contentShape(Rectangle())
                }.accessibilityIdentifier("open.\(kind.rawValue)")
            }
        }
    }
}

struct TaskBrowser: View {
    @Environment(Planner.self) private var app
    @State private var list: TaskList
    @State private var sort = SortOrder.schedule
    @State private var category: UUID?
    @State private var priority: Priority?
    @State private var query = ""
    @State private var selecting = false
    @State private var ids = Set<UUID>()
    @State private var deleting = false
    @State private var moving = false
    @State private var newDay = Date()

    init(initial: TaskList) { _list = State(initialValue: initial) }

    private var filtered: [Item] {
        let book = app.book
        return book.tasks(list, now: app.now, category: category, sort: sort).filter {
            (priority == nil || $0.task.priority == priority) && book.matches($0, query: query, unlocked: app.unlocked)
        }
    }
    var body: some View {
        let values = filtered
        List {
            Section {
                Picker(localized("List"), selection: $list) {
                    ForEach(TaskList.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
                }
                if list == .category {
                    Picker(localized("category"), selection: $category) {
                        Text(localized("None")).tag(nil as UUID?)
                        ForEach(app.book.categories) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                DisclosureGroup(localized("Filter")) {
                    Picker(localized("priority"), selection: $priority) {
                        Text(localized("All")).tag(nil as Priority?)
                        ForEach(Priority.allCases, id: \.self) { Text(localized($0.rawValue)).tag(Optional($0)) }
                    }
                    Picker(localized("Sort"), selection: $sort) {
                        ForEach(SortOrder.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
                    }
                }
            }.paperRow()
            Section {
                if values.isEmpty { EmptyStateView(key: "No tasks", illustration: .emptyInboxBloom) }
                ForEach(values) { item in
                    if selecting {
                        Button {
                            if !ids.insert(item.id).inserted { ids.remove(item.id) }
                        } label: {
                            Label(item.title, systemImage: ids.contains(item.id) ? "checkmark.circle.fill" : "circle")
                        }
                    } else {
                        TaskRow(item: item).draggable(item.id.uuidString)
                    }
                }
            }.paperRow()
        }
        .notebook(.eucalyptus)
        .searchable(text: $query, prompt: Text(localized("Search")))
        .journalTitle(localized("tasks"))
        .onChange(of: values.map(\.id)) { _, keys in ids.formIntersection(keys) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(localized(selecting ? "Cancel" : "Select")) {
                    selecting.toggle(); ids.removeAll()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if selecting {
                    Menu {
                        Button(localized("Select all")) { ids = Set(values.map(\.id)) }
                        if !ids.isEmpty {
                            Button(localized("Complete")) { apply(.completed) }
                            Button(localized("Move")) { moving = true }
                            Button(localized(list == .archive ? "Restore" : "Archive")) { apply(.archive) }
                            Button(localized("Delete"), role: .destructive) { deleting = true }
                        }
                    } label: {
                        Label(localized("Actions"), systemImage: "ellipsis.circle")
                    }
                } else {
                    Button(localized("Add"), systemImage: "plus") {
                        var item = Item(.task)
                        if list == .today { item.date = app.now }
                        if list == .tomorrow { item.date = app.calendar.addDays(1, to: app.now) }
                        if list == .category { item.category = category }
                        app.open(item)
                    }
                }
            }
        }
        .confirmRemoval($deleting) {
            app.change { $0.delete(ids) }; selecting = false; ids.removeAll()
        }
        .sheet(isPresented: $moving) {
            NavigationStack {
                DatePicker(localized("Date"), selection: $newDay, displayedComponents: .date).datePickerStyle(
                    .graphical
                )
                .padding().notebook(.blue).toolbar {
                    Button(localized("Move")) {
                        apply(.today); moving = false
                    }
                }
            }.presentationDetents([.medium, .large])
        }
    }

    private func apply(_ action: TaskList) {
        app.change { book in
            for id in ids {
                if action == .completed { book.setDone(id, true); continue }
                guard var item = book.item(id) else { continue }
                if action == .archive {
                    item.archived.toggle()
                } else {
                    item.move(to: newDay, in: book.calendar); item.task.rule.anchor = nil
                }
                book.upsert(item)
            }
        }
        selecting = false
        ids.removeAll()
    }
}

struct CollectionView: View {
    let kind: Kind
    @Environment(Planner.self) private var app
    @State private var archived = false
    @State private var date = Date()
    @State private var calendar = false
    @State private var query = ""

    private var items: [Item] {
        app.book.items.filter {
            $0.archived == archived && $0.kind == kind && (!calendar || $0.scheduled(date, app.calendar))
                && app.book.matches($0, query: query, unlocked: app.unlocked)
        }.sorted { a, b in
            if a.note.pinned != b.note.pinned { return a.note.pinned }
            return (a.date ?? a.modified) > (b.date ?? b.modified)
        }
    }

    var body: some View {
        Group {
            if app.canRead(kind) {
                List {
                    Toggle(localized("archive"), isOn: $archived).paperRow()
                    if kind == .journal {
                        Toggle(localized("calendar"), isOn: $calendar).paperRow()
                        if calendar {
                            let days = app.book.items.filter { $0.kind == .journal && $0.archived == archived }
                                .compactMap(\.date)
                            MarkedMonth(date: $date, start: nil, end: nil, marked: Set(days.map(app.calendar.dayKey)))
                        }
                    }
                    let entries = items
                    if entries.isEmpty { EmptyStateView(key: "No entries", symbol: kind.symbol).paperRow() }
                    ForEach(entries) { item in
                        if kind == .habit && !archived {
                            HabitCard(item: item, day: app.now)
                        } else if kind == .goal && !archived {
                            GoalCard(item: item)
                        } else {
                            TaskRow(item: item)
                        }
                    }.paperRow()
                }
                .notebook(PaperTone.page(for: kind))
                .searchable(text: $query, prompt: Text(localized("Search")))
                .toolbar {
                    Button(localized("Add"), systemImage: "plus") {
                        app.create(kind, date: calendar ? date : nil)
                    }.accessibilityIdentifier("add.\(kind.rawValue)")
                }
            } else {
                ContentUnavailableView {
                    Label(localized("Locked"), systemImage: "lock")
                } actions: {
                    Button(localized("Unlock")) { Task { await app.authenticate() } }.buttonStyle(.borderedProminent)
                }.notebook(.cosmos)
            }
        }.journalTitle(localized("all." + kind.rawValue))
    }
}
