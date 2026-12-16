import SwiftUI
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
        if id.hasPrefix("pa.s.") { tab = 2 } else if id.hasPrefix("pa.n.") { tab = 1 } else { tab = 0 }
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
    @StateObject private var store = DataStore()
    @StateObject private var sync = SyncService()
    @StateObject private var rest = RestTimer()
    @StateObject private var lock = LockManager()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(sync)
                .environmentObject(rest)
                .environmentObject(lock)
                .preferredColorScheme(.dark)
                .tint(store.accent)
                .onOpenURL { url in
                    // открыли файл .pab из «Файлов», Telegram, почты
                    sync.pendingFile = url
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var sync: SyncService
    @EnvironmentObject var lock: LockManager
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0
    @State private var rescheduleTask: Task<Void, Never>? = nil
    private let poller = Timer.publish(every: 6, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                TodayView(openSync: { tab = 4 })
                    .tabItem { Label("Тренировка", systemImage: "dumbbell.fill") }
                    .tag(0)
                NutritionView()
                    .tabItem { Label("Питание", systemImage: "fork.knife") }
                    .tag(1)
                SupplementsView()
                    .tabItem { Label("Добавки", systemImage: "pills.fill") }
                    .tag(2)
                ProgressTab()
                    .tabItem { Label("Прогресс", systemImage: "chart.bar.fill") }
                    .tag(3)
                SettingsView()
                    .tabItem { Label("Ещё", systemImage: "ellipsis.circle.fill") }
                    .tag(4)
            }
            .overlay(alignment: .bottom) {
                RestBanner()
                    .padding(.bottom, 58)
            }

            if lock.locked {
                LockView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.25), value: lock.locked)
        .onAppear {
            RestTimer.askPermission()
            Task { @MainActor in await sync.poll() }
            Reminders.reschedule(store)
        }
        .onReceive(poller) { _ in
            if phase == .active { Task { @MainActor in await sync.poll() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openTab)) { _ in
            tab = UserDefaults.standard.integer(forKey: "openTab")
        }
        .onChange(of: store.revision) { _, _ in
            // напоминания пересчитываются после изменений (с небольшой задержкой)
            rescheduleTask?.cancel()
            rescheduleTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if !Task.isCancelled { Reminders.reschedule(store) }
            }
        }
        .onChange(of: phase) { _, newPhase in
            switch newPhase {
            case .active:
                lock.willEnterForeground()
                Task { @MainActor in await sync.poll() }
                Reminders.reschedule(store)
            case .background:
                lock.didEnterBackground()
                Reminders.reschedule(store)
            default:
                break
            }
        }
        .alert("Компьютер отправил данные", isPresented: $sync.pushOffered) {
            Button("Загрузить") { Task { @MainActor in await sync.pull(store) } }
            Button("Не сейчас", role: .cancel) { sync.declinePush() }
        } message: {
            Text("Данные на iPhone заменятся данными с компьютера.")
        }
        .alert("Загрузить данные из файла?", isPresented: pendingFileBinding) {
            Button("Загрузить", role: .destructive) {
                if let url = sync.pendingFile { sync.importFile(url, store) }
                sync.pendingFile = nil
                tab = 4
            }
            Button("Отмена", role: .cancel) { sync.pendingFile = nil }
        } message: {
            Text("Данные на iPhone заменятся данными из файла \(sync.pendingFile?.lastPathComponent ?? "").")
        }
    }

    private var pendingFileBinding: Binding<Bool> {
        Binding(get: { sync.pendingFile != nil }, set: { if !$0 { sync.pendingFile = nil } })
    }
}
