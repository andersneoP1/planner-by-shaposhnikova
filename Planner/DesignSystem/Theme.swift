import SwiftUI

enum Layout {
    static let radius: CGFloat = 22
    static let gutter: CGFloat = 18
    static let hit: CGFloat = 44
    static let heading = Font.title2.weight(.semibold)
    static let value = Font.system(.title, design: .rounded, weight: .semibold)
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

    init(theme: CustomTheme, scheme: ColorScheme, contrast: Bool, transparent: Bool) {
        let night = scheme == .dark
        dark = night
        let strong = contrast || theme.contrast
        let colors = ThemeColors(theme: theme, night: night, strong: strong)
        background = Color(rgb: colors.background)
        card = Color(rgb: colors.card)
        accent = Color(rgb: colors.accent)
        ink = Color(rgb: colors.ink)
        muted = Color(rgb: colors.muted)
        warning = Color(rgb: colors.warning)
        positive = Color(rgb: colors.positive)
        gap = theme.compact ? 9 : 16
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
