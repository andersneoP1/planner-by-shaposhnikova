import SwiftUI

struct ThemesView: View {
    @Environment(Planner.self) private var app
    @State private var editor: CustomTheme?
    @State private var remove: CustomTheme?
    @State private var alternate = UIApplication.shared.alternateIconName
    @State private var choosing = false

    var body: some View {
        Form {
            Section {
                ThemePreview(theme: app.prefs.theme)
                ThemeControls(theme: app.pref(\.theme))
            }.paperRow()
            Section(localized("Palettes")) {
                ForEach(CustomTheme.presets) { preset in
                    themeButton(
                        preset,
                        selected: !app.prefs.custom.contains(where: { $0.id == app.prefs.theme.id })
                            && preset.name == app.prefs.theme.name)
                }
            }.paperRow()
            Section(localized("My themes")) {
                ForEach(app.prefs.custom) { theme in
                    themeButton(theme, selected: theme.id == app.prefs.theme.id)
                        .contextMenu {
                            Button(localized("Edit")) { editor = theme }
                            Button(localized("Duplicate")) { duplicate(theme) }
                            Button(localized("Delete"), role: .destructive) { remove = theme }
                        }.swipeActions {
                            Button(localized("Delete"), role: .destructive) { remove = theme }
                            Button(localized("Edit")) { editor = theme }
                        }
                }
                Button(localized("Create theme"), systemImage: "plus") { duplicate(app.prefs.theme) }
                if app.prefs.custom.contains(where: { $0.id == app.prefs.theme.id }) {
                    Button(localized("Save changes")) { save(app.prefs.theme) }
                }
                Button(localized("Restore defaults")) { app.change { $0.prefs.theme = CustomTheme.presets[2] } }
            }.paperRow()
            if UIApplication.shared.supportsAlternateIcons {
                Section(localized("App icon")) {
                    ForEach(["AppIcon", "OceanIcon", "ForestIcon"], id: \.self) { icon in
                        Button {
                            let name = icon == "AppIcon" ? nil : icon
                            choosing = true
                            Task {
                                defer { choosing = false }
                                do {
                                    try await UIApplication.shared.setAlternateIconName(name)
                                    alternate = name
                                } catch { app.issue = localized("iconError") }
                            }
                        } label: {
                            HStack {
                                Image(icon + "Preview").resizable().frame(width: 46, height: 46)
                                    .clipShape(.rect(cornerRadius: 11)).accessibilityHidden(true)
                                Text(localized(icon))
                                Spacer()
                                if (alternate ?? "AppIcon") == icon { Image(systemName: "checkmark") }
                            }
                        }.disabled(choosing)
                    }
                }.paperRow()
            }
        }
        .notebook(.cosmos).journalTitle(localized("Appearance"))
        .sheet(item: $editor) { value in ThemeEditor(theme: value, save: save) }
        .confirmationDialog(
            localized("deletePrompt"), isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
            titleVisibility: .visible, presenting: remove
        ) { theme in
            Button(localized("Delete"), role: .destructive) {
                app.change { book in
                    book.prefs.custom.removeAll { $0.id == theme.id }
                    if book.prefs.theme.id == theme.id { book.prefs.theme = CustomTheme.presets[2] }
                }
            }
        }
    }

    private func themeButton(_ theme: CustomTheme, selected: Bool) -> some View {
        Button {
            app.change { $0.prefs.theme = theme }
        } label: {
            HStack {
                HStack(spacing: -5) {
                    let colors = ThemeColors(theme: theme, night: theme.scheme == .dark, strong: theme.contrast)
                    ForEach([colors.accent, colors.background, colors.card].indices, id: \.self) { index in
                        Circle().fill(Color(rgb: [colors.accent, colors.background, colors.card][index]))
                            .frame(width: 21, height: 21)
                            .overlay { Circle().strokeBorder(.secondary.opacity(0.2)) }
                    }
                }.accessibilityHidden(true)
                Text(theme.name)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
        }.accessibilityIdentifier("theme.\(theme.name)").accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func duplicate(_ theme: CustomTheme) {
        var copy = theme
        copy.id = UUID()
        copy.name = theme.name + " " + localized("Copy")
        editor = copy
    }

    private func save(_ value: CustomTheme) {
        app.change { book in
            book.prefs.custom.removeAll { $0.id == value.id }
            book.prefs.custom.append(value)
            book.prefs.theme = value
        }
        editor = nil
    }
}

struct ThemeControls: View {
    @Binding var theme: CustomTheme
    var body: some View {
        Picker(localized("Mode"), selection: $theme.appearance) {
            ForEach(Appearance.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
        }
        ColorPicker(localized("Accent"), selection: $theme.accent.paint, supportsOpacity: false)
        Picker(localized("Charts"), selection: $theme.plot) {
            ForEach(PlotStyle.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
        }
        Picker(localized("Glass"), selection: $theme.glass) {
            ForEach(GlassLevel.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
        }
        Toggle(localized("Compact"), isOn: $theme.compact)
        Toggle(localized("Contrast"), isOn: $theme.contrast)
    }
}

struct ThemeEditor: View {
    @State var theme: CustomTheme
    let save: (CustomTheme) -> Void
    @Environment(\.colorScheme) var scheme
    var body: some View {
        NavigationStack {
            Form {
                ThemePreview(theme: theme)
                TextField(localized("Name"), text: $theme.name)
                ThemeControls(theme: $theme)
                let dark = (theme.scheme ?? scheme) == .dark
                Section {
                    ColorPicker(
                        localized("Background"), selection: $theme.background.paint(dark ? 0x1C1921 : 0xF4F1E9),
                        supportsOpacity: false
                    )
                    .disabled(theme.appearance == .oled)
                    ColorPicker(
                        localized("Cards"), selection: $theme.card.paint(dark ? 0x2B2631 : 0xFFFCF7),
                        supportsOpacity: false)
                    Button(localized("Use default")) {
                        theme.background = nil; theme.card = nil
                    }
                } footer: {
                    Text(localized("contrastHint"))
                }.paperRow()
            }
            .notebook(.cosmos).journalTitle(localized("Theme"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save")) { save(theme) }.disabled(theme.name.clean.isEmpty)
                }
            }
        }
    }
}

struct ThemePreview: View {
    let theme: CustomTheme
    @Environment(\.colorScheme) var system
    var body: some View {
        let p = Palette(theme: theme, scheme: theme.scheme ?? system, contrast: theme.contrast, transparent: true)
        VStack(alignment: .leading, spacing: p.gap) {
            HStack {
                Text(theme.name).font(Layout.heading).foregroundStyle(p.ink)
                Spacer()
                Circle().fill(p.accent).frame(width: 24, height: 24).accessibilityHidden(true)
            }
            Label(localized("today"), systemImage: "sun.max.fill")
                .font(.headline).foregroundStyle(p.accent).frame(maxWidth: .infinity, alignment: .leading)
                .padding(p.gap).background(p.card, in: .rect(cornerRadius: 14))
            Text(localized("Preview")).font(.caption).foregroundStyle(p.muted)
        }.padding(16)
            .background { Paper(motif: .cosmos).environment(\.palette, p) }
            .clipShape(.rect(cornerRadius: Layout.radius))
    }
}
