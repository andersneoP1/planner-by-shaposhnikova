import SwiftUI

struct GlobalSearch: View {
    @Environment(Planner.self) var app
    @State private var query = ""
    @State private var kind: Kind?
    @State private var archive = false
    var body: some View {
        let result = app.book.items.filter {
            (kind == nil || $0.kind == kind) && (archive || !$0.archived)
                && app.book.matches($0, query: query, unlocked: app.unlocked)
        }
        List {
            SearchField(query: $query).onSubmit { remember() }.paperRow()
            Picker(localized("Filter"), selection: $kind) {
                Text(localized("All")).tag(nil as Kind?)
                ForEach(Kind.allCases) { Text(localized($0.rawValue)).tag(Optional($0)) }
            }.paperRow()
            Toggle(localized("Include archive"), isOn: $archive).paperRow()
            if query.isEmpty && !app.prefs.recent.isEmpty {
                Section(localized("Recent")) {
                    ForEach(app.prefs.recent, id: \.self) { value in Button(value) { query = value } }
                    Button(localized("Clear")) { app.change { $0.prefs.recent = [] } }
                }.paperRow()
            }
            if !app.unlocked && (app.prefs.protectJournal || app.prefs.protectNotes) {
                Button(localized("Search private entries"), systemImage: "lock") { Task { await app.authenticate() } }
            }
            if result.isEmpty { EmptyStateView(key: "No results", symbol: "magnifyingglass") }
            ForEach(Kind.allCases) { type in
                let matches = result.filter { $0.kind == type }
                if !matches.isEmpty {
                    Section(localized(type.rawValue)) {
                        ForEach(matches) { item in
                            Button {
                                remember()
                                app.open(item)
                            } label: {
                                Label(item.title, systemImage: item.symbol)
                            }
                        }
                    }.paperRow()
                }
            }
        }.notebook(.blue).journalTitle(localized("Search")).toolbar { CloseButton() }
    }

    private func remember() {
        guard !query.clean.isEmpty, !app.prefs.protectJournal, !app.prefs.protectNotes else { return }
        app.change { book in
            book.prefs.recent = [query.clean] + book.prefs.recent.filter { $0 != query.clean }.prefix(7)
        }
    }
}
