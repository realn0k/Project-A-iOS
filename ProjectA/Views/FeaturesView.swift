import SwiftUI
import UIKit
import UserNotifications

// «Ещё → Функции»: что показывать и как приложение себя ведёт. Всё хранится только на этом iPhone.
struct FeaturesView: View {
    @EnvironmentObject var sync: SyncService
    @AppStorage(Pref.tabNutrition) private var tabNutrition = true
    @AppStorage(Pref.tabSupplements) private var tabSupplements = true
    @AppStorage(Pref.body3D) private var body3D = true
    @AppStorage(Pref.bodyRotate) private var bodyRotate = true
    @AppStorage(Pref.targets) private var targets = true
    @AppStorage(Pref.lastResult) private var lastResult = true
    @AppStorage(Pref.notes) private var notes = true
    @AppStorage(Pref.weekStrip) private var weekStrip = true
    @AppStorage(Pref.celebrate) private var celebrate = true
    @AppStorage(Pref.animations) private var animations = true
    @AppStorage(Pref.haptics) private var haptics = true
    @AppStorage(Pref.glow) private var glow = true
    @AppStorage(Pref.motionBlur) private var motionBlur = true
    @AppStorage(Pref.onboarded) private var onboarded = false
    @State private var confirmDefaults = false

    var body: some View {
        Form {
            Section {
                toggle("Питание", "fork.knife", .green, $tabNutrition)
                toggle("Добавки", "pills.fill", .orange, $tabSupplements)
            } header: {
                Text("Вкладки")
            } footer: {
                Text("Выключенная вкладка просто прячется — данные остаются и синхронизируются с компьютером.")
            }

            Section {
                toggle("3D-модель мышц", "figure.arms.open", .red, $body3D)
                if body3D {
                    toggle("Вращение модели", "rotate.3d", .pink, $bodyRotate)
                }
                toggle("Полоса недели", "calendar.day.timeline.left", .blue, $weekStrip)
                toggle("Цели прогрессии", "arrow.up.right.circle.fill", .indigo, $targets)
                toggle("Прошлый результат", "clock.arrow.circlepath", .teal, $lastResult)
                toggle("Заметки дня", "note.text", .yellow, $notes)
                toggle("Праздник после тренировки", "party.popper.fill", .purple, $celebrate)
            } header: {
                Text("Экран тренировки")
            }

            Section {
                toggle("Плавные анимации", "wand.and.rays", .cyan, $animations)
                if animations {
                    toggle("Размытие в движении", "camera.filters", .indigo, $motionBlur)
                }
                toggle("Виброотклик", "iphone.radiowaves.left.and.right", .gray, $haptics)
                toggle("Свечение фона", "light.max", .mint, $glow)
            } header: {
                Text("Ощущения")
            } footer: {
                Text("Размытие в движении: экраны и дни проявляются из размытия, карточки у краёв экрана мягко уходят в размытие. Без анимаций всё переключается мгновенно.")
            }

            Section {
                Picker(selection: $sync.mode) {
                    ForEach(SyncService.modes, id: \.self) { m in
                        Text(SyncService.modeTitle(m)).tag(m)
                    }
                } label: {
                    HStack(spacing: 12) {
                        icon("arrow.triangle.2.circlepath", .teal)
                        Text("Автосинхронизация")
                    }
                }
            } header: {
                Text("Компьютер")
            } footer: {
                Text(SyncModeHelp.text(sync.mode))
            }

            Section {
                Button {
                    Haptic.tap()
                    onboarded = false
                } label: {
                    Label("Показать приветствие ещё раз", systemImage: "sparkles")
                }
                Button("Вернуть всё как было", role: .destructive) { confirmDefaults = true }
            }
        }
        .themedList()
        .navigationTitle("Функции")
        .navigationBarTitleDisplayMode(.inline)
        .animation(Motion.smooth, value: body3D)
        .animation(Motion.smooth, value: animations)
        .confirmationDialog("Включить все функции обратно?", isPresented: $confirmDefaults, titleVisibility: .visible) {
            Button("Вернуть") {
                for k in Pref.all { UserDefaults.standard.removeObject(forKey: k) }
                sync.mode = "live"
                Haptic.done()
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func toggle(_ title: String, _ symbol: String, _ color: Color, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(get: { value.wrappedValue }, set: { v in
            Haptic.tap()
            Motion.run(Motion.smooth) { value.wrappedValue = v }
        })) {
            HStack(spacing: 12) {
                icon(symbol, color)
                Text(title)
            }
        }
    }

    private func icon(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color))
    }
}

enum SyncModeHelp {
    static func text(_ mode: String) -> String {
        switch mode {
        case "live":
            return "Сразу: отметил подход или съел что-то — через пару секунд это уже на компьютере, а изменения с компьютера приходят на iPhone, пока приложение открыто."
        case "open":
            return "При открытии: обмен данными, когда открываешь и сворачиваешь приложение. Меньше трафика и батареи."
        default:
            return "Вручную: данные уходят и приходят только по кнопкам «Загрузить» и «Отправить»."
        }
    }
}

// Полный сброс приложения: как будто его только что установили
enum AppReset {
    @MainActor
    static func run(store: DataStore, sync: SyncService, lock: LockManager, rest: RestTimer) {
        rest.stop()
        lock.disable()
        sync.resetAll()
        store.wipeAll()
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        if UIApplication.shared.supportsAlternateIcons && UIApplication.shared.alternateIconName != nil {
            UIApplication.shared.setAlternateIconName(nil) { _ in }
        }
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        // после стирания настроек: отметить, что старый пользователь уже не «обновился», а начинает заново
        UserDefaults.standard.set(true, forKey: "onboard.checked")
        UserDefaults.standard.set(true, forKey: "onboard.afterReset")
        UserDefaults.standard.set(false, forKey: Pref.onboarded)
        store.load()
        NotificationCenter.default.post(name: .appReset, object: nil)
    }
}

extension Notification.Name {
    static let appReset = Notification.Name("projecta.appReset")
}
