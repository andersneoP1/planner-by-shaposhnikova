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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ProgressBar(value: Double(page + 1) / 4)
                    Image(systemName: ["sun.horizon.fill", "scope", "swatchpalette.fill", "bell.badge.fill"][page])
                        .font(.system(size: 60, weight: .light)).foregroundStyle(p.accent)
                        .symbolRenderingMode(.hierarchical).padding(.top, 24)
                        .contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
                    Text(page == 0 ? Product.name : localized("introTitle.\(page)")).font(.largeTitle.bold()).tracking(
                        -0.7)
                    Text(localized("intro.\(page)")).font(.title3).foregroundStyle(p.muted)
                    switch page {
                    case 0:
                        TextField(localized("Name"), text: $name).textContentType(.givenName)
                            .surface().accessibilityIdentifier("introName")
                    case 1:
                        ForEach(Kind.allCases) { kind in
                            Button {
                                if !goals.insert(kind).inserted { goals.remove(kind) }
                            } label: {
                                HStack {
                                    Label(localized(kind.rawValue), systemImage: kind.symbol)
                                    Spacer()
                                    Image(systemName: goals.contains(kind) ? "checkmark.circle.fill" : "circle")
                                }.frame(minHeight: 44)
                            }.accessibilityAddTraits(goals.contains(kind) ? .isSelected : [])
                        }
                    case 2:
                        ThemePreview(theme: theme)
                        Picker(localized("Theme"), selection: $theme.id) {
                            if !CustomTheme.presets.contains(where: { $0.id == theme.id }) {
                                Text(theme.name).tag(theme.id)
                            }
                            ForEach(CustomTheme.presets) { Text($0.name).tag($0.id) }
                        }.pickerStyle(.menu).onChange(of: theme.id) { _, value in
                            if let preset = CustomTheme.presets.first(where: { $0.id == value }) { theme = preset }
                        }
                        WeekStart(value: $firstDay)
                    default:
                        Text(localized("alertsIntro")).foregroundStyle(p.muted)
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
                        Text(localized("cloudIntro")).foregroundStyle(p.muted)
                        CloudSwitch()
                    }
                }.padding(24)
            }.background(p.background)
                .safeAreaInset(edge: .bottom) {
                    Button {
                        if page == 3 { finish() } else { withAnimation(reduced ? nil : Layout.motion) { page += 1 } }
                    } label: {
                        Text(localized(page == 3 ? "Start" : "Next")).font(.headline).frame(
                            maxWidth: .infinity, minHeight: 38)
                    }.buttonStyle(.borderedProminent).controlSize(.large).padding(20)
                        .disabled(working).accessibilityIdentifier("introNext")
                }
                .toolbar {
                    if page > 0 {
                        ToolbarItem(placement: .topBarLeading) { Button(localized("Back")) { page -= 1 } }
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
