import CryptoKit
import LocalAuthentication
import SwiftUI

/// Four-digit code and Face ID. Keys and hash are the ones version 1 used, so an old code still works.
@Observable
final class Lock {
    static let shared = Lock()

    private(set) var locked = false
    /// Covers the screen in the app switcher.
    var covered = false
    var closed: Bool { locked || covered }
    private(set) var enabled = false
    @ObservationIgnored private var left: Date?
    @ObservationIgnored private var asking = false
    private(set) var wrong = 0
    private(set) var blockedUntil: Date?

    private let d = UserDefaults.standard

    private init() {
        enabled = d.bool(forKey: "pin.on") && d.string(forKey: "pin.hash") != nil
        locked = enabled
    }

    /// Minutes the app may stay in the background before it asks again.
    var after: Int {
        get { access(keyPath: \.after); return d.integer(forKey: "pin.after") }
        set { withMutation(keyPath: \.after) { d.set(newValue, forKey: "pin.after") } }
    }

    var biometrics: Bool {
        get { access(keyPath: \.biometrics); return d.object(forKey: "pin.bio") as? Bool ?? true }
        set { withMutation(keyPath: \.biometrics) { d.set(newValue, forKey: "pin.bio") } }
    }

    static func hash(_ pin: String) -> String {
        SHA256.hash(data: Data(("projecta:" + pin).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func set(_ pin: String) {
        d.set(Lock.hash(pin), forKey: "pin.hash")
        d.set(true, forKey: "pin.on")
        enabled = true
        wrong = 0
    }

    func disable() {
        d.removeObject(forKey: "pin.hash")
        d.set(false, forKey: "pin.on")
        enabled = false
        locked = false
    }

    func check(_ pin: String) -> Bool { d.string(forKey: "pin.hash") == Lock.hash(pin) }

    func enter(_ pin: String) -> Bool {
        if let until = blockedUntil, until > Date() { return false }
        if check(pin) {
            unlock()
            return true
        }
        wrong += 1
        // Guessing gets slower after every fifth mistake.
        if wrong % 5 == 0 { blockedUntil = Date().addingTimeInterval(Double(30 * (wrong / 5))) }
        return false
    }

    private func unlock() {
        wrong = 0
        blockedUntil = nil
        Motion.run(Motion.soft) { locked = false }
        Haptic.success()
    }

    func went(background: Bool) {
        guard enabled else { return }
        if background {
            if left == nil { left = Date() }
        } else if let left {
            self.left = nil
            if Date().timeIntervalSince(left) >= Double(after * 60) { locked = true }
        }
    }

    /// "Face ID", "Touch ID", or nothing when the iPhone has neither or the app may not use it.
    private(set) var bioName = ""
    /// Questions about Face ID go to another program of iOS and can take seconds right after a start,
    /// so they are never asked on the main thread.
    private static let queue = DispatchQueue(label: "projecta.lock", qos: .userInitiated)

    func lookForBiometrics() {
        Lock.queue.async {
            let c = LAContext()
            _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
            let name = c.biometryType == .faceID ? "Face ID" : c.biometryType == .touchID ? "Touch ID" : ""
            DispatchQueue.main.async { if self.bioName != name { self.bioName = name } }
        }
    }

    func askBiometrics() {
        guard locked, biometrics, !asking else { return }
        asking = true
        let reason = L("Вход в Project A", "Open Project A")
        Lock.queue.async {
            let c = LAContext()
            c.localizedFallbackTitle = ""
            guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return self.answered(false) }
            c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { ok, _ in self.answered(ok) }
        }
    }

    private func answered(_ ok: Bool) {
        DispatchQueue.main.async {
            self.asking = false
            // The code may have been typed meanwhile.
            if ok && self.locked { self.unlock() }
        }
    }
}

/// Digits and dots, used for unlocking and for setting the code.
struct PinPad: View {
    var title: String
    var note: String = ""
    var bio = false
    /// Returns false when the code is wrong.
    var done: (String) -> Bool
    @State private var pin = ""
    @State private var shake = 0

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text(title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                Text(note.isEmpty ? " " : note).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 20) {
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(i < pin.count ? Color.accent : .clear).overlay(Circle().strokeBorder(i < pin.count ? Color.accent : Color.secondary, lineWidth: 1.5)).frame(width: 15, height: 15)
                        .scaleEffect(i < pin.count ? 1.12 : 1).animation(Motion.bouncy, value: pin.count)
                }
            }
            .keyframeAnimator(initialValue: 0.0, trigger: shake) { view, x in view.offset(x: x) } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-14, duration: 0.06)
                    CubicKeyframe(12, duration: 0.08)
                    CubicKeyframe(-9, duration: 0.08)
                    CubicKeyframe(6, duration: 0.07)
                    CubicKeyframe(0, duration: 0.07)
                }
            }
            VStack(spacing: 15) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 22) { ForEach(1...3, id: \.self) { col in digit(row * 3 + col) } }
                }
                HStack(spacing: 22) {
                    if bio {
                        Button { Lock.shared.askBiometrics() } label: { Image(systemName: Lock.shared.bioName == "Touch ID" ? "touchid" : "faceid").font(.title).frame(width: 76, height: 76) }.accessibilityLabel(Lock.shared.bioName)
                    } else {
                        Color.clear.frame(width: 76, height: 76)
                    }
                    digit(0)
                    Button {
                        Haptic.tap()
                        if !pin.isEmpty { pin.removeLast() }
                    } label: { Image(systemName: "delete.left").font(.title2).frame(width: 76, height: 76).contentShape(Rectangle()) }
                        .opacity(pin.isEmpty ? 0.3 : 1).accessibilityLabel(L("Стереть", "Delete"))
                }
            }
            .buttonStyle(.press)
        }
        .foregroundStyle(.primary)
    }

    private func digit(_ n: Int) -> some View {
        Button {
            guard pin.count < 4 else { return }
            Haptic.tap()
            pin += "\(n)"
            guard pin.count == 4 else { return }
            let entered = pin
            // The last dot gets time to appear.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if !done(entered) { shake += 1; Haptic.warning() }
                pin = ""
            }
        } label: {
            Text("\(n)").font(.system(size: 31, weight: .medium, design: .rounded)).frame(width: 76, height: 76).background(Color.raised.opacity(0.8), in: Circle())
        }
    }
}

