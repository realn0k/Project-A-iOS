import SwiftUI
import UIKit
import UserNotifications

// уведомления показываются и когда приложение открыто
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let tab: Int
        if id.hasPrefix("pa.day.") || id == "projecta.mind" { tab = 5 } else if id.hasPrefix("pa.s.") { tab = 2 } else if id.hasPrefix("pa.n.") { tab = 1 } else { tab = 0 }
        UserDefaults.standard.set(tab, forKey: "openTab")
        NotificationCenter.default.post(name: .openTab, object: nil)
        completionHandler()
    }
}

extension Notification.Name {
    static let openTab = Notification.Name("projecta.openTab")
}

@main
struct ProjectAApp: App {
    @AppStorage("english") private var english = false
    @StateObject private var store = DataStore()
    @StateObject private var sync = SyncService()
    @StateObject private var rest = RestTimer()
    @StateObject private var lock = LockManager()

    init() {
        #if LIVECONTAINER
        UserDefaults.standard.register(defaults:["lcMode":true])
        #endif
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.locale,Locale(identifier:english ? "en_US":"ru_RU"))
                .id(english)
                .environmentObject(store)
                .environmentObject(sync)
                .environmentObject(rest)
                .environmentObject(lock)
                .preferredColorScheme(.dark)
                .tint(store.accent)
                .onOpenURL { url in
                    // открыли файл .pab из «Файлов», Telegram, почты
                    if url.scheme == "projectaday",url.host == "today" {
                        UserDefaults.standard.set(5,forKey:"openTab")
                        NotificationCenter.default.post(name:.openTab,object:nil)
                    } else if url.isFileURL && url.pathExtension.lowercased() == "pab" { sync.pendingFile = url }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @EnvironmentObject var lock: LockManager
    @EnvironmentObject var rest: RestTimer
    @Environment(\.scenePhase) private var phase
    @State private var tab = UserDefaults.standard.integer(forKey:"startTab")
    @State private var showProgress = false
    @AppStorage("mind.end") private var meditationEnd = 0.0
    @State private var rescheduleTask: Task<Void, Never>? = nil
    @State private var autoTask: Task<Void, Never>? = nil
    @AppStorage(Pref.tabNutrition) private var showNutrition = true
    @AppStorage(Pref.tabSupplements) private var showSupplements = true
    @AppStorage(Pref.onboarded) private var onboarded = false
    @State private var awardBanner: String? = nil
    private let poller = Timer.publish(every: 6, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                TodayView(openSync: { tab = 4 })
                    .tabItem { Label(tr("Тренировка", "Workout"), systemImage: "dumbbell.fill") }
                    .tag(0)
                if showNutrition {
                    NutritionView()
                        .tabItem { Label(tr("Питание", "Nutrition"), systemImage: "fork.knife") }
                        .tag(1)
                }
                if showSupplements {
                    SupplementsView()
                        .tabItem { Label(tr("Добавки", "Supplements"), systemImage: "pills.fill") }
                        .tag(2)
                }
                DailyView()
                    .badge(store.book.urgentCount(Days.today))
                    .tabItem { Label(tr("Задачи","Tasks"),systemImage:"checklist") }
                    .tag(5)
                SettingsView()
                    .tabItem { Label(tr("Ещё", "More"), systemImage: "ellipsis.circle.fill") }
                    .tag(4)
            }
            .sheet(isPresented:$showProgress) { ProgressTab() }
            .overlay(alignment: .bottom) {
                RestBanner()
                    .padding(.bottom, 58)
            }

            if let text = awardBanner {
                VStack {
                    HStack(spacing: 12) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFD60A))
                            .symbolEffect(.bounce, value: awardBanner)
                        Text(text)
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
                    .padding(.horizontal, 16)
                    .onTapGesture {
                        withAnimation(Motion.spring) { awardBanner = nil }
                        showProgress = true
                    }
                    Spacer()
                }
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .blurFade))
                .zIndex(5)
            }

            if lock.locked {
                LockView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.25), value: lock.locked)
        .animation(Motion.spring, value: awardBanner)
        .fullScreenCover(isPresented: onboardingBinding) {
            OnboardingView()
                .environmentObject(store)
                .environmentObject(sync)
                .environmentObject(rest)
                .environmentObject(lock)
                .preferredColorScheme(.dark)
                .tint(store.accent)
        }
        .onAppear {
            checkOnboarding()
            switchTab(tab)
            if UserDefaults.standard.object(forKey:"openTab") != nil {
                switchTab(UserDefaults.standard.integer(forKey:"openTab"))
                UserDefaults.standard.removeObject(forKey:"openTab")
            }
            store.publishDay()
            checkAwards()
            RestTimer.askPermission()
            Task { @MainActor in
                if sync.autoOn { await sync.autoSync(store) } else { await sync.poll() }
            }
            Reminders.reschedule(store)
        }
        .alert(tr("Ошибка записи","Save failed"),isPresented:Binding(get:{ store.writeFailure != nil },set:{ if !$0 { store.writeFailure = nil } })) {
            Button("OK") { store.writeFailure = nil }
        } message: { Text(store.writeFailure ?? "") }
        .task(id:meditationEnd) {
            guard meditationEnd > 0 else { return }
            while !Task.isCancelled && Date().timeIntervalSince1970 < meditationEnd {
                try? await Task.sleep(nanoseconds:500_000_000)
            }
            if !Task.isCancelled { store.saveSessionIfDue() }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) { _ in
            store.publishDay()
            Reminders.reschedule(store)
        }
        .onReceive(poller) { _ in
            guard phase == .active else { return }
            Task { @MainActor in
                if sync.mode == "live" && sync.autoOn {
                    await sync.autoSync(store)
                } else {
                    await sync.poll()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openTab)) { _ in
            switchTab(UserDefaults.standard.integer(forKey: "openTab"))
            UserDefaults.standard.removeObject(forKey:"openTab")
        }
        .onReceive(NotificationCenter.default.publisher(for: .appReset)) { _ in
            tab = 0
            Reminders.reschedule(store)
        }
        .onChange(of: store.visits.count) { _, _ in checkAwards() }
        .onChange(of: store.revision) { _, _ in
            store.publishDay()
            // напоминания пересчитываются после изменений (с небольшой задержкой)
            rescheduleTask?.cancel()
            rescheduleTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if !Task.isCancelled { Reminders.reschedule(store) }
            }
            // режим «Сразу»: изменения уходят на компьютер через полторы секунды тишины
            if sync.mode == "live" && sync.autoOn && !store.changedFiles.isEmpty {
                autoTask?.cancel()
                autoTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if !Task.isCancelled { await sync.autoSync(store) }
                }
            }
        }
        .onChange(of: showNutrition) { _, on in
            if !on && tab == 1 { tab = 0 }
        }
        .onChange(of: showSupplements) { _, on in
            if !on && tab == 2 { tab = 0 }
        }
        .onChange(of: phase) { _, newPhase in
            switch newPhase {
            case .active:
                lock.willEnterForeground()
                store.saveSessionIfDue()
                store.publishDay()
                checkAwards()
                Task { @MainActor in
                    if sync.autoOn { await sync.autoSync(store) } else { await sync.poll() }
                }
                Reminders.reschedule(store)
            case .background:
                lock.didEnterBackground()
                Reminders.reschedule(store)
                if sync.autoOn && !store.changedFiles.isEmpty {
                    // успеть отправить изменения, пока iPhone сворачивает приложение
                    let bg = UIApplication.shared.beginBackgroundTask(withName: "pa.sync", expirationHandler: nil)
                    Task { @MainActor in
                        await sync.autoSync(store, pushOnly: true)
                        if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) }
                    }
                }
            default:
                break
            }
        }
        .alert(tr("Компьютер отправил данные", "Data received from computer"), isPresented: $sync.pushOffered) {
            Button(tr("Загрузить", "Download")) { Task { @MainActor in await sync.pull(store) } }
            Button(tr("Не сейчас", "Not now"), role: .cancel) { sync.declinePush() }
        } message: {
            Text(tr("Данные на iPhone заменятся данными с компьютера.", "Data on this iPhone will be replaced with data from the computer."))
        }
        .alert(tr("Загрузить данные из файла?", "Load data from file?"), isPresented: pendingFileBinding) {
            Button(tr("Загрузить", "Download"), role: .destructive) {
                if let url = sync.pendingFile { sync.importFile(url, store) }
                sync.pendingFile = nil
                tab = 4
            }
            Button(tr("Отмена", "Cancel"), role: .cancel) { sync.pendingFile = nil }
        } message: {
            Text(tr("Данные на iPhone заменятся данными из файла ","Replace iPhone data with the contents of ") + (sync.pendingFile?.lastPathComponent ?? "") + ".")
        }
    }

    private var pendingFileBinding: Binding<Bool> {
        Binding(get: { sync.pendingFile != nil }, set: { if !$0 { sync.pendingFile = nil } })
    }

    // приветствие — только при первом запуске; кто обновился с прошлой версии, его не увидит
    private var onboardingBinding: Binding<Bool> {
        Binding(get: {
            if onboarded || lock.locked { return false }
            let fresh = !store.everSynced && store.programsAreDefault && store.visits.isEmpty
            return fresh || UserDefaults.standard.bool(forKey: "onboard.checked")
        }, set: { if !$0 { onboarded = true } })
    }

    private func checkOnboarding() {
        let d = UserDefaults.standard
        if d.bool(forKey: "onboard.checked") { return }
        d.set(true, forKey: "onboard.checked")
        if store.everSynced || !store.programsAreDefault || !store.visits.isEmpty {
            onboarded = true
        }
    }

    // новые награды — короткий баннер сверху
    private func checkAwards() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard onboarded, !lock.locked else { return }
            let fresh = Awards.takeNew(store)
            guard !fresh.isEmpty else { return }
            Haptic.success()
            awardBanner = fresh.count == 1 ? tr("Новая награда: «\(fresh[0].title)»","New award: “\(fresh[0].title)”") : tr("Новые награды: \(fresh.count) — смотри «Прогресс → Награды»","\(fresh.count) new awards · see Progress → Awards")
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            awardBanner = nil
        }
    }

    private func switchTab(_ t: Int) {
        if t == 1 && !showNutrition { tab = 0; return }
        if t == 2 && !showSupplements { tab = 0; return }
        tab = t
    }
}
