import AudioToolbox
import SwiftUI
import UIKit

/// All animations go through here, so the intensity setting works everywhere. The system switch
/// "Reduce Motion" turns the big movements off as well.
enum Motion {
    static var level: Int { UIAccessibility.isReduceMotionEnabled ? min(1, Prefs.shared.motion) : Prefs.shared.motion }
    static var on: Bool { level > 0 }
    static var full: Bool { level == 2 }

    static var spring: Animation? { pick(.spring(response: 0.42, dampingFraction: 0.78), .easeInOut(duration: 0.2)) }
    static var snappy: Animation? { pick(.spring(response: 0.3, dampingFraction: 0.72), .easeInOut(duration: 0.15)) }
    static var soft: Animation? { pick(.spring(response: 0.6, dampingFraction: 0.86), .easeInOut(duration: 0.25)) }
    static var bouncy: Animation? { pick(.spring(response: 0.42, dampingFraction: 0.55), .easeInOut(duration: 0.2)) }
    static var slow: Animation? { pick(.spring(response: 0.95, dampingFraction: 0.82), .easeOut(duration: 0.35)) }

    private static func pick(_ full: Animation, _ calm: Animation) -> Animation? {
        switch level {
        case 0: return nil
        case 1: return calm
        default: return full
        }
    }

    static func run(_ animation: Animation? = Motion.spring, _ change: () -> Void) {
        if on { withAnimation(animation, change) } else { change() }
    }

    static var pop: AnyTransition { full ? .scale(scale: 0.86).combined(with: .opacity) : .opacity }
    static var up: AnyTransition { full ? .move(edge: .bottom).combined(with: .opacity) : .opacity }
    /// Whole views that replace each other.
    static var swap: AnyTransition { full && Prefs.shared.blur ? AnyTransition(.blurReplace) : .opacity }
    static var down: AnyTransition { full ? .move(edge: .top).combined(with: .opacity) : .opacity }
}

enum Haptic {
    static func tap() { impact(.light) }
    static func firm() { impact(.medium) }
    static func select() { if Prefs.shared.haptics { UISelectionFeedbackGenerator().selectionChanged() } }
    static func success() { notify(.success) }
    static func warning() { notify(.warning) }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        if Prefs.shared.haptics { UIImpactFeedbackGenerator(style: style).impactOccurred() }
    }

    private static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        if Prefs.shared.haptics { UINotificationFeedbackGenerator().notificationOccurred(type) }
    }
}

/// Short sounds inside the app.
enum Sound {
    private static var ids: [String: SystemSoundID] = [:]

    static func play(_ name: String, force: Bool = false) {
        guard force || Prefs.shared.sounds else { return }
        if ids[name] == nil, let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            var id: SystemSoundID = 0
            AudioServicesCreateSystemSoundID(url as CFURL, &id)
            ids[name] = id
        }
        if let id = ids[name] { AudioServicesPlaySystemSound(id) }
    }
}

/// Buttons sink a little under the finger.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && Motion.on ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
}

/// Main action button.
struct MainButton: ButtonStyle {
    var color: Color = .accent
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(filled ? Color.white : color)
            .background(filled ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.15)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed && Motion.on ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

/// Progress ring that fills with a spring and closes with a glow.
struct Ring: View {
    var value: Double
    var color: Color = .accent
    var width: CGFloat = 8
    @State private var shown = 0.0

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.17), lineWidth: width)
            Circle()
                .trim(from: 0, to: min(1, max(0.0001, shown)))
                .stroke(AngularGradient(colors: [color.opacity(0.7), color], center: .center, startAngle: .degrees(0), endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(shown > 0 ? 1 : 0)
                .shadow(color: value >= 1 && Motion.full ? color.opacity(0.55) : .clear, radius: 5)
        }
        .padding(width / 2)
        .onAppear { Motion.run(Motion.slow) { shown = value } }
        .onChange(of: value) { _, new in Motion.run(Motion.slow) { shown = new } }
        .accessibilityHidden(true)
    }
}

/// Horizontal progress line.
struct Bar: View {
    var value: Double
    var color: Color = .accent
    var height: CGFloat = 8
    @State private var shown = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.17))
                Capsule().fill(color.gradient).frame(width: max(shown > 0 ? height : 0, geo.size.width * min(1, max(0, shown))))
            }
        }
        .frame(height: height)
        .onAppear { Motion.run(Motion.slow) { shown = value } }
        .onChange(of: value) { _, new in Motion.run(Motion.slow) { shown = new } }
        .accessibilityHidden(true)
    }
}

/// Number that rolls when it changes.
struct Rolling: View {
    var text: String
    var value: Double

    var body: some View {
        Text(text)
            .monospacedDigit()
            .contentTransition(Motion.on ? .numericText(value: value) : .identity)
            .animation(Motion.spring, value: text)
    }
}

