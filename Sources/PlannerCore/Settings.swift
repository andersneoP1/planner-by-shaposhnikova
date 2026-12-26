import Foundation

enum Appearance: String, Codable, CaseIterable, Sendable { case system, light, dark, oled }
enum GlassLevel: String, Codable, CaseIterable, Sendable { case off, regular, clear }
enum PlotStyle: String, Codable, CaseIterable, Sendable { case bars, line }
enum HomeSection: String, Codable, CaseIterable, Sendable {
    case agenda, overdue, important, tasks, habits, goals, summary, review
}
enum AlertType: String, Codable, CaseIterable, Sendable {
    case task, habit, goal, morning, evening, focus
}
enum Language: String, Codable, CaseIterable, Sendable { case system, en, ru }

struct CustomTheme: Entity {
    var id = UUID()
    var name: String
    var accent: Int
    var background: Int?
    var card: Int?
    var appearance = Appearance.system
    var contrast = false
    var compact = false
    var glass = GlassLevel.regular
    var plot = PlotStyle.bars

    func usesDarkMode(systemDark: Bool) -> Bool {
        switch appearance {
        case .system: systemDark
        case .light: false
        case .dark, .oled: true
        }
    }

    static let presets: [CustomTheme] =
        ([
            .init(name: "Apple Classic", accent: 0x0071DB),
            .init(name: "Midnight", accent: 0xA6B8FF, background: 0x11182A, card: 0x202B43, appearance: .dark),
            .init(name: "Lavender", accent: 0x694D80),
            .init(name: "Ocean", accent: 0x007890),
            .init(name: "Forest", accent: 0x167359),
            .init(name: "Sunset", accent: 0xC04E22),
            .init(name: "Rose", accent: 0xB73866),
            .init(name: "Monochrome", accent: 0x393939),
            .init(name: "Graphite", accent: 0x96C4C8, appearance: .dark),
            .init(
                name: "Minimal", accent: 0x344964, background: 0xF9F8F3, card: 0xFFFFFF, appearance: .light,
                compact: true, glass: .off),
            .init(name: "OLED Black", accent: 0xA2E8B4, appearance: .oled),
        ] as [CustomTheme]).enumerated().map { index, preset in
            var value = preset
            value.id = UUID(uuid: (0x4C, 0x55, 0x4D, 0x41, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, UInt8(index)))
            return value
        }
}

struct FocusSettings: Codable, Equatable, Sendable {
    var work = 25
    var short = 5
    var long = 15
    var cycles = 4
    func duration(_ phase: Phase) -> Int {
        switch phase {
        case .work: work
        case .short: short
        case .long: long
        }
    }
}

struct UserPreferences: Codable, Equatable, Sendable {
    var onboarded = false
    var name = ""
    var interests: Set<Kind> = []
    var theme = CustomTheme.presets[2]
    var custom: [CustomTheme] = []
    var firstDay = 2
    var language = Language.system
    var hours24 = true
    var numericDates = false
    var order = HomeSection.allCases
    var hidden: Set<HomeSection> = []
    var haptics = true
    var motion = true
    var protectJournal = false
    var protectNotes = false
    var recent: [String] = []
    var alerts: Set<AlertType> = []
    var morning = 8 * 60
    var evening = 21 * 60
    var focus = FocusSettings()
    var appleCalendar = false
    var hiddenCalendars: Set<String> = []
    var widgetTitles = false

    func protected(_ kind: Kind) -> Bool {
        (kind == .journal && protectJournal) || (kind == .note && protectNotes)
    }
    var locale: Locale { language == .system ? .autoupdatingCurrent : Locale(identifier: language.rawValue) }
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = locale
        c.timeZone = .autoupdatingCurrent
        c.firstWeekday = firstDay
        return c
    }
}

struct ThemeColors: Sendable {
    let background: Int
    let card: Int
    let accent: Int
    let ink: Int
    let muted: Int
    let warning: Int
    let positive: Int

    init(theme: CustomTheme, night systemDark: Bool, strong: Bool) {
        let night = theme.usesDarkMode(systemDark: systemDark)
        let canvas = theme.appearance == .oled ? 0 : (night ? 0x1C1921 : 0xF4F1E9)
        let base = theme.appearance == .oled ? canvas : theme.background ?? canvas
        let inkBase = night ? 0xFFFFFF : 0x000000
        let limit: Double = strong ? 7 : 4.5
        let bg = base.contrast(inkBase) >= limit ? base : canvas
        let surface = theme.card ?? (night ? 0x2B2631 : 0xFFFCF7)
        let panel = surface.contrast(inkBase) >= limit ? surface : (night ? 0x2B2631 : 0xFFFCF7)
        let text = inkBase
        func readable(_ seed: Int, ratio: Double = 4.5) -> Int {
            for i in 0...20 {
                let rgb = seed.blend(text, Double(i) / 20)
                if rgb.contrast(bg) >= ratio && rgb.contrast(panel) >= ratio { return rgb }
            }
            return text
        }
        background = bg
        card = panel
        ink = readable(night ? 0xF8F0E9 : 0x29232B, ratio: strong ? 7 : 4.5)
        muted = readable(night ? 0xCFC2CF : 0x665D66, ratio: strong ? 7 : 4.5)
        // The previous release persisted the original Lavender swatch in device preferences.
        let classic = theme.id == CustomTheme.presets[2].id && theme.accent == 0x7051C7
        accent = readable(classic ? CustomTheme.presets[2].accent : theme.accent, ratio: limit)
        warning = readable(0xA3434A, ratio: limit)
        positive = readable(0x47684B, ratio: limit)
    }
}

extension Int {
    var luma: Double {
        func linear(_ component: Int) -> Double {
            let value = Double(component & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(self >> 16) + 0.7152 * linear(self >> 8) + 0.0722 * linear(self)
    }
    func contrast(_ other: Int) -> Double {
        (Swift.max(luma, other.luma) + 0.05) / (Swift.min(luma, other.luma) + 0.05)
    }
    func blend(_ other: Int, _ amount: Double) -> Int {
        func part(_ shift: Int) -> Int {
            let a = Double(self >> shift & 255), b = Double(other >> shift & 255)
            return Int(a + (b - a) * amount) << shift
        }
        return part(16) | part(8) | part(0)
    }
}
