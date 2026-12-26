import SwiftUI

enum Layout {
    static let radius: CGFloat = 24
    static let gutter: CGFloat = 18
    static let hit: CGFloat = 44
    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle, italic: Bool = false) -> Font {
        .custom(italic ? "NotoSerifDisplay-Italic" : "NotoSerifDisplay-Regular", size: size, relativeTo: style)
    }
    static let title = serif(37, relativeTo: .largeTitle)
    static let heading = serif(23, relativeTo: .title2)
    static let subheading = serif(21, relativeTo: .title3, italic: true)
    static let value = serif(32, relativeTo: .title)
    static let motion = Animation.smooth(duration: 0.26)
}

extension Color {
    init(rgb: Int) {
        self.init(
            .sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255, opacity: 1)
    }
    var rgb: Int {
        let c = resolve(in: EnvironmentValues())
        func byte(_ value: Float) -> Int { Int((min(max(0, value), 1) * 255).rounded()) }
        return (byte(c.red) << 16) | (byte(c.green) << 8) | byte(c.blue)
    }
}

struct Palette: Sendable {
    let background: Color
    let card: Color
    let accent: Color
    let ink: Color
    let muted: Color
    let gap: CGFloat
    let glass: GlassLevel
    let warning: Color
    let positive: Color
    let dark: Bool
    let decorated: Bool
    let soft: Bool
    var onAccent: Color { dark ? .black : .white }
    var rule: Color { ink.opacity(soft ? 0.12 : 0.32) }
    var sheet: Color { card.opacity(soft ? 0.89 : 1) }

    init(theme: CustomTheme, scheme: ColorScheme, contrast: Bool, transparent: Bool) {
        let night = theme.usesDarkMode(systemDark: scheme == .dark)
        dark = night
        let strong = contrast || theme.contrast
        let colors = ThemeColors(theme: theme, night: night, strong: strong)
        decorated = !strong && transparent && theme.appearance != .oled
        soft = !strong && transparent && theme.glass != .off
        background = Color(rgb: colors.background)
        card = Color(rgb: colors.card)
        accent = Color(rgb: colors.accent)
        ink = Color(rgb: colors.ink)
        muted = Color(rgb: colors.muted)
        warning = Color(rgb: colors.warning)
        positive = Color(rgb: colors.positive)
        gap = theme.compact ? 10 : 16
        glass = transparent && !strong ? theme.glass : .off
    }
}

extension CustomTheme {
    var scheme: ColorScheme? {
        switch appearance {
        case .system: nil
        case .light: .light
        case .dark, .oled: .dark
        }
    }
}

extension EnvironmentValues {
    @Entry var palette = Palette(theme: CustomTheme.presets[2], scheme: .light, contrast: false, transparent: true)
}

struct ThemeEngine: ViewModifier {
    @Environment(\.colorScheme) var scheme
    @Environment(\.colorSchemeContrast) var contrast
    @Environment(\.accessibilityReduceTransparency) var reduce
    @Environment(\.accessibilityReduceMotion) var motion
    let prefs: UserPreferences

    func body(content: Content) -> some View {
        let theme = prefs.theme
        let palette = Palette(
            theme: theme, scheme: theme.scheme ?? scheme, contrast: contrast == .increased, transparent: !reduce)
        content.environment(\.palette, palette)
            .environment(\.calendar, prefs.calendar)
            .environment(\.locale, prefs.locale)
            .preferredColorScheme(theme.scheme)
            .tint(palette.accent)
            .transaction { if motion || !prefs.motion { $0.disablesAnimations = true } }
    }
}

extension UserPreferences {
    func format(_ date: Date, _ style: String = "date") -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        switch style {
        case "time": formatter.dateFormat = hours24 ? "HH:mm" : "h:mm a"
        case "month": formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        case "day": formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        case "weekday": formatter.setLocalizedDateFormatFromTemplate("EEEE")
        case "short": formatter.setLocalizedDateFormatFromTemplate("EE")
        default: formatter.setLocalizedDateFormatFromTemplate(numericDates ? "ddMMyyyy" : "d MMM yyyy")
        }
        return formatter.string(from: date)
    }
}

extension Binding where Value == Int {
    var paint: Binding<Color> { .init(get: { Color(rgb: wrappedValue) }, set: { wrappedValue = $0.rgb }) }
}

