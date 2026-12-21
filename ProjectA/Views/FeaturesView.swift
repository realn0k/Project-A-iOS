import SwiftUI
import UIKit
import UserNotifications

// «Ещё → Функции»: что показывать и как приложение себя ведёт. Всё хранится только на этом iPhone.
struct FeaturesView: View {
    @EnvironmentObject var sync: SyncService
    @AppStorage(Pref.tabNutrition) private var tabNutrition = true
    @AppStorage(Pref.tabSupplements) private var tabSupplements = true
    @AppStorage(Pref.muscleSummary) private var muscleSummary = true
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
                toggle(tr("Питание", "Nutrition"), "fork.knife", .green, $tabNutrition)
                toggle(tr("Добавки", "Supplements"), "pills.fill", .orange, $tabSupplements)
            } header: {
                Text(tr("Вкладки", "Tabs"))
            } footer: {
                Text(tr("Выключенная вкладка просто прячется — данные остаются и синхронизируются с компьютером.", "The tab is just hidden, data stay and synchronize with the computer."))
            }

            Section {
                toggle(tr("Сводка по мышцам", "Muscle summary"), "chart.bar.xaxis", .mint, $muscleSummary)
                toggle(tr("Полоса недели", "Week strip"), "calendar.day.timeline.left", .blue, $weekStrip)
                toggle(tr("Цели прогрессии", "Progression targets"), "arrow.up.right.circle.fill", .indigo, $targets)
                toggle(tr("Прошлый результат", "Past result"), "clock.arrow.circlepath", .teal, $lastResult)
                toggle(tr("Заметки дня", "Day Notes"), "note.text", .yellow, $notes)
                toggle(tr("Праздник после тренировки", "Celebrate completed workouts"), "party.popper.fill", .purple, $celebrate)
            } header: {
                Text(tr("Экран тренировки", "Training screen"))
            }

            Section {
                toggle(tr("Плавные анимации", "Floating animations"), "wand.and.rays", .cyan, $animations)
                if animations {
                    toggle(tr("Размытие в движении", "Movement blur"), "camera.filters", .indigo, $motionBlur)
                }
                toggle(tr("Виброотклик", "Haptics"), "iphone.radiowaves.left.and.right", .gray, $haptics)
                toggle(tr("Свечение фона", "Background Light"), "light.max", .mint, $glow)
            } header: {
                Text(tr("Ощущения", "Feelings"))
            } footer: {
                Text(tr("Размытие в движении: экраны и дни проявляются из размытия, карточки у краёв экрана мягко уходят в размытие. Без анимаций всё переключается мгновенно.", "The blur in motion: the screens and days appear from the blur, the cards in the stridents are gently washed out. Without the animations, everything is switched instantly."))
            }

            Section {
                Picker(selection: $sync.mode) {
                    ForEach(SyncService.modes, id: \.self) { m in
                        Text(SyncService.modeTitle(m)).tag(m)
                    }
                } label: {
                    HStack(spacing: 12) {
                        icon("arrow.triangle.2.circlepath", .teal)
                        Text(tr("Автосинхронизация", "Autosynchronization"))
                    }
                }
            } header: {
                Text(tr("Компьютер", "Computer"))
            } footer: {
                Text(SyncModeHelp.text(sync.mode))
            }

            Section {
                Button {
                    Haptic.tap()
                    onboarded = false
                } label: {
                    Label(tr("Показать приветствие ещё раз", "Show Greetings Again"), systemImage: "sparkles")
                }
                Button(tr("Вернуть всё как было", "Get it back as it was."), role: .destructive) { confirmDefaults = true }
            }
        }
        .themedList()
        .navigationTitle(tr("Функции", "Features"))
        .navigationBarTitleDisplayMode(.inline)
        .animation(Motion.smooth, value: muscleSummary)
        .animation(Motion.smooth, value: animations)
        .confirmationDialog(tr("Включить все функции обратно?", "You want to turn all functions back on?"), isPresented: $confirmDefaults, titleVisibility: .visible) {
            Button(tr("Вернуть", "Return")) {
                for k in Pref.all { UserDefaults.standard.removeObject(forKey: k) }
                sync.mode = "live"
                Haptic.done()
            }
            Button(tr("Отмена", "Cancel"), role: .cancel) {}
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
            return tr("Сразу: отметил подход или съел что-то — через пару секунд это уже на компьютере, а изменения с компьютера приходят на iPhone, пока приложение открыто.", "And then you notice the set or you eat something -- a couple of seconds later, it's on the computer, and the changes from the computer come on the iPhone while the application is open.")
        case "open":
            return tr("При открытии: обмен данными, когда открываешь и сворачиваешь приложение. Меньше трафика и батареи.", "Open: data exchange when you open and close the app, less traffic and batteries.")
        default:
            return tr("Вручную: данные уходят и приходят только по кнопкам «Загрузить» и «Отправить».", "Handwritten: Data go away and come only from the \"Send\" and \"Send\" buttons.")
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
        let ours: (String) -> Bool = { $0.hasPrefix("pa.") || $0.hasPrefix("projecta.") }
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers:pending.map { $0.identifier }.filter(ours))
        }
        center.getDeliveredNotifications { delivered in
            center.removeDeliveredNotifications(withIdentifiers:delivered.map { $0.request.identifier }.filter(ours))
        }
        if !UserDefaults.standard.bool(forKey:"lcMode") && UIApplication.shared.supportsAlternateIcons && UIApplication.shared.alternateIconName != nil {
            UIApplication.shared.setAlternateIconName(nil) { _ in }
        }
        if let id = Bundle.main.bundleIdentifier, id.lowercased().contains("projecta") {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        for key in ["mind.end","mind.duration","shareJournal","startTab","quietHours","privateTasks","english","pin.bio","openTab"] { UserDefaults.standard.removeObject(forKey:key) }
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
