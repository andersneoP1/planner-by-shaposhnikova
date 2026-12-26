import SwiftUI
@preconcurrency import UserNotifications

struct SettingsView: View {
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    @State private var reset = false
    var body: some View {
        NavigationStack {
            Form {
                PageHeading(title: localized("profile"), motif: .profileBloom).titleRow()
                Section {
                    HStack(spacing: 12) {
                        TintedSymbol(symbol: "person")
                        TextField(localized("Name"), text: app.pref(\.name))
                            .font(Layout.heading).accessibilityIdentifier("profileName")
                    }
                    Picker(localized("Language"), selection: app.pref(\.language)) {
                        ForEach(Language.allCases, id: \.self) { Text(localized($0.rawValue)).tag($0) }
                    }
                }.paperRow()
                Section {
                    NavigationLink {
                        ThemesView()
                    } label: {
                        Label(localized("Appearance"), systemImage: "paintpalette")
                    }
                    .accessibilityIdentifier("themes")
                    NavigationLink {
                        HomeSettings()
                    } label: {
                        Label(localized("Home screen"), systemImage: "rectangle.grid.1x2")
                    }
                    NavigationLink {
                        NotificationSettings()
                    } label: {
                        Label(localized("Reminders"), systemImage: "bell")
                    }
                    NavigationLink {
                        CalendarSettings()
                    } label: {
                        Label(localized("calendar"), systemImage: "calendar")
                    }
                    .accessibilityIdentifier("calendarSettings")
                    NavigationLink {
                        Form { FocusSettingsFields() }.notebook(.eucalyptus).journalTitle(localized("focus"))
                    } label: {
                        Label(localized("focus"), systemImage: "timer")
                    }
                }.paperRow()
                Section(localized("Accessibility")) {
                    Toggle(localized("Haptics"), isOn: app.pref(\.haptics)).accessibilityIdentifier("haptics")
                    Toggle(localized("Motion"), isOn: app.pref(\.motion))
                    Toggle(localized("Contrast"), isOn: app.pref(\.theme.contrast))
                    Text(localized("accessHint")).font(.footnote).foregroundStyle(p.muted)
                }.paperRow()
                Section {
                    NavigationLink {
                        SecurityView()
                    } label: {
                        Label(localized("Security"), systemImage: "lock")
                    }
                    NavigationLink {
                        DataView()
                    } label: {
                        Label(localized("Data"), systemImage: "externaldrive")
                    }
                    CloudSwitch()
                }.paperRow()
                Section {
                    Button(localized("Introduction")) { app.onboarding = true }
                    NavigationLink(localized("Privacy")) {
                        ScrollView { Text(localized("policyText")).padding(Layout.gutter) }
                            .notebook(.blue).journalTitle(localized("Privacy"))
                    }
                    LabeledContent(Product.name, value: Product.setting("CFBundleShortVersionString"))
                    Button(localized("Reset settings"), role: .destructive) { reset = true }
                }.paperRow()
            }
            .notebook(.cosmos)
            .journalTitle(localized("profile"), brand: true)
            .confirmationDialog(localized("resetPrompt"), isPresented: $reset, titleVisibility: .visible) {
                Button(localized("Reset settings"), role: .destructive) {
                    app.change { book in
                        var fresh = UserPreferences()
                        fresh.onboarded = true
                        fresh.protectJournal = book.prefs.protectJournal
                        fresh.protectNotes = book.prefs.protectNotes
                        fresh.custom = book.prefs.custom
                        book.prefs = fresh
                    }
                }
            }
        }
    }
}

struct SecurityView: View {
    @Environment(Planner.self) var app
    var body: some View {
        Form {
            Section(localized("Security")) {
                protection("journal", \.protectJournal)
                protection("note", \.protectNotes)
                if app.unlocked {
                    Button(localized("Lock"), systemImage: "lock") { app.unlocked = false }
                }
                Text(localized("lockHint")).font(.footnote)
            }.paperRow()
            if Product.group != nil {
                Section(localized("Widgets")) {
                    Toggle(localized("Widget titles"), isOn: app.pref(\.widgetTitles))
                    Text(localized("widgetPrivacy")).font(.footnote)
                }.paperRow()
            }
        }.notebook(.blue).journalTitle(localized("Security"))
    }

    private func protection(_ key: String, _ path: WritableKeyPath<UserPreferences, Bool>) -> some View {
        Toggle(
            localized(key),
            isOn: Binding(
                get: { app.prefs[keyPath: path] },
                set: { enabled in
                    Task {
                        if await app.authenticate() {
                            app.change { book in
                                book.prefs[keyPath: path] = enabled
                                book.prefs.recent = []
                            }
                            app.unlocked = false
                        }
                    }
                }))
    }
}

