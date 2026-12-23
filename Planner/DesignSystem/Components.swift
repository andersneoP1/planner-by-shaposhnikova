import SwiftUI

private struct Surface: ViewModifier {
    @Environment(\.palette) var p
    func body(content: Content) -> some View {
        content.padding(p.gap).frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card, in: RoundedRectangle(cornerRadius: Layout.radius, style: .continuous))
    }
}

extension View {
    func surface() -> some View { modifier(Surface()) }

    func confirmRemoval(_ showing: Binding<Bool>, action: @escaping () -> Void) -> some View {
        confirmationDialog(localized("deletePrompt"), isPresented: showing, titleVisibility: .visible) {
            Button(localized("Delete"), role: .destructive, action: action)
        }
    }
}

struct SectionHeader: View {
    let key: String
    var count: Int?
    init(_ key: String, count: Int? = nil) { self.key = key; self.count = count }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(localized(key)).font(.headline)
            if let count {
                Text(count, format: .number).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }.accessibilityAddTraits(.isHeader)
    }
}

struct ProgressRing: View {
    var value: Double
    @ScaledMetric var size: CGFloat = 72
    @Environment(\.palette) var p
    var body: some View {
        ZStack {
            Circle().stroke(p.accent.opacity(0.13), lineWidth: size * 0.09)
            Circle().trim(from: 0, to: max(0, min(1, value)))
                .stroke(p.accent, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.headline.monospacedDigit()).minimumScaleFactor(0.55).lineLimit(1).padding(5)
        }.frame(width: size, height: size)
            .accessibilityElement(children: .combine).accessibilityLabel(localized("progress"))
            .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}

struct ProgressBar: View {
    let value: Double
    var body: some View { ProgressView(value: min(1, max(0, value))).accessibilityLabel(localized("progress")) }
}

struct StatisticCard: View {
    let key: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(Layout.value).monospacedDigit().contentTransition(.numericText())
            Text(localized(key)).font(.subheadline).foregroundStyle(.secondary)
        }.surface().accessibilityElement(children: .combine)
    }
}

struct FilterChip: View {
    let name: String
    let selected: Bool
    let tap: () -> Void
    @Environment(\.palette) var p
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 5) {
                if selected { Image(systemName: "checkmark") }
                Text(name).font(.subheadline.weight(.medium))
            }.padding(.horizontal, 14).frame(minHeight: 44)
                .background(selected ? p.accent.opacity(0.14) : p.card, in: Capsule())
        }.foregroundStyle(selected ? p.accent : p.ink)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SearchField: View {
    @Binding var query: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(localized("Search"), text: $query).submitLabel(.search)
            if !query.isEmpty {
                Button(localized("Clear"), systemImage: "xmark.circle.fill") { query = "" }.labelStyle(.iconOnly)
            }
        }.frame(minHeight: 44)
    }
}

struct EmptyStateView: View {
    var key: String
    var symbol = "sun.horizon"
    var body: some View {
        Label(localized(key), systemImage: symbol).font(.callout).foregroundStyle(.secondary)
            .padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ErrorStateView: View {
    let retry: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label(localized("readError"), systemImage: "externaldrive.badge.exclamationmark")
        } actions: {
            Button(localized("Retry"), action: retry)
        }
    }
}
struct LoadingStateView: View {
    var body: some View { ProgressView(localized("Loading")) }
}

struct QuickAddButton: View {
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    var kind = Kind.task
    var date: Date?
    var body: some View {
        let add = Button {
            app.create(kind, date: date)
        } label: {
            Image(systemName: "plus").font(.title2.weight(.semibold)).frame(width: 50, height: 50)
        }.accessibilityLabel(localized("Add") + " · " + localized(kind.rawValue)).accessibilityIdentifier("quickAdd")
        Group {
            if p.glass == .off {
                add.buttonStyle(.borderedProminent).buttonBorderShape(.circle)
            } else {
                add.buttonStyle(.glassProminent).buttonBorderShape(.circle)
            }
        }.contextMenu { CreateMenu(date: date) }
    }
}

struct CreateMenu: View {
    @Environment(Planner.self) var app
    var date: Date?
    var body: some View {
        ForEach(Kind.allCases) { kind in
            Button(localized(kind.rawValue), systemImage: kind.symbol) { app.create(kind, date: date) }
                .accessibilityIdentifier("new.\(kind.rawValue)")
        }
    }
}

struct GlassToolbar: View {
    @Environment(Planner.self) var app
    @Environment(\.palette) var p
    var date: Date?
    var body: some View {
        let actions = HStack(spacing: 4) {
            Button(localized("focus"), systemImage: "timer") { app.sheet = .focus }
            Menu {
                CreateMenu(date: date)
            } label: {
                Label(localized("Add"), systemImage: "square.and.pencil")
            }
        }.labelStyle(.iconOnly).buttonStyle(.borderless).controlSize(.large).padding(.horizontal, 8).frame(
            minHeight: 50)
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 12) {
                if p.glass == .off {
                    actions.background(p.card, in: Capsule())
                } else {
                    actions.glassEffect(p.glass == .regular ? .regular : .clear, in: .capsule)
                }
                QuickAddButton(date: date)
            }
        }
    }
}
