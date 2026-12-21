import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    // «#0A84FF» → цвет
    init(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 8 { s = String(s.suffix(6)) }
        self.init(hex: UInt32(s, radix: 16) ?? 0x0A84FF)
    }

    static var appBackground: Color { Palette.background }
    static var card: Color { Palette.card }
    static var cardHigh: Color { Palette.cardHigh }
    static let hairline = Color.white.opacity(0.08)
    static let okGreen = Color(hex: 0x30D158)
    static let warnOrange = Color(hex: 0xFF9F0A)
    static let badRed = Color(hex: 0xFF453A)
}

// Оформление — те же акценты и фоны, что на компьютере (Theme.cs)
enum Palette {
    static let accentKeys = ["blue", "indigo", "purple", "pink", "red", "orange", "green", "teal"]
    static var accentNames: [String] { [tr("Синий", "Blue"), tr("Индиго", "Indigo"), tr("Фиолетовый", "Purple"), tr("Розовый", "Pink"), tr("Красный", "Red"), tr("Оранжевый", "Orange"), tr("Зелёный", "Green"), tr("Бирюзовый", "Teal")] }
    static let accentHex: [UInt32] = [0x0A84FF, 0x5E5CE6, 0xBF5AF2, 0xFF375F, 0xFF453A, 0xFF9F0A, 0x30D158, 0x32ADE6]

    static let bgKeys = ["dark", "black", "graphite", "midnight"]
    static var bgNames: [String] { [tr("Тёмный", "Dark"), tr("Чёрный", "Black"), tr("Графит", "Graphite"), tr("Полночь", "Midnight")] }
    // верх окна, низ окна, карточка, карточка выше — как на компьютере
    static let bgHex: [[UInt32]] = [
        [0x17171A, 0x0B0B0C, 0x1C1C1E, 0x2C2C2E],
        [0x080808, 0x000000, 0x131315, 0x242427],
        [0x2A2A2F, 0x1D1D21, 0x303035, 0x3E3E44],
        [0x151C2E, 0x080C17, 0x1B2337, 0x29344F]
    ]

    static var accentIndex = 0
    static var bgIndex = 0

    static var accent: Color { Color(hex: accentHex[accentIndex]) }
    static var top: Color { Color(hex: bgHex[bgIndex][0]) }
    static var background: Color { Color(hex: bgHex[bgIndex][1]) }
    static var card: Color { Color(hex: bgHex[bgIndex][2]) }
    static var cardHigh: Color { Color(hex: bgHex[bgIndex][3]) }

    static func apply(accent: String, background: String) {
        accentIndex = accentKeys.firstIndex(of: accent) ?? 0
        bgIndex = bgKeys.firstIndex(of: background) ?? 0
    }
}

// Переключатели функций этого iPhone (Ещё → Функции)
enum Pref {
    static let tabNutrition = "ui.tab.nutrition"
    static let tabSupplements = "ui.tab.supps"
    static let muscleSummary = "ui.muscleSummary"
    static let targets = "ui.targets"
    static let lastResult = "ui.last"
    static let notes = "ui.notes"
    static let animations = "ui.anim"
    static let haptics = "ui.haptics"
    static let glow = "ui.glow"
    static let weekStrip = "ui.week"
    static let celebrate = "ui.celebrate"
    static let motionBlur = "ui.blur"
    static let onboarded = "onboarded"

    static let all = [tabNutrition, tabSupplements, muscleSummary, targets, lastResult, notes,
                      animations, haptics, glow, weekStrip, celebrate, motionBlur]

    static func bool(_ key: String, _ def: Bool = true) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? def
    }
}

// Плавность: все анимации приложения идут через Motion — их можно выключить в настройках
enum Motion {
    static var on: Bool { Pref.bool(Pref.animations) && !UIAccessibility.isReduceMotionEnabled }
    static var spring: Animation? { on ? .spring(response: 0.42, dampingFraction: 0.82) : nil }
    static var bouncy: Animation? { on ? .spring(response: 0.36, dampingFraction: 0.62) : nil }
    static var smooth: Animation? { on ? .easeInOut(duration: 0.3) : nil }
    static var slow: Animation? { on ? .spring(response: 0.7, dampingFraction: 0.86) : nil }

    static var blur: Bool { on && Pref.bool(Pref.motionBlur) }

    static func run(_ animation: Animation?, _ body: () -> Void) {
        withAnimation(animation) { body() }
    }
}

// Размытие в движении: появление из размытия и уход в размытие
struct BlurFadeModifier: ViewModifier {
    let radius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition {
        guard Motion.blur else { return .opacity }
        return .modifier(active: BlurFadeModifier(radius: 14, opacity: 0), identity: BlurFadeModifier(radius: 0, opacity: 1))
    }

    static func blurSlide(_ edge: Edge) -> AnyTransition {
        .move(edge: edge).combined(with: .blurFade)
    }

    static func blurSlide(insert: Edge, remove: Edge) -> AnyTransition {
        .asymmetric(insertion: .move(edge: insert).combined(with: .blurFade),
                    removal: .move(edge: remove).combined(with: .blurFade))
    }

