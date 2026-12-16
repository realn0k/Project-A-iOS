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
    static let accentNames = ["Синий", "Индиго", "Фиолетовый", "Розовый", "Красный", "Оранжевый", "Зелёный", "Бирюзовый"]
    static let accentHex: [UInt32] = [0x0A84FF, 0x5E5CE6, 0xBF5AF2, 0xFF375F, 0xFF453A, 0xFF9F0A, 0x30D158, 0x32ADE6]

    static let bgKeys = ["dark", "black", "graphite", "midnight"]
    static let bgNames = ["Тёмный", "Чёрный", "Графит", "Полночь"]
    // фон, карточка, карточка выше
    static let bgHex: [[UInt32]] = [
        [0x000000, 0x1C1C1E, 0x2C2C2E],
        [0x000000, 0x111113, 0x222225],
        [0x1D1D21, 0x303035, 0x3E3E44],
        [0x080C17, 0x1B2337, 0x29344F]
    ]

    static var accentIndex = 0
    static var bgIndex = 0

    static var accent: Color { Color(hex: accentHex[accentIndex]) }
    static var background: Color { Color(hex: bgHex[bgIndex][0]) }
    static var card: Color { Color(hex: bgHex[bgIndex][1]) }
    static var cardHigh: Color { Color(hex: bgHex[bgIndex][2]) }

    static func apply(accent: String, background: String) {
        accentIndex = accentKeys.firstIndex(of: accent) ?? 0
        bgIndex = bgKeys.firstIndex(of: background) ?? 0
    }
}

extension View {
    // списки и формы в цветах выбранного фона
    func themedList() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Color.appBackground.ignoresSafeArea())
    }
}

// карточка в стиле iOS
struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.card))
    }
}

extension View {
    func card(_ padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }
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
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func done() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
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
                        Text(rest.finished ? "Отдых окончен" : "Отдых")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(rest.finished ? "Вперёд!" : timeText)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    if rest.running {
                        Button("+15 с") {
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