/// Round check mark that draws itself and throws a few sparks.
struct CheckCircle: View {
    var done: Bool
    var fraction: Double = 0
    var color: Color = .accent
    var size: CGFloat = 28
    var skipped = false
    @State private var burst = 0
    @State private var drawn: CGFloat = 0

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(done ? 1 : 0.12))
            Circle().strokeBorder(color.opacity(done ? 0 : 0.55), lineWidth: 2)
            if !done && fraction > 0 {
                Circle().trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(1.5)
            }
            if skipped {
                Image(systemName: "forward.fill").font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(color)
            }
            Tick().trim(from: 0, to: drawn)
                .stroke(.white, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
                .padding(size * 0.28)
        }
        .frame(width: size, height: size)
        .background { if Motion.full { Sparks(trigger: burst, color: color, radius: size) } }
        .scaleEffect(done ? 1 : 0.96)
        .animation(Motion.bouncy, value: done)
        .onAppear { drawn = done ? 1 : 0 }
        .onChange(of: done) { _, new in
            Motion.run(.easeOut(duration: 0.25)) { drawn = new ? 1 : 0 }
            if new { burst += 1 }
        }
    }

    private struct Tick: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.04))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY - r.height * 0.14))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.14))
            return p
        }
    }
}

/// Eight dots that fly out once per trigger.
struct Sparks: View {
    var trigger: Int
    var color: Color
    var radius: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let angle = Double(i) * Double.pi / 4
                let dx = CGFloat(cos(angle)) * radius
                let dy = CGFloat(sin(angle)) * radius
                Circle().fill(color).frame(width: 4, height: 4)
                    .keyframeAnimator(initialValue: Spark(), trigger: trigger) { view, s in
                        view
                            .offset(x: dx * CGFloat(s.distance), y: dy * CGFloat(s.distance))
                            .opacity(s.opacity)
                            .scaleEffect(s.scale)
                    } keyframes: { _ in
                        KeyframeTrack(\.distance) {
                            CubicKeyframe(0.3, duration: 0.01)
                            CubicKeyframe(1.15, duration: 0.4)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(1, duration: 0.02)
                            LinearKeyframe(1, duration: 0.2)
                            LinearKeyframe(0, duration: 0.2)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(1, duration: 0.1)
                            LinearKeyframe(0.3, duration: 0.32)
                        }
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Spark {
        var distance = 0.0
        var opacity = 0.0
        var scale = 1.0
    }
}

/// Falling confetti for finished workouts, perfect days and awards.
@Observable
final class Party {
    static let shared = Party()
    private(set) var started: Date?

    func start(sound: Bool = true) {
        Haptic.success()
        if sound { Sound.play("success") }
        guard Prefs.shared.celebrate, Motion.on else { return }
        let now = Date()
        started = now
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) { [weak self] in
            if self?.started == now { self?.started = nil }
        }
    }
}

struct ConfettiLayer: View {
    private struct Piece {
        var x, delay, speed, sway, spin, size: Double
        var color: Color
        var round: Bool
    }

    private static let pieces: [Piece] = {
        let colors = ["#0A84FF", "#30D158", "#FFD60A", "#FF375F", "#BF5AF2", "#FF9F0A", "#64D2FF"].map { Color(hex: $0) }
        return (0..<110).map { i in
            Piece(x: .random(in: 0...1), delay: .random(in: 0...0.7), speed: .random(in: 0.42...0.95), sway: .random(in: 8...42),
                  spin: .random(in: 2...9), size: .random(in: 6...11), color: colors[i % colors.count], round: i % 4 == 0)
        }
    }()

    var body: some View {
        if let start = Party.shared.started {
            TimelineView(.animation) { time in
                Canvas { ctx, size in
                    let t = time.date.timeIntervalSince(start)
                    for p in ConfettiLayer.pieces {
                        let local = t - p.delay
                        guard local > 0 else { continue }
                        let y = local * p.speed * size.height * 0.62 - 30
                        guard y < size.height + 20 else { continue }
                        let x = p.x * size.width + sin(local * 3 + p.x * 9) * p.sway
                        var c = ctx
                        c.opacity = max(0, min(1, (3.4 - t) / 0.8))
                        c.translateBy(x: x, y: y)
                        c.rotate(by: .radians(local * p.spin))
                        c.scaleBy(x: 1, y: max(0.15, abs(cos(local * p.spin * 0.7))))
                        let rect = CGRect(x: -p.size / 2, y: -p.size / 3, width: p.size, height: p.size * 0.66)
                        c.fill(p.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5), with: .color(p.color))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }
}

/// Appears one after another when a screen opens.
struct Staggered: ViewModifier {
    var index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || !Motion.full ? 1 : 0)
            .offset(y: shown || !Motion.full ? 0 : 18)
            .blur(radius: shown || !Motion.full || !Prefs.shared.blur ? 0 : 5)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.84).delay(Double(min(index, 9)) * 0.045)) { shown = true }
            }
    }
}

extension View {
    func staggered(_ index: Int) -> some View { modifier(Staggered(index: index)) }
}
