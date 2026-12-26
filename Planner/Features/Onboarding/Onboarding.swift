import SwiftUI

struct Onboarding: View {
    @Environment(Planner.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var page = 0
    @State private var name = ""
    @State private var goals: Set<Kind> = []
    @State private var firstDay = 2
    @State private var theme = CustomTheme.presets[2]
    @State private var working = false

    private var motif: PaperTone { [.cosmos, .eucalyptus, .blue, .meadow][page] }
    private var artwork: Illustration { [.welcomeBloom, .interestBranch, .styleBloom, .reminderBloom][page] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    BotanicalArt(motif: artwork)
                        .frame(height: page == 0 ? 182 : 82)
                        .padding(.top, page == 0 ? 18 : 0)
                    Text(page == 0 ? Product.name : localized("introTitle.\(page)"))
                        .font(page == 0 ? Layout.serif(60, relativeTo: .largeTitle, italic: true) : Layout.title)
                        .foregroundStyle(p.ink).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    Text(localized("intro.\(page)")).font(.body).foregroundStyle(p.muted)
                        .multilineTextAlignment(.center).lineSpacing(3).padding(.horizontal, 5)
                    fields
                }.frame(maxWidth: 520).frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button {
                    if page == 3 {
                        finish()
                    } else {
                        withAnimation(reduced || !app.prefs.motion ? nil : Layout.motion) { page += 1 }
                    }
                } label: {
                    Text(localized(page == 3 ? "Start" : "Next")).font(.headline).foregroundStyle(p.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 34)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .frame(maxWidth: 520).padding(.horizontal, 24).padding(.vertical, 12)
                    .disabled(working).accessibilityIdentifier("introNext")
            }
            .notebook(motif)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if page > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(localized("Back"), systemImage: "chevron.left") { page -= 1 }
                    }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            Capsule().fill(p.accent.opacity(i == page ? 1 : 0.23))
                                .frame(width: i == page ? 23 : 6, height: 6)
                        }
                    }.accessibilityElement().accessibilityLabel(localized("progress"))
                        .accessibilityValue("\(page + 1) / 4")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(localized("Skip")) { finish() }.accessibilityIdentifier("skipIntro")
                }
            }
        }
        .onAppear {
            let prefs = app.prefs
            name = prefs.name
            theme = prefs.theme
            firstDay = prefs.firstDay
            goals = prefs.interests
        }
    }

    @ViewBuilder private var fields: some View {
        switch page {
        case 0:
            HStack(spacing: 12) {
                Image(systemName: "person").foregroundStyle(p.accent).accessibilityHidden(true)
                TextField(localized("Name"), text: $name).textContentType(.givenName)
                    .accessibilityIdentifier("introName")
            }.padding(.vertical, 3).surface()
        case 1:
            VStack(spacing: 4) {
                ForEach(Kind.allCases) { kind in
                    Button {
                        if !goals.insert(kind).inserted { goals.remove(kind) }
                    } label: {
                        HStack(spacing: 12) {
                            TintedSymbol(symbol: kind.symbol, pigment: PaperTone.page(for: kind).pigment)
                            Text(localized(kind.rawValue)).foregroundStyle(p.ink)
                            Spacer()
                            Image(systemName: goals.contains(kind) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(goals.contains(kind) ? p.accent : p.muted)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(goals.contains(kind) ? .isSelected : [])
                }
            }.surface()
        case 2:
            ThemePreview(theme: theme)
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent(localized("Theme")) {
                    Picker(localized("Theme"), selection: $theme.id) {
                        if !CustomTheme.presets.contains(where: { $0.id == theme.id }) {
                            Text(theme.name).tag(theme.id)
                        }
                        ForEach(CustomTheme.presets) { Text($0.name).tag($0.id) }
                    }.pickerStyle(.menu).labelsHidden().onChange(of: theme.id) { _, value in
                        if let preset = CustomTheme.presets.first(where: { $0.id == value }) { theme = preset }
                    }
                }
                Divider()
                LabeledContent(localized("Week start")) { WeekStart(value: $firstDay).labelsHidden() }
            }.surface()
        default:
            VStack(alignment: .leading, spacing: 12) {
                Text(localized("alertsIntro")).foregroundStyle(p.ink)
                Button(localized("Enable alerts"), systemImage: "bell") {
                    working = true
                    Task {
                        defer { working = false }
                        do {
                            if try await NotificationService.shared.request() {
                                app.change { $0.prefs.alerts = Set(AlertType.allCases) }
                            } else {
                                app.issue = localized("denied")
                            }
                        } catch { app.issue = localized("alertError") }
                    }
                }.buttonStyle(.bordered).disabled(working || !app.prefs.alerts.isEmpty)
            }.surface()
            if Product.setting("CloudCapable") == "YES" {
                VStack(alignment: .leading) {
                    Text(localized("cloudIntro")).foregroundStyle(p.muted)
                    CloudSwitch()
                }.surface()
            }
        }
    }

    private func finish() {
        app.change {
            $0.prefs.name = name.clean
            $0.prefs.interests = goals
            $0.prefs.firstDay = firstDay
            $0.prefs.theme = theme
            $0.prefs.onboarded = true
        }
        app.onboarding = false
    }
}
