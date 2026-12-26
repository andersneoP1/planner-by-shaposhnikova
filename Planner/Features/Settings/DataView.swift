import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .plainText] }
    let bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw DataIssue.invalid }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct DataView: View {
    @Environment(Planner.self) private var app
    @Environment(\.scenePhase) private var phase
    @State private var file: ExportDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var confirm = false
    @State private var pending: Book?
    @State private var deleting = false
    @State private var format = Book.Export.backup
    @State private var working = false

    private var type: UTType {
        switch format {
        case .backup: .json
        case .markdown: .plainText
        default: .commaSeparatedText
        }
    }

    var body: some View {
        Form {
            Section {
                ForEach(Book.Export.allCases, id: \.self) { value in
                    Button(localized(value.rawValue), systemImage: "square.and.arrow.up") { export(value) }
                }
            } header: {
                Text(localized("Export"))
            } footer: {
                Text(localized("exportHint"))
            }.paperRow()
            Section {
                Button(localized("Import JSON"), systemImage: "square.and.arrow.down") {
                    Task { if await allow() { importing = true } }
                }
            } footer: {
                Text(localized("importHint"))
            }.paperRow()
            if working { LoadingStateView() }
            Section {
                Button(localized("Erase all"), role: .destructive) {
                    Task { if await allow() { deleting = true } }
                }
            }.paperRow()
        }
        .disabled(working)
        .notebook(.blue).journalTitle(localized("Data"))
        .fileExporter(
            isPresented: $exporting, document: file, contentType: type,
            defaultFilename: Product.name + "-" + format.rawValue
        ) { result in
            if case .failure = result { app.issue = localized("exportError") }
            file = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { load(try result.get()) } catch { app.issue = localized("importError") }
        }
        .confirmationDialog(
            localized("replacePrompt"), isPresented: $confirm, titleVisibility: .visible, presenting: pending
        ) { value in
            Button(localized("Replace"), role: .destructive) {
                Task {
                    guard await allow() else { return }
                    var copy = value
                    copy.prefs.protectJournal = copy.prefs.protectJournal || app.prefs.protectJournal
                    copy.prefs.protectNotes = copy.prefs.protectNotes || app.prefs.protectNotes
                    copy.prefs.recent = []
                    copy.prefs.widgetTitles = false
                    copy.prefs.appleCalendar = false
                    copy.prefs.alerts = []
                    copy.prefs.onboarded = true
                    copy.settle()
                    app.change({ $0 = copy }, replace: true)
                    app.unlocked = false
                    pending = nil
                    app.resetKey = UUID()
                }
            }
            Button(localized("Cancel"), role: .cancel) { pending = nil }
        } message: { value in
            Text("\(localized("Entries")) · \(app.book.items.count) → \(value.items.count)\n\(localized("importHint"))")
        }
        .confirmationDialog(localized("erasePrompt"), isPresented: $deleting, titleVisibility: .visible) {
            Button(localized("Erase all"), role: .destructive) {
                Task {
                    guard await allow() else { return }
                    app.change({ $0 = Book() }, replace: true)
                    await app.flush()
                    if !app.pendingSave {
                        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                        app.unlocked = false
                        app.selected = .now
                        app.page = .today
                        app.resetKey = UUID()
                        app.onboarding = true
                    }
                }
            }
        }
        .onChange(of: phase) { _, value in
            if value == .background { pending = nil; confirm = false; file = nil }
        }
    }

    private func allow() async -> Bool {
        if app.prefs.protectNotes || app.prefs.protectJournal {
            if !app.unlocked { return await app.authenticate() }
        }
        return true
    }

    private func export(_ value: Book.Export) {
        working = true
        Task {
            defer { working = false }
            guard await allow() else { return }
            let snapshot = app.book
            do {
                let bytes = try await Task.detached { try snapshot.export(value) }.value
                guard app.canRead(.journal), app.canRead(.note) else { return }
                format = value
                file = ExportDocument(bytes)
                exporting = true
            } catch { app.issue = localized("exportError") }
        }
    }

    private func load(_ url: URL) {
        working = true
        Task {
            defer { working = false }
            do {
                pending = try await Task.detached {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    let data = try handle.read(upToCount: Backup.maxBytes + 1)
                    try handle.close()
                    guard let data else { throw DataIssue.invalid }
                    return try Backup.decode(data)
                }.value
                confirm = true
            } catch { app.issue = localized("importError") }
        }
    }
}
