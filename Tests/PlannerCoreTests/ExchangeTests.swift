import Foundation
import Testing
#if SWIFT_PACKAGE
    @testable import PlannerCore
#else
    @testable import Luma
#endif

@Test func roundTrip() throws {
    var book = Book()
    book.items = Kind.allCases.map { Item($0, title: $0.rawValue, now: fixed) }
    var theme = CustomTheme.presets[0]
    theme.name = "My theme"
    theme.accent = 0xFFAABB
    book.prefs.custom = [theme]
    book.prefs.theme = theme
    book.clock.start(at: fixed, settings: book.prefs.focus)
    let json = try book.export(.backup)
    #expect(try Backup.decode(json) == book)
}

@Test func legacyMigration() throws {
    struct Legacy: Encodable {
        let version = 0
        let items: [Item]
    }
    let items = [Item(.task, title: "Older task")]
    let legacy = try JSONEncoder().encode(Legacy(items: items))
    let book = try Backup.decode(legacy)
    #expect(book.items == items)
    #expect(book.sessions.isEmpty)
    #expect(try Backup.decode(Backup(book: book).encode()) == book)
}

@Test func invalidImport() throws {
    #expect(throws: DataIssue.unsupported) { try Backup.decode(Data(#"{"version":99}"#.utf8)) }
    #expect(throws: (any Error).self) { try Backup.decode(Data("{".utf8)) }
    let task = Item(.task, title: "One")
    var book = Book(items: [task, task])
    #expect(throws: DataIssue.invalid) { try book.validate() }
    book.items = [task]
    book.items[0].task.goalID = UUID()
    #expect(throws: DataIssue.invalid) { try book.validate() }
    book.items = []
    book.clock.total = -1
    #expect(throws: DataIssue.invalid) { try book.validate() }
}

@Test func csvAndMarkdown() throws {
    var note = Item(.note, title: "Ideas")
    note.text = "Привет"
    note.checklist.append(Subtask(title: "One", done: true))
    let task = Item(.task, title: "=3,\"test\"")
    let book = Book(items: [note, task])
    let csv = String(decoding: try book.export(.tasksCSV), as: UTF8.self)
    #expect(csv.contains("'=3,\"\"test\"\""))
    let text = String(decoding: try book.export(.markdown), as: UTF8.self)
    #expect(text.contains("Привет") && text.contains("- [x] One"))
    #expect(!text.contains("=3"))
}

@Test func themeColorsRemainReadable() {
    #expect(Set(CustomTheme.presets.map(\.id)).count == 11)
    for night in [false, true] {
        for strong in [false, true] {
            for color in [0x000000, 0x111111, 0x686868, 0x707070, 0x777777, 0xEEEEEE, 0xFFFFFF, 0xA1B2C3] {
                let theme = CustomTheme(name: "Read", accent: color, background: color, card: color)
                let palette = ThemeColors(theme: theme, night: night, strong: strong)
                for ink in [palette.accent, palette.ink, palette.muted, palette.positive, palette.warning] {
                    let ratio = strong ? 7.0 : 4.5
                    #expect(ink.contrast(palette.background) >= ratio)
                    #expect(ink.contrast(palette.card) >= ratio)
                }
            }
        }
    }
}

@Test func externalEditsDoNotGetOverwritten() throws {
    var item = Item(.note, title: "First")
    let original = Record.item(item)
    item.text = "From phone"
    let local = Record.item(item)
    item.text = "From tablet"
    let external = try JSONEncoder().encode(Record.item(item))
    #expect(throws: DataIssue.conflict) {
        try Record.verifyWrite(existing: external, previous: original, target: local)
    }
    #expect(throws: DataIssue.conflict) {
        try Record.verifyWrite(existing: nil, previous: original, target: local)
    }
    #expect(throws: DataIssue.conflict) {
        try Record.verifyWrite(existing: external, previous: original, target: nil)
    }
    try Record.verifyWrite(existing: JSONEncoder().encode(original), previous: original, target: local)
    try Record.verifyWrite(existing: JSONEncoder().encode(local), previous: original, target: local)
}

@Test func persistenceIndexExcludesLocalPreferences() throws {
    var book = Book()
    book.items = [Item(.journal, title: "Thoughts"), Item(.event, title: "Coffee")]
    book.categories = [Category(name: "Travel")]
    book.tags = [Tag(name: "Work")]
    let content = Record.index(book)
    #expect(content.count == 4)
    book.prefs.language = .ru
    book.prefs.protectJournal = true
    book.clock.start(at: fixed, settings: book.prefs.focus)
    #expect(Record.index(book) == content)
    let device = DeviceData(prefs: book.prefs, clock: book.clock)
    let stored = try JSONDecoder().decode(DeviceData.self, from: JSONEncoder().encode(device))
    #expect(stored.prefs == book.prefs)
    #expect(stored.clock == book.clock)
}

@Test func paperPaletteAndLegacyLavender() throws {
    let prefs = UserPreferences()
    let light = ThemeColors(theme: prefs.theme, night: false, strong: false)
    #expect(light.background == 0xF4F1E9)
    #expect(light.card == 0xFFFCF7)
    var previous = prefs.theme
    previous.accent = 0x7051C7
    let saved = try JSONDecoder().decode(CustomTheme.self, from: JSONEncoder().encode(previous))
    #expect(saved.accent == 0x7051C7)
    #expect(ThemeColors(theme: saved, night: false, strong: false).accent == light.accent)
    previous.id = UUID()
    #expect(ThemeColors(theme: previous, night: false, strong: false).accent == 0x7051C7)
    for theme in CustomTheme.presets {
        for night in [true, false] {
            for strong in [true, false] {
                let palette = ThemeColors(theme: theme, night: night, strong: strong)
                let ratio = strong ? 7.0 : 4.5
                for color in [palette.accent, palette.muted, palette.ink, palette.positive, palette.warning] {
                    #expect(color.contrast(palette.background) >= ratio)
                    #expect(color.contrast(palette.card) >= ratio)
                }
                if theme.appearance == .oled { #expect(palette.background == 0x000000) }
                let dark = theme.usesDarkMode(systemDark: night)
                #expect(palette.accent.contrast(dark ? 0x000000 : 0xFFFFFF) >= ratio)
            }
        }
    }
}
