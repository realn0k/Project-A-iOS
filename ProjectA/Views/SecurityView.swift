import SwiftUI
import CryptoKit
import LocalAuthentication

// Код-пароль при входе (4 цифры, как на компьютере) и Face ID. Хранится только на этом iPhone.
@MainActor
final class LockManager: ObservableObject {
    @Published var locked = false
    @Published private(set) var revision = 0
    private var backgroundAt: Date? = nil

    init() {
        locked = enabled
    }

    var enabled: Bool { UserDefaults.standard.bool(forKey: "pin.on") && !hash.isEmpty }
    private var hash: String { UserDefaults.standard.string(forKey: "pin.hash") ?? "" }

    var useBiometrics: Bool {
        get { UserDefaults.standard.object(forKey: "pin.bio") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "pin.bio")
            revision += 1
        }
    }

    // через сколько минут в фоне блокировать (0 — сразу)
    var lockAfter: Int {
        get { UserDefaults.standard.integer(forKey: "pin.after") }
        set {
            UserDefaults.standard.set(newValue, forKey: "pin.after")
            revision += 1
        }
    }

    static func hashOf(_ pin: String) -> String {
        SHA256.hash(data: Data(("projecta:" + pin).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func check(_ pin: String) -> Bool { LockManager.hashOf(pin) == hash }

    func setPin(_ pin: String) {
        UserDefaults.standard.set(LockManager.hashOf(pin), forKey: "pin.hash")
        UserDefaults.standard.set(true, forKey: "pin.on")
        revision += 1
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: "pin.on")
        UserDefaults.standard.removeObject(forKey: "pin.hash")
        locked = false
        revision += 1
    }

    func didEnterBackground() {
        backgroundAt = Date()
        if enabled && lockAfter == 0 { locked = true }
    }

    func willEnterForeground() {
        guard enabled, let t = backgroundAt else { return }
        if Date().timeIntervalSince(t) >= Double(lockAfter * 60) { locked = true }
        backgroundAt = nil
    }

    var biometryName: String {
        if UserDefaults.standard.bool(forKey:"lcMode") { return "" }
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return ""
        }
    }

    func unlockWithBiometrics() {
        guard !UserDefaults.standard.bool(forKey:"lcMode"), enabled, useBiometrics, locked else { return }
        let ctx = LAContext()
        ctx.localizedCancelTitle = tr("Ввести код", "Enter passcode")
        var error: NSError? = nil
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: tr("Открыть Project A", "Open Project A")) { ok, _ in
            if ok {
                Task { @MainActor in
                    self.locked = false
                }
            }
        }
    }
}

// Экран блокировки
struct LockView: View {
    @EnvironmentObject var lock: LockManager
    @State private var code = ""
    @State private var shake: CGFloat = 0
    @State private var wrong = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 26) {
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Project A").font(.system(size: 28, weight: .bold))
                Text(wrong ? tr("Неверный код", "Wrong code") : tr("Введи код-пароль", "Enter password code"))
                    .font(.subheadline)
                    .foregroundStyle(wrong ? Color.badRed : Color.secondary)
                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i < code.count ? Color.primary : Color.clear)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.5), lineWidth: 1.5))
                            .frame(width: 15, height: 15)
                    }
                }
                .offset(x: shake)
                Spacer()
                PinPad(onDigit: press, onDelete: { if !code.isEmpty { code.removeLast() } },
                       bioIcon: lock.useBiometrics && !lock.biometryName.isEmpty ? (lock.biometryName == "Face ID" ? "faceid" : "touchid") : nil,
                       onBio: { lock.unlockWithBiometrics() })
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 30)
        }
        .onAppear { lock.unlockWithBiometrics() }
    }

    private func press(_ d: String) {
        guard code.count < 4 else { return }
        wrong = false
        code += d
        Haptic.tap()
        if code.count == 4 {
            if lock.check(code) {
                Haptic.done()
                withAnimation(.easeOut(duration: 0.25)) { lock.locked = false }
                code = ""
            } else {
                Haptic.error()
                wrong = true
                withAnimation(.spring(response: 0.12, dampingFraction: 0.2)) { shake = 14 }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { shake = 0 }
                    code = ""
                }
            }
        }
    }
}