    static var blurScale: AnyTransition {
        .scale(scale: 0.94).combined(with: .blurFade)
    }
}

// карточки в прокрутке: только у самого края экрана чуть уменьшаются и бледнеют.
// Без размытия — размытие больших карточек на каждом кадре и давало рывки.
struct ScrollDepthModifier: ViewModifier {
    @AppStorage(Pref.animations) private var anim = true

    @ViewBuilder
    func body(content: Content) -> some View {
        if anim {
            content.scrollTransition(.animated(.easeOut(duration: 0.25)).threshold(.visible(0.25))) { c, phase in
                c.scaleEffect(phase.isIdentity ? 1 : 0.97)
                    .opacity(phase.isIdentity ? 1 : 0.7)
            }
        } else {
            content
        }
    }
}

extension View {
    func scrollDepth() -> some View { modifier(ScrollDepthModifier()) }
}

// фон как на компьютере: мягкий градиент сверху вниз и свечение цвета акцента
struct AppBackground: View {
    @AppStorage(Pref.glow) private var glow = true

    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.top, Palette.background], startPoint: .top, endPoint: .bottom)
            if glow {
                RadialGradient(colors: [Palette.accent.opacity(0.22), Palette.accent.opacity(0)],
                               center: UnitPoint(x: 0.5, y: -0.08), startRadius: 0, endRadius: 420)
                    .blendMode(.plusLighter)
            }
        }
        .ignoresSafeArea()
    }
}

// карточка в стиле iOS с тонкой рамкой, как на компьютере
struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.card)
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
            )
            .scrollDepth()
    }
}

// появление снизу с лёгким пружинным движением
struct AppearModifier: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || !Motion.blur ? 0 : 5)
            .offset(y: shown ? 0 : 18)
            .scaleEffect(shown ? 1 : 0.985, anchor: .top)
            .onAppear {
                if shown { return }
                if Motion.on {
                    withAnimation(.spring(response: 0.55, dampingFraction: 0.86).delay(delay)) { shown = true }
                } else {
                    shown = true
                }
            }
    }
}

// кнопка-карточка: чуть сжимается при нажатии
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && Motion.on ? scale : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.on ? .spring(response: 0.25, dampingFraction: 0.7) : nil, value: configuration.isPressed)
    }
}

extension View {
    func card(_ padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }

    func appear(_ delay: Double = 0) -> some View { modifier(AppearModifier(delay: delay)) }

    // списки и формы в цветах выбранного фона
    func themedList() -> some View {
        self.scrollContentBackground(.hidden)
            .background(AppBackground())
    }
}

struct Caption: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }
}

@MainActor
enum Haptic {
    private static var on: Bool { Pref.bool(Pref.haptics) }
    static func tap() { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func soft() { if on { UIImpactFeedbackGenerator(style: .soft).impactOccurred() } }
    static func done() { if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    static func success() { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func error() { if on { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
}

// круг-галочка «сделал»
struct CheckCircle: View {
    let number: Int
    let done: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(done ? Color.okGreen : Color.cardHigh)
                Circle()
                    .strokeBorder(done ? Color.clear : Color.white.opacity(0.18), lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text("\(number)")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                }
            }
            .frame(width: 40, height: 40)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: done)
    }
}

// плашка таймера отдыха над панелью вкладок
struct RestBanner: View {
    @EnvironmentObject var rest: RestTimer
    @State private var now = Date()
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if rest.running || rest.finished {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: fraction)
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.25), value: fraction)
                        Image(systemName: rest.finished ? "checkmark" : "timer")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(rest.finished ? Color.okGreen : Color.secondary)
                    }
                    .frame(width: 40, height: 40)

                    VStack(alignment: .leading, spacing: 0) {
                        Text(rest.finished ? tr("Отдых окончен", "Rest is over.") : tr("Отдых", "Rest"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(rest.finished ? tr("Вперёд!", "Come on!") : timeText)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    if rest.running {
                        Button(tr("+15 с", "+15 s")) {
                            Haptic.tap()
                            rest.add(15)
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.cardHigh))
                        .buttonStyle(.plain)
                    }
                    Button {
                        Haptic.tap()
                        rest.stop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.cardHigh))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(rest.finished ? Color.okGreen.opacity(0.22) : Color.cardHigh.opacity(0.96))
                        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
                )
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.hairline))
                .padding(.horizontal, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: rest.running || rest.finished)
        .onReceive(ticker) { t in
            now = t
            rest.tick(t)
        }
    }

    private var fraction: CGFloat {
        if rest.finished { return 1 }
        guard rest.total > 0 else { return 0 }
        return CGFloat(rest.remaining(now) / rest.total)
    }

    private var ringColor: Color {
        if rest.finished { return .okGreen }
        return rest.remaining(now) <= 10 ? .warnOrange : .accentColor
    }

    private var timeText: String {
        let s = Int(rest.remaining(now).rounded(.up))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