struct LockScreen: View {
    @State private var lock = Lock.shared

    var body: some View {
        ZStack {
            PageBackground()
            TimelineView(.periodic(from: .now, by: 1)) { time in
                let wait = lock.blockedUntil.map { Int($0.timeIntervalSince(time.date).rounded(.up)) } ?? 0
                PinPad(title: L("Введи код-пароль", "Enter the PIN"), note: wait > 0 ? L("Слишком много попыток. Подожди \(wait) с.", "Too many attempts. Wait \(wait) s.") : lock.wrong > 0 ? L("Неверный код", "Wrong PIN") : "",
                       bio: lock.biometrics && !lock.bioName.isEmpty) { lock.enter($0) }
                    .disabled(wait > 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            lock.lookForBiometrics()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { lock.askBiometrics() }
        }
    }
}

/// The lock lives in its own window, so that it covers open sheets too.
@MainActor
final class LockWindow {
    static let shared = LockWindow()
    private var window: UIWindow?

    func show(_ on: Bool) {
        if on {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            if window == nil {
                guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
                let w = UIWindow(windowScene: scene)
                w.windowLevel = .alert + 1
                w.rootViewController = UIHostingController(rootView: LockCover())
                window = w
            }
            window?.alpha = 1
            window?.isHidden = false
        } else if let w = window {
            UIView.animate(withDuration: Motion.on ? 0.25 : 0) { w.alpha = 0 } completion: { _ in
                if !Lock.shared.closed { w.isHidden = true; self.window = nil }
            }
        }
    }
}

private struct LockCover: View {
    @State private var lock = Lock.shared
    @State private var theme = Theme.shared

    var body: some View {
        ZStack {
            PageBackground()
            if lock.locked { LockScreen() } else { Image(systemName: "lock.fill").font(.system(size: 40)).foregroundStyle(.secondary) }
        }
        .tint(.accent)
        .fontDesign(Prefs.shared.fontDesign)
        .preferredColorScheme(theme.scheme)
    }
}

/// Sets, changes or removes the code.
struct PinSetup: View {
    var remove = false
    @Environment(\.dismiss) private var dismiss
    @State private var step = Lock.shared.enabled ? 0 : 1
    @State private var first = ""
    @State private var note = ""

    var body: some View {
        VStack {
            PinPad(title: step == 0 ? L("Введи текущий код", "Enter the current PIN") : step == 1 ? L("Придумай код", "Choose a PIN") : L("Повтори код", "Repeat the PIN"), note: note) { pin in
                switch step {
                case 0:
                    guard Lock.shared.check(pin) else { note = L("Неверный код", "Wrong PIN"); return false }
                    note = ""
                    if remove { Lock.shared.disable(); Haptic.success(); dismiss() } else { Motion.run { step = 1 } }
                    return true
                case 1:
                    first = pin
                    note = ""
                    Motion.run { step = 2 }
                    return true
                default:
                    guard pin == first else {
                        note = L("Коды не совпали, начни сначала", "The PINs differ, start again")
                        Motion.run { step = 1 }
                        return false
                    }
                    Lock.shared.set(pin)
                    Haptic.success()
                    dismiss()
                    return true
                }
            }
            .id(step)
            .transition(Motion.pop)
            Button(L("Отмена", "Cancel")) { dismiss() }.padding(.top, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheetStyle()
    }
}
