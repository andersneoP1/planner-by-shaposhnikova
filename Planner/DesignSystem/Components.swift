import SwiftUI

private struct Surface: ViewModifier {
    var compact: Bool
    @Environment(\.palette) var p
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Layout.radius, style: .continuous)
        content.padding(.horizontal, p.gap).padding(.vertical, compact ? 10 : p.gap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(p.sheet)
                    .shadow(color: p.ink.opacity(p.soft && !p.dark ? 0.045 : 0), radius: 12, y: 4)
            }
            .overlay { shape.strokeBorder(p.rule, lineWidth: 0.6).allowsHitTesting(false) }
    }
}

extension View {
    func surface(compact: Bool = false) -> some View { modifier(Surface(compact: compact)) }

    func confirmRemoval(_ showing: Binding<Bool>, action: @escaping () -> Void) -> some View {
        confirmationDialog(localized("deletePrompt"), isPresented: showing, titleVisibility: .visible) {
            Button(localized("Delete"), role: .destructive, action: action)
        }
    }
}

/// One finite sequence per foreground visit. The start belongs to Today, so a
/// recycled LazyVStack header can resume at the right frame without replaying.
struct PeonyBloom {
    static let columns = 8
    static let frameCount = columns * columns
    static let atlas = "PeonyBloom"
    private(set) var ticks: [Date] = []

    mutating func start(at date: Date) {
        guard ticks.isEmpty else { return }
        // Allow the onboarding sheet to clear the header before the first petal opens.
        ticks = (0..<Self.frameCount).map { date.addingTimeInterval(0.24 + Double($0) / 30) }
    }

    func frame(at date: Date) -> Int {
        ticks.lastIndex(where: { $0 <= date }) ?? 0
    }
}

private struct OpeningPeony: View {
    let bloom: PeonyBloom
    let motif: Illustration
    let side: CGFloat

    var body: some View {
        TimelineView(.explicit(bloom.ticks)) { context in
            let frame = bloom.frame(at: context.date)
            if frame == PeonyBloom.frameCount - 1 {
                BotanicalArt(motif: motif)
            } else {
                let n = PeonyBloom.columns
                let span = side * CGFloat(n)
                Image(decorative: PeonyBloom.atlas).resizable().interpolation(.high)
                    .frame(width: span, height: span)
                    .offset(x: -side * CGFloat(frame % n), y: -side * CGFloat(frame / n))
                    .frame(width: side, height: side, alignment: .topLeading)
                    .clipped()
            }
        }
        .id(bloom.ticks.first)
        .frame(width: side, height: side)
        .transaction { $0.animation = nil }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct PageHeading: View {
    let title: String
    let motif: Illustration
    var eyebrow: String?
    var signature: String?
    var bloom: PeonyBloom?
    @Environment(\.palette) private var p
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let eyebrow {
                Text(eyebrow.uppercased()).tracking(1.15).font(.caption.weight(.semibold))
                    .foregroundStyle(p.muted)
            }
            Text(title).font(Layout.title).foregroundStyle(p.ink)
                .minimumScaleFactor(0.78).fixedSize(horizontal: false, vertical: true)
            if let signature {
                Text(signature).font(Layout.serif(35, relativeTo: .largeTitle, italic: true))
                    .foregroundStyle(p.accent).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.trailing, type.isAccessibilitySize ? 0 : 96)
        .frame(maxWidth: .infinity, minHeight: eyebrow == nil ? 85 : 106, alignment: .leading)
        .overlay(alignment: .trailing) {
            if !type.isAccessibilitySize {
                Group {
                    if let bloom {
                        OpeningPeony(bloom: bloom, motif: motif, side: 98)
                    } else {
                        BotanicalArt(motif: motif).frame(width: eyebrow == nil ? 89 : 98)
                    }
                }
                .rotationEffect(.degrees(-4)).offset(x: 4)
            }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

struct TintedSymbol: View {
    let symbol: String
    var pigment: Color?
    @Environment(\.palette) private var p
    var body: some View {
        Image(systemName: symbol).font(.system(size: 18, weight: .medium))
            .foregroundStyle(p.accent).frame(width: 38, height: 38)
            .background((pigment ?? p.accent).opacity(p.soft ? 0.14 : 0), in: Circle())
            .accessibilityHidden(true)
    }
}

struct SectionHeader: View {
    let key: String
    var count: Int?
    @Environment(\.palette) private var p
    init(_ key: String, count: Int? = nil) { self.key = key; self.count = count }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(localized(key)).font(Layout.subheading).foregroundStyle(p.ink)
            if let count {
                Text(count, format: .number).font(.subheadline.monospacedDigit()).foregroundStyle(p.muted)
            }
            Rectangle().fill(p.rule).frame(height: 1).accessibilityHidden(true)
        }.accessibilityAddTraits(.isHeader)
    }
}

struct ProgressRing: View {
    var value: Double
    @ScaledMetric var size: CGFloat = 72
    @Environment(\.palette) var p
    var body: some View {
        ZStack {
            Circle().stroke(p.accent.opacity(0.14), lineWidth: size * 0.065)
            Circle().trim(from: 0, to: max(0, min(1, value)))
                .stroke(p.accent.gradient, style: StrokeStyle(lineWidth: size * 0.065, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(Layout.heading).foregroundStyle(p.ink).minimumScaleFactor(0.55).lineLimit(1).padding(5)
        }.frame(width: size, height: size)
            .accessibilityElement(children: .combine).accessibilityLabel(localized("progress"))
            .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}

struct ProgressBar: View {
    let value: Double
    @Environment(\.palette) private var p
    var body: some View {
        let part = min(1, max(0, value))
        Capsule().fill(p.accent.opacity(0.13)).frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule().fill(p.accent.gradient).frame(width: proxy.size.width * CGFloat(part))
                }
            }
            .accessibilityElement().accessibilityLabel(localized("progress"))
            .accessibilityValue(part.formatted(.percent.precision(.fractionLength(0))))
    }
}

struct StatisticCard: View {
    let key: String
    let value: String
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(localized(key)).font(.subheadline).foregroundStyle(p.muted)
            Text(value).font(Layout.value).foregroundStyle(p.ink).contentTransition(.numericText())
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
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
                Text(name).font(.subheadline.weight(.medium))
            }.padding(.horizontal, 14).frame(minHeight: 44)
                .background(selected ? p.accent : p.sheet, in: Capsule())
        }.buttonStyle(.plain).foregroundStyle(selected ? p.onAccent : p.ink)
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
    var illustration: Illustration?
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 12) {
            if let illustration {
                BotanicalArt(motif: illustration).frame(width: 52)
            } else {
                TintedSymbol(symbol: symbol)
            }
            Text(localized(key)).font(.callout).foregroundStyle(p.muted)
        }
        .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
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
    var body: some View {
        VStack(spacing: 14) {
            Text(Product.name).font(Layout.serif(44, relativeTo: .largeTitle, italic: true))
            ProgressView(localized("Loading"))
        }.frame(maxWidth: .infinity, maxHeight: .infinity).notebook()
    }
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
            Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(p.onAccent)
                .frame(width: 50, height: 50)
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
        let actions = HStack(spacing: 6) {
            Button(localized("focus"), systemImage: "timer") { app.sheet = .focus }.frame(minWidth: 44)
            Menu {
                CreateMenu(date: date)
            } label: {
                Label(localized("Add"), systemImage: "square.and.pencil").frame(minWidth: 44)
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
