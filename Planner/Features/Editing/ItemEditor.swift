import SwiftUI

struct ItemEditor: View {
    @Environment(Planner.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Item
    @State private var original: Item?
    @State private var deleting = false
    @State private var organizers = false
    @State private var photoBusy = false
    @State private var discard = false
    @State private var submitting = false
    @State private var autosaved = false
    @State private var preview = false
    @State private var finished = false
    @State private var initial: Item

    init(item: Item) {
        _draft = State(initialValue: item)
        _initial = State(initialValue: item)
    }

    private var valid: Bool {
        guard !photoBusy, !draft.title.clean.isEmpty, draft.title.count <= 500 else { return false }
        if let date = draft.date, let end = draft.end, end <= date { return false }
        if draft.kind == .habit && draft.habit.weekdays.isEmpty { return false }
        if draft.kind == .task && draft.task.rule.frequency == .custom && draft.task.rule.weekdays.isEmpty {
            return false
        }
        return true
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    TextField(localized("Title"), text: $draft.title, axis: .vertical)
                        .font(Layout.heading).accessibilityIdentifier("title")
                    BotanicalArt(motif: Illustration.editor(for: draft.kind)).frame(width: 51)
                }
                if draft.kind == .note {
                    Toggle(localized("Pin"), isOn: $draft.note.pinned)
                    Toggle(localized("Preview"), isOn: $preview)
                }
                if preview {
                    MarkdownText(text: draft.text)
                } else {
                    TextField(
                        localized(draft.kind == .note ? "markdownHint" : "Description"), text: $draft.text,
                        axis: .vertical
                    )
                    .lineLimit((draft.kind == .note || draft.kind == .journal ? 5 : 2)...20)
                }
                if autosaved && !app.pendingSave { Label(localized("Saved"), systemImage: "checkmark").font(.caption) }
                if draft.title.count > 500 { Text(localized("titleLimit")).foregroundStyle(.secondary) }
            }.paperRow()
            if draft.kind != .note { ScheduleFields(item: $draft) }
            switch draft.kind {
            case .task: TaskFields(item: $draft)
            case .habit: HabitFields(item: $draft)
            case .goal: GoalFields(item: $draft)
            case .journal: JournalFields(entry: $draft.journal)
            case .event, .note: EmptyView()
            }
            if [.note, .task].contains(draft.kind) {
                Checklist(rows: $draft.checklist, nested: false)
            }
            if [.task, .habit, .goal, .event].contains(draft.kind) {
                ReminderFields(item: $draft)
            }
            if draft.kind != .journal {
                Section {
                    Picker(localized("category"), selection: $draft.category) {
                        Text(localized("None")).tag(nil as UUID?)
                        ForEach(app.book.categories) { Text($0.name).tag(Optional($0.id)) }
                    }
                    ForEach(app.book.tags) { tag in
                        Toggle(
                            "#" + tag.name,
                            isOn: Binding(
                                get: { draft.tags.contains(tag.id) },
                                set: { enabled in
                                    if enabled {
                                        draft.tags.append(tag.id)
                                    } else {
                                        draft.tags.removeAll { $0 == tag.id }
                                    }
                                }))
                    }
                    Button(localized("organize"), systemImage: "tag") { organizers = true }
                    if [.habit, .goal].contains(draft.kind) {
                        Picker(localized("Icon"), selection: $draft.symbol) {
                            ForEach(
                                [
                                    "leaf", "flag", "book", "drop", "figure.walk", "heart", "moon", "music.note",
                                    "star", "sun.max",
                                ], id: \.self
                            ) {
                                Image(systemName: $0).tag($0)
                            }
                        }
                    }
                    ColorPicker(
                        localized("Color"), selection: $draft.color.paint(app.prefs.theme.accent),
                        supportsOpacity: false)
                    if draft.color != nil { Button(localized("Use default")) { draft.color = nil } }
                }.paperRow()
            }
            if [.note, .journal, .task].contains(draft.kind) {
                PhotoFields(photos: $draft.photos, working: $photoBusy)
            }
            if original != nil {
                Section {
                    Button(localized(draft.archived ? "Restore" : "Archive"), systemImage: "archivebox") {
                        draft.archived.toggle()
                        submit()
                    }.disabled(!valid)
                    Button(localized("Delete"), systemImage: "trash", role: .destructive) { deleting = true }
                }.paperRow()
            }
        }
        .notebook(PaperTone.page(for: draft.kind))
        .journalTitle(localized(draft.kind.rawValue))
        .navigationDestination(isPresented: $organizers) { OrganizeView() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(localized("Cancel")) {
                    if draft != initial { discard = true } else { finished = true; dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(localized("Save")) { submit() }.disabled(!valid || submitting).accessibilityIdentifier("save")
            }
        }
        .onAppear {
            if original == nil { original = app.book.item(draft.id) }
            if let id = draft.category, !app.book.categories.contains(where: { $0.id == id }) { draft.category = nil }
            let validTags = Set(app.book.tags.map(\.id))
            draft.tags.removeAll { !validTags.contains($0) }
        }
        .interactiveDismissDisabled(draft != initial || photoBusy)
        .confirmationDialog(localized("discardPrompt"), isPresented: $discard, titleVisibility: .visible) {
            Button(localized("Discard"), role: .destructive) {
                finished = true; dismiss()
            }
        }
        .confirmRemoval($deleting) {
            finished = true
            app.change { $0.delete([draft.id]) }
            dismiss()
        }
        .task(id: draft) {
            guard draft.kind == .note, valid, draft != initial else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            if !finished && !submitting { persist(automatic: true) }
        }
        .onDisappear {
            if draft.kind == .note, valid, draft != initial, !finished, !organizers { persist(automatic: true) }
        }
    }

    private func persist(automatic: Bool) {
        var value = draft
        value.title = value.title.clean
        if let original, original.modified != app.book.item(value.id)?.modified {
            app.issue = localized("changedError")
            return
        }
        if !automatic {
            value.checklist.removeAll { $0.title.clean.isEmpty }
            value.task.subtasks.removeAll { $0.title.clean.isEmpty }
            value.goal.milestones.removeAll { $0.title.clean.isEmpty }
        }
        if value.date != original?.date { value.task.rule.anchor = nil }
        if value.kind == .event && !value.timed, let day = value.date {
            value.date = app.calendar.startOfDay(for: day)
            value.end = app.calendar.addDays(1, to: app.calendar.startOfDay(for: day))
        }
        app.change { $0.upsert(value) }
        original = app.book.item(value.id)
        initial = draft
        autosaved = automatic
        if !automatic { finished = true }
    }

    private func submit() {
        guard valid, !submitting else { return }
        submitting = true
        persist(automatic: false)
        if finished { app.pulse(); dismiss() }
        submitting = false
    }
}

