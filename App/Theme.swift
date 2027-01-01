import SwiftUI

extension Color {
    init(hex: String) {
        let c = TaskPalette.rgb(hex) ?? (10, 132, 255)
        self.init(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)
    }

    // Read from the current theme, so views using them redraw when it changes.
    static var accent: Color { Theme.shared.accent }
    static var page: Color { Theme.shared.page }
    static var card: Color { Theme.shared.card }
    static var raised: Color { Theme.shared.raised }
    static var line: Color { Theme.shared.line }

    static let good = Color(hex: "#30D158")
    static let warn = Color(hex: "#FF9F0A")
    static let bad = Color(hex: "#FF453A")
}

/// Lets `.foregroundStyle(.accent)` and `.fill(.card)` work the way `.red` does.
extension ShapeStyle where Self == Color {
    static var accent: Color { Theme.shared.accent }
    static var page: Color { Theme.shared.page }
    static var card: Color { Theme.shared.card }
    static var raised: Color { Theme.shared.raised }
    static var line: Color { Theme.shared.line }
    static var good: Color { Color(hex: "#30D158") }
    static var warn: Color { Color(hex: "#FF9F0A") }
    static var bad: Color { Color(hex: "#FF453A") }
}

struct AccentChoice: Identifiable {
    var id: String
    var ru: String
    var en: String
    var hex: String
    /// The computer has the same colour.
    var shared: Bool
    var title: String { L(ru, en) }

    static let all: [AccentChoice] = [
        .init(id: "blue", ru: "Синий", en: "Blue", hex: "#0A84FF", shared: true),
        .init(id: "indigo", ru: "Индиго", en: "Indigo", hex: "#5E5CE6", shared: true),
        .init(id: "purple", ru: "Фиолетовый", en: "Purple", hex: "#BF5AF2", shared: true),
        .init(id: "pink", ru: "Розовый", en: "Pink", hex: "#FF375F", shared: true),
        .init(id: "red", ru: "Красный", en: "Red", hex: "#FF453A", shared: true),
        .init(id: "orange", ru: "Оранжевый", en: "Orange", hex: "#FF9F0A", shared: true),
        .init(id: "green", ru: "Зелёный", en: "Green", hex: "#30D158", shared: true),
        .init(id: "teal", ru: "Бирюзовый", en: "Teal", hex: "#32ADE6", shared: true),
        .init(id: "mint", ru: "Мятный", en: "Mint", hex: "#66D4CF", shared: false),
        .init(id: "gold", ru: "Золотой", en: "Gold", hex: "#E5B73B", shared: false),
        .init(id: "coral", ru: "Коралловый", en: "Coral", hex: "#FF7A66", shared: false),
        .init(id: "lime", ru: "Лайм", en: "Lime", hex: "#A3D635", shared: false),
        .init(id: "lavender", ru: "Лаванда", en: "Lavender", hex: "#A78BFA", shared: false),
        .init(id: "silver", ru: "Серебро", en: "Silver", hex: "#A1A7B3", shared: false),
    ]
}

struct BackgroundChoice: Identifiable {
    var id: String
    var ru: String
    var en: String
    var page: String
    var card: String
    var raised: String
    var light = false
    var shared: Bool
    var title: String { L(ru, en) }

    static let all: [BackgroundChoice] = [
        .init(id: "dark", ru: "Тёмный", en: "Dark", page: "#0B0B0C", card: "#1C1C1E", raised: "#2C2C2E", shared: true),
        .init(id: "black", ru: "Чёрный", en: "Black", page: "#000000", card: "#131315", raised: "#242427", shared: true),
        .init(id: "graphite", ru: "Графит", en: "Graphite", page: "#1D1D21", card: "#303035", raised: "#3E3E44", shared: true),
        .init(id: "midnight", ru: "Полночь", en: "Midnight", page: "#080C17", card: "#1B2337", raised: "#29344F", shared: true),
        .init(id: "forest", ru: "Лес", en: "Forest", page: "#0B1410", card: "#14211A", raised: "#1F3027", shared: false),
        .init(id: "plum", ru: "Слива", en: "Plum", page: "#140D1A", card: "#21162B", raised: "#30213D", shared: false),
        .init(id: "coffee", ru: "Кофе", en: "Coffee", page: "#15100C", card: "#231B15", raised: "#33291F", shared: false),
        .init(id: "light", ru: "Светлый", en: "Light", page: "#F2F3F7", card: "#FFFFFF", raised: "#E9EBF1", light: true, shared: false),
        .init(id: "sand", ru: "Песок", en: "Sand", page: "#F6F1E7", card: "#FFFCF5", raised: "#ECE4D4", light: true, shared: false),
        .init(id: "auto", ru: "Как в системе", en: "System", page: "#0B0B0C", card: "#1C1C1E", raised: "#2C2C2E", shared: false),
    ]

    static func find(_ id: String) -> BackgroundChoice { all.first { $0.id == id } ?? all[0] }
}

