import XCTest
import UIKit
@testable import Luma

final class DatabaseTests: XCTestCase {
    @MainActor
    func testBundledArtworkAndTypography() {
        for name in ["NotoSerifDisplay-Regular", "NotoSerifDisplay-Italic"] {
            XCTAssertNotNil(UIFont(name: name, size: 24), name)
        }
        XCTAssertEqual(Illustration.allCases.count, 20)
        for motif in Illustration.allCases {
            XCTAssertNotNil(UIImage(named: motif.rawValue), motif.rawValue)
        }
        XCTAssertNotNil(UIColor(named: "Paper"))
    }

    @MainActor
    func testReopenOnDisk() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        let start = Date(timeIntervalSince1970: 1_735_732_800)
        var snapshot = Book()
        snapshot.prefs.name = "Test"
        snapshot.items = [Item(.task, title: "Persist", date: start, now: start)]
        snapshot.clock.start(at: start, settings: snapshot.prefs.focus)
        do {
            let first = Database(directory: directory)
            let initial = try await first.load()
            try await first.save(snapshot, since: initial)
        }
        let reopened = Database(directory: directory)
        let restored = try await reopened.load()
        XCTAssertEqual(restored, snapshot)
    }

    @MainActor
    func testReadModifyRemoveInFreshContexts() async throws {
        let store = Database(ephemeral: true)
        let initial = try await store.load()
        var book = initial
        XCTAssertTrue(book.items.isEmpty)
        let task = Item(.task, title: "Test", date: Date(timeIntervalSince1970: 1_735_732_800))
        book.upsert(task)
        book.prefs.protectJournal = true
        book.prefs.theme = CustomTheme.presets[1]
        try await store.save(book, since: initial)
        let saved = try await store.load()
        XCTAssertEqual(book, saved)
        book.setDone(task.id, true)
        try await store.save(book, since: saved)
        let completed = try await store.load()
        XCTAssertEqual(completed.items.first?.done, true)
        var stale = saved
        stale.items[0].title = "Edit while offline"
        do {
            try await store.save(stale, since: saved)
            XCTFail("Concurrent edit should require an explicit choice")
        } catch DataIssue.conflict {
            let unchanged = try await store.load()
            XCTAssertEqual(unchanged, completed)
        }
        book.delete([task.id])
        try await store.save(book, since: completed, replacing: true)
        let empty = try await store.load()
        XCTAssertTrue(empty.items.isEmpty)
        XCTAssertTrue(empty.prefs.protectJournal)
    }

    @MainActor
    func testCustomColorsReachContrastThreshold() {
        for accent in [0xFFFFFF, 0x000000, 0xFAEFA1, 0x888888] {
            for night in [true, false] {
                let t = CustomTheme(name: "Contrast", accent: accent, background: 0xFEFEFE)
                let palette = Palette(theme: t, scheme: night ? .dark : .light, contrast: false, transparent: true)
                XCTAssertGreaterThanOrEqual(palette.accent.rgb.contrast(palette.background.rgb), 4.49)
                XCTAssertGreaterThanOrEqual(palette.accent.rgb.contrast(palette.card.rgb), 4.49)
            }
        }
    }
}