extension Binding where Value == Int? {
    func paint(_ fallback: Int) -> Binding<Color> {
        .init(get: { Color(rgb: wrappedValue ?? fallback) }, set: { wrappedValue = $0.rgb })
    }
}

enum PaperTone {
    case cosmos, eucalyptus, blue, meadow

    var pigment: Color {
        switch self {
        case .cosmos: Color(rgb: 0xA289C4)
        case .eucalyptus: Color(rgb: 0x93A673)
        case .blue: Color(rgb: 0x809ECB)
        case .meadow: Color(rgb: 0xDEB766)
        }
    }

    static func page(for kind: Kind) -> PaperTone {
        switch kind {
        case .habit, .task: .eucalyptus
        case .event, .note: .blue
        case .journal: .cosmos
        case .goal: .meadow
        }
    }
}

/// Each piece of artwork belongs to a single place, independently of the page's background tint.
enum Illustration: String, CaseIterable {
    case welcomeBloom = "Cosmos"
    case interestBranch = "Eucalyptus"
    case styleBloom = "Iris"
    case reminderBloom = "Orchid"
    case dayBloom = "Peony"
    case openDayBloom = "Daisy"
    case monthBloom = "ForgetMeNot"
    case planBloom = "AppleBlossom"
    case reportBloom = "Poppy"
    case profileBloom = "Lilac"
    case focusBloom = "Bellflower"
    case taskBloom = "Tulip"
    case eventBloom = "Dahlia"
    case journalBloom = "Magnolia"
    case noteBloom = "Pansy"
    case goalBloom = "Sunflower"
    case habitBloom = "Cornflower"
    case freeDateBloom = "Daffodil"
    case emptyReportGrass = "Meadow"
    case emptyInboxBloom = "Lily"

    static func editor(for kind: Kind) -> Illustration {
        switch kind {
        case .task: .taskBloom
        case .event: .eventBloom
        case .habit: .habitBloom
        case .goal: .goalBloom
        case .journal: .journalBloom
        case .note: .noteBloom
        }
    }
}

struct BotanicalArt: View {
    let motif: Illustration
    var body: some View {
        Image(decorative: motif.rawValue).resizable().scaledToFit()
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// Soft washes stay at the edges so that the middle of the page remains readable.
struct Paper: View {
    @Environment(\.palette) private var p
    let motif: PaperTone

    var body: some View {
        ZStack {
            p.background
            if p.decorated {
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    let span = min(w, h * 0.8)
                    wash(motif.pigment, span: span, angle: -38)
                        .position(x: w * 0.83, y: h * 0.13)
                    wash(p.accent, span: span * 0.9, angle: 27)
                        .opacity(0.34).position(x: w * 0.14, y: h * 0.92)
                    wash(Color(rgb: 0xDA98A3), span: span * 0.73, angle: 61)
                        .opacity(0.53).position(x: w * 0.99, y: h * 0.66)
                }
            }
        }.clipped().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func wash(_ color: Color, span: CGFloat, angle: Double) -> some View {
        EllipticalGradient(
            colors: [color.opacity(p.dark ? 0.21 : 0.39), color.opacity(0.12), color.opacity(0)],
            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
        )
        .frame(width: span * 1.25, height: span * 0.68).rotationEffect(.degrees(angle))
    }
}

private struct NotebookPage: ViewModifier {
    @Environment(\.palette) var p
    let motif: PaperTone
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { Paper(motif: motif) }
            .listSectionSpacing(.compact)
            .environment(\.defaultMinListRowHeight, Layout.hit)
            .tint(p.accent)
    }
}

private struct PaperRow: ViewModifier {
    @Environment(\.palette) var p
    func body(content: Content) -> some View {
        content.listRowBackground(p.sheet).listRowSeparatorTint(p.rule)
    }
}

extension View {
    func notebook(_ motif: PaperTone = .cosmos) -> some View { modifier(NotebookPage(motif: motif)) }
    func paperRow() -> some View { modifier(PaperRow()) }
    func titleRow() -> some View {
        listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets())
    }

    func journalTitle(_ text: String, brand: Bool = false) -> some View {
        navigationTitle(text).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(brand ? Product.name : text)
                        .font(Layout.serif(21, relativeTo: .headline, italic: brand))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .accessibilityHidden(brand)
                }
            }
    }
}