struct HomeSettings: View {
    @Environment(Planner.self) var app
    var body: some View {
        List {
            ForEach(app.prefs.order, id: \.self) { section in
                Toggle(
                    localized(section.rawValue),
                    isOn: Binding(
                        get: { !app.prefs.hidden.contains(section) },
                        set: { visible in
                            app.change { book in
                                if visible {
                                    book.prefs.hidden.remove(section)
                                } else {
                                    book.prefs.hidden.insert(section)
                                }
                            }
                        }))
            }.onMove { from, to in app.change { $0.prefs.order.move(fromOffsets: from, toOffset: to) } }.paperRow()
        }
        .environment(\.editMode, .constant(.active))
        .notebook().journalTitle(localized("Home screen"))
    }
}

struct CloudSwitch: View {
    @Environment(Planner.self) var app
    var body: some View {
        if Product.setting("CloudCapable") == "YES" {
            Toggle(
                "iCloud", isOn: Binding(get: { app.cloudPending }, set: { value in Task { await app.setCloud(value) } })
            )
            Text(localized(app.cloudPending != app.usesCloud ? "restartHint" : "cloudHint")).font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Label(localized("cloudSetup"), systemImage: "icloud.slash").font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct WeekStart: View {
    @Binding var value: Int
    @Environment(Planner.self) var app
    var body: some View {
        Picker(localized("Week start"), selection: $value) {
            ForEach(1...7, id: \.self) { day in Text(app.calendar.weekdaySymbols[day - 1].capitalized).tag(day) }
        }
    }
}

struct CalendarSettings: View {
    @Environment(Planner.self) var app
    var body: some View {
        Form {
            WeekStart(value: app.pref(\.firstDay)).paperRow()
            Toggle(localized("24 hour"), isOn: app.pref(\.hours24)).accessibilityIdentifier("clockFormat").paperRow()
            Toggle(localized("Numeric dates"), isOn: app.pref(\.numericDates)).paperRow()
            Section(localized("Apple Calendar")) {
                Toggle(
                    localized("Show events"),
                    isOn: Binding(
                        get: { app.prefs.appleCalendar },
                        set: { enabled in
                            if !enabled { app.change { $0.prefs.appleCalendar = false }; return }
                            Task {
                                do {
                                    if try await app.events.authorize() { app.change { $0.prefs.appleCalendar = true } }
                                } catch { app.issue = localized("calendarError") }
                            }
                        }))
                if app.events.denied { PermissionHelp() }
                Text(localized("calendarHint")).font(.footnote).foregroundStyle(.secondary)
                ForEach(app.events.calendars, id: \.calendarIdentifier) { value in
                    let id = value.calendarIdentifier
                    Toggle(
                        value.title,
                        isOn: Binding(
                            get: { !app.prefs.hiddenCalendars.contains(id) },
                            set: { show in
                                app.change { book in
                                    if show {
                                        book.prefs.hiddenCalendars.remove(id)
                                    } else {
                                        book.prefs.hiddenCalendars.insert(id)
                                    }
                                }
                            }))
                }
            }.paperRow()
        }.notebook(.blue).journalTitle(localized("Calendars"))
    }
}

struct PermissionHelp: View {
    var body: some View {
        Text(localized("denied")).font(.footnote)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            Link(localized("System settings"), destination: url)
        }
    }
}

struct NotificationSettings: View {
    @Environment(Planner.self) var app
    @Environment(\.scenePhase) var phase
    @State private var denied = false
    var body: some View {
        Form {
            if denied { PermissionHelp() }
            Section {
                ForEach(AlertType.allCases, id: \.self) { type in
                    Toggle(
                        localized(type.rawValue),
                        isOn: Binding(
                            get: { app.prefs.alerts.contains(type) },
                            set: { enabled in
                                Task {
                                    if enabled {
                                        do {
                                            guard try await NotificationService.shared.request() else {
                                                denied = true; return
                                            }
                                            app.change { book in book.prefs.alerts.insert(type) }
                                        } catch { app.issue = localized("alertError") }
                                    } else {
                                        app.change { book in book.prefs.alerts.remove(type) }
                                    }
                                }
                            }))
                }
            } footer: {
                Text(localized("notificationLimit"))
            }.paperRow()
            if app.prefs.alerts.contains(.morning) { timePicker("morning", app.pref(\.morning)) }
            if app.prefs.alerts.contains(.evening) { timePicker("evening", app.pref(\.evening)) }
        }
        .notebook(.meadow).journalTitle(localized("Reminders"))
        .task(id: phase) {
            if phase == .active {
                denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
            }
        }
    }

    private func timePicker(_ key: String, _ minutes: Binding<Int>) -> some View {
        let c = app.calendar
        return DatePicker(
            localized(key),
            selection: Binding(
                get: {
                    c.date(
                        bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0,
                        of: app.now) ?? app.now
                }, set: { minutes.wrappedValue = c.component(.hour, from: $0) * 60 + c.component(.minute, from: $0) }),
            displayedComponents: .hourAndMinute)
    }
}