/// The colours in force. Accent and background come from the profile shared with the computer,
/// unless the user picked one that exists only here.
@Observable
final class Theme {
    static let shared = Theme()

    private(set) var accent = Color(hex: "#0A84FF")
    private(set) var accentHex = "#0A84FF"
    private(set) var page = Color(hex: "#0B0B0C")
    private(set) var card = Color(hex: "#1C1C1E")
    private(set) var raised = Color(hex: "#2C2C2E")
    private(set) var line = Color.white.opacity(0.07)
    private(set) var light = false
    private(set) var followsSystem = false
    private(set) var accentId = "blue"
    private(set) var backgroundId = "dark"

    private var systemDark = true

    var scheme: ColorScheme? { followsSystem ? nil : (light ? .light : .dark) }

    func apply(profile: [String: String], prefs: Prefs = .shared) {
        accentId = prefs.ownAccent.isEmpty ? profile["themeAccent"] ?? "blue" : prefs.ownAccent
        backgroundId = prefs.ownBackground.isEmpty ? profile["themeBg"] ?? "dark" : prefs.ownBackground
        let a = AccentChoice.all.first { $0.id == accentId } ?? AccentChoice.all[0]
        accentHex = a.hex
        accent = Color(hex: a.hex)
        followsSystem = backgroundId == "auto"
        paint()
    }

    func system(dark: Bool) {
        guard systemDark != dark else { return }
        systemDark = dark
        if followsSystem { paint() }
    }

    private func paint() {
        let b = followsSystem ? BackgroundChoice.find(systemDark ? "dark" : "light") : BackgroundChoice.find(backgroundId)
        light = b.light
        page = Color(hex: b.page)
        card = Color(hex: b.card)
        raised = Color(hex: b.raised)
        line = (b.light ? Color.black : Color.white).opacity(b.light ? 0.06 : 0.07)
    }
}

/// Page colour with a soft glow of the accent at the top.
struct PageBackground: View {
    var tint: Color?

    var body: some View {
        let glow = tint ?? .accent
        ZStack {
            Color.page
            if Prefs.shared.glow {
                RadialGradient(colors: [glow.opacity(Theme.shared.light ? 0.16 : 0.22), .clear], center: UnitPoint(x: 0.15, y: -0.05), startRadius: 0, endRadius: 420)
                RadialGradient(colors: [glow.opacity(Theme.shared.light ? 0.07 : 0.10), .clear], center: UnitPoint(x: 1.05, y: 0.25), startRadius: 0, endRadius: 340)
            }
        }
        .ignoresSafeArea()
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var fill: Color?
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(Prefs.shared.corners), style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill ?? .card, in: shape)
            .overlay(shape.strokeBorder(Color.line, lineWidth: 1))
    }
}

private struct TabShownKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// False in a visited tab that waits behind the open one.
    var tabShown: Bool {
        get { self[TabShownKey.self] }
        set { self[TabShownKey.self] = newValue }
    }
}

/// VoiceOver must not read the tabs behind. From outside a navigation stack it cannot be told so.
private struct SilentWhenBehind: ViewModifier {
    @Environment(\.tabShown) private var shown
    func body(content: Content) -> some View { content.accessibilityHidden(!shown) }
}

extension View {
    /// Standard page: background, tint and scrolling edge effects.
    func page(_ title: String, tint: Color? = nil, inline: Bool = false) -> some View {
        self
            .background(PageBackground(tint: tint))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(inline ? .inline : .automatic)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .modifier(SilentWhenBehind())
    }

    /// Sheet look used everywhere.
    func sheetStyle(_ detents: Set<PresentationDetent> = [.large]) -> some View {
        self
            .overlay(alignment: .bottom) { SnackView().padding(.bottom, 14) }
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(30)
            .presentationBackground { Color.page.ignoresSafeArea() }
            .tint(.accent)
            .fontDesign(Prefs.shared.fontDesign)
            .preferredColorScheme(Theme.shared.scheme)
    }

    /// A card shrinks and blurs a little while its last piece leaves the screen. Counted in points:
    /// a tall card stays readable as long as a good part of it is seen.
    @ViewBuilder
    func softEdges() -> some View {
        if Prefs.shared.blur && Prefs.shared.motion == 2 {
            visualEffect { view, geo in
                let gone = geo.hiddenShare
                return view.opacity(1 - gone * 0.45).scaleEffect(1 - gone * 0.035).blur(radius: gone * 3)
            }
        } else {
            self
        }
    }

    func rowBackground() -> some View { listRowBackground(Color.card) }
}

extension GeometryProxy {
    /// 0 while enough of the view is inside its scroll view, 1 when nothing is left.
    var hiddenShare: Double {
        guard let shown = bounds(of: .scrollView(axis: .vertical)), size.height > 0 else { return 0 }
        let seen = min(size.height, shown.maxY) - max(0, shown.minY)
        return 1 - min(1, max(0, seen / min(110, size.height)))
    }
}