struct MarkdownText: View {
    let text: String
    var body: some View {
        if let value = try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        {
            Text(value).textSelection(.enabled)
        } else {
            Text(text).textSelection(.enabled)
        }
    }
}

struct Checklist: View {
    @Binding var rows: [Subtask]
    let nested: Bool
    var body: some View {
        Section(localized(nested ? "Subtasks" : "Checklist")) {
            ForEach($rows) { $row in
                HStack {
                    Button(localized("Complete"), systemImage: row.done ? "checkmark.circle.fill" : "circle") {
                        row.done.toggle()
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).frame(minWidth: 40, minHeight: 44)
                        .accessibilityValue(localized(row.done ? "completed" : "Open"))
                    TextField(localized("Title"), text: $row.title, axis: .vertical).strikethrough(row.done)
                    if nested && row.id != rows.first?.id {
                        Menu {
                            ForEach(0..<3, id: \.self) { depth in
                                Button("\(localized("Level")) \(depth + 1)") { row.level = depth }
                            }
                        } label: {
                            Label(localized("Level"), systemImage: "increase.indent").labelStyle(.iconOnly)
                        }
                    }
                }.padding(.leading, CGFloat(row.level * 14))
            }.onDelete { rows.remove(atOffsets: $0) }.onMove { rows.move(fromOffsets: $0, toOffset: $1) }
            Button(localized("Add"), systemImage: "plus") { rows.append(Subtask()) }
        }.paperRow()
    }
}