struct PinPad: View {
    let onDigit: (String) -> Void
    let onDelete: () -> Void
    var bioIcon: String? = nil
    var onBio: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 26) {
                    ForEach(1...3, id: \.self) { col in
                        key(String(row * 3 + col))
                    }
                }
            }
            HStack(spacing: 26) {
                if let icon = bioIcon {
                    Button(action: onBio) {
                        Image(systemName: icon).font(.system(size: 28)).frame(width: 76, height: 76)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 76, height: 76)
                }
                key("0")
                Button(action: onDelete) {
                    Image(systemName: "delete.left").font(.system(size: 24)).frame(width: 76, height: 76)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func key(_ d: String) -> some View {
        Button {
            onDigit(d)
        } label: {
            Text(d)
                .font(.system(size: 32, weight: .regular, design: .rounded))
                .frame(width: 76, height: 76)
                .background(Circle().fill(Color.cardHigh))
        }
        .buttonStyle(.plain)
    }
}

// Установка, смена и выключение кода
struct PinSetupView: View {
    enum Mode { case create, change, disable }

    @EnvironmentObject var lock: LockManager
    @Environment(\.dismiss) private var dismiss
    let mode: Mode
    @State private var stage = 0          // 0 — текущий, 1 — новый, 2 — повтор
    @State private var code = ""
    @State private var first = ""
    @State private var message = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Text(title).font(.title2.bold())
                Text(message.isEmpty ? tr("4 цифры", "4 digits") : message)
                    .font(.subheadline)
                    .foregroundStyle(message.isEmpty ? Color.secondary : Color.badRed)
                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i < code.count ? Color.primary : Color.clear)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.5), lineWidth: 1.5))
                            .frame(width: 15, height: 15)
                    }
                }
                Spacer()
                PinPad(onDigit: press, onDelete: { if !code.isEmpty { code.removeLast() } })
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .background(AppBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Отмена", "Cancel")) { dismiss() }
                }
            }
            .onAppear { stage = mode == .create ? 1 : 0 }
        }
    }

    private var title: String {
        switch stage {
        case 0: return tr("Текущий код", "Current code")
        case 1: return tr("Новый код", "New code")
        default: return tr("Повтори новый код", "Repeat the new code")
        }
    }

    private func press(_ d: String) {
        guard code.count < 4 else { return }
        code += d
        Haptic.tap()
        guard code.count == 4 else { return }
        let entered = code
        code = ""
        switch stage {
        case 0:
            if lock.check(entered) {
                message = ""
                if mode == .disable {
                    lock.disable()
                    Haptic.done()
                    dismiss()
                } else {
                    stage = 1
                }
            } else {
                Haptic.error()
                message = tr("Текущий код неверный", "Current code is incorrect")
            }
        case 1:
            first = entered
            message = ""
            stage = 2
        default:
            if entered == first {
                lock.setPin(entered)
                Haptic.done()
                dismiss()
            } else {
                Haptic.error()
                message = tr("Коды не совпадают", "Codes don't match")
                stage = 1
            }
        }
    }
}

struct SecuritySettingsView: View {
    @EnvironmentObject var lock: LockManager
    @State private var setup: PinSetupView.Mode? = nil

    var body: some View {
        Form {
            Section {
                Toggle(tr("Код-пароль", "Passcode"), isOn: Binding(get: { lock.enabled }, set: { on in
                    setup = on ? .create : .disable
                }))
                if lock.enabled {
                    Button(tr("Сменить код-пароль", "Change password code")) { setup = .change }
                }
            } footer: {
                Text(tr("4 цифры при входе, как на компьютере. Код хранится только на этом iPhone.", "Four digits at the entrance as on a computer. The code is stored only on this iPhone."))
            }
            if lock.enabled {
                Section {
                    if !lock.biometryName.isEmpty {
                        Toggle(lock.biometryName, isOn: Binding(get: { lock.useBiometrics }, set: { lock.useBiometrics = $0 }))
                    }
                    Picker(tr("Блокировать", "Lock"), selection: Binding(get: { lock.lockAfter }, set: { lock.lockAfter = $0 })) {
                        Text(tr("Сразу", "Immediately")).tag(0)
                        Text(tr("Через 1 мин", "In 1 minute")).tag(1)
                        Text(tr("Через 5 мин", "In 5 minutes")).tag(5)
                        Text(tr("Через 15 мин", "15 minutes later")).tag(15)
                    }
                } footer: {
                    Text(tr("Сколько приложение может быть свёрнуто, прежде чем снова спросит код.", "How many applications can be folded before the code asks again."))
                }
            }
        }
        .themedList()
        .navigationTitle(tr("Код-пароль", "Passcode"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: setupBinding) { box in
            PinSetupView(mode: box.mode)
                .environmentObject(lock)
        }
    }

    private struct ModeBox: Identifiable {
        let mode: PinSetupView.Mode
        var id: Int {
            switch mode {
            case .create: return 0
            case .change: return 1
            case .disable: return 2
            }
        }
    }

    private var setupBinding: Binding<ModeBox?> {
        Binding(get: { setup.map { ModeBox(mode: $0) } }, set: { setup = $0?.mode })
    }
}
