import BackgroundTasks
import SwiftUI
import WidgetKit
import UserNotifications

@main
struct ProjectAApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup { RootView() }
            .backgroundTask(.appRefresh(Launch.refreshId)) { await Launch.background() }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Launch.start()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { Launch.shortcut = item.type }
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let url = options.urlContexts.first?.url { Launch.open(url) }
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        if let url = contexts.first?.url { Launch.open(url) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        Launch.run(shortcutItem.type)
        completionHandler(true)
    }
}

/// What happens at start, on return, at midnight and in the background.
@MainActor
enum Launch {
    static let refreshId = "com.alikhan.projecta.refresh"
    static var shortcut: String?
    private static var link: URL?
    private static var lastLink: (url: URL, at: Date)?
    private static var ready = false
    /// Version 1 was updated: its owner sees what is new.
    private static var news = false
    /// After a reset nothing may be saved or planned again from memory.
    private static var wiped = false

    static func start() {
        Safety.begin()
        #if DEBUG
        Demo.start()
        #endif
        let prefs = Prefs.shared
        if prefs.version != AppInfo.version {
            // Reminders of version 1 have other ids and would come twice.
            let center = UNUserNotificationCenter.current()
            center.getPendingNotificationRequests { list in center.removePendingNotificationRequests(withIdentifiers: list.map(\.identifier).filter { !$0.hasPrefix("p|") }) }
            // Someone who used version 1 needs no welcome.
            if !Store.shared.visits.isEmpty || !Store.shared.book.series.isEmpty || !Store.shared.weights.isEmpty {
                prefs.welcomed = true
                news = prefs.version.isEmpty
            }
            prefs.version = AppInfo.version
        }
        Notifier.shared.start()
        TimerCommands.handler = { kind, seconds in
            switch kind {
            case "rest": if seconds == 0 { RestTimer.shared.stop() } else { RestTimer.shared.add(seconds) }
            case "focus": if seconds == 0 { FocusTimer.shared.stop() } else { FocusTimer.shared.add(seconds) }
            case "mind": if seconds == 0 { MindTimer.shared.cancel() }
            default: break
            }
        }
        TimerCommands.settled = { await LiveTimer.settled() }
        WidgetCommands.task = { id, day, add in
            let store = Store.shared
            store.newDay()
            if add { store.stepTask(id, day) } else if let t = store.book.version(id, on: day) { store.setTask(id, day, done: !store.book.isDone(t, day)) }
            settle()
        }
        WidgetCommands.water = { ml in
            Store.shared.newDay()
            Store.shared.addQuick(.water, ml, Store.shared.today)
            settle()
        }
        updateShortcuts()
    }

    /// Everything outside the app follows a change at once: iOS may put the app back to sleep right after it.
    static func settle() {
        Safety.settled()
        Store.shared.flushNow()
        Notifier.shared.replan()
        WidgetBridge.update()
    }

    /// Link of a widget, a shortcut or a file. At a cold start it waits for the first screen,
    /// because a sheet asked for earlier never comes.
    static func open(_ url: URL) {
        // The scene and SwiftUI both report the same tap.
        if let last = lastLink, last.url == url, Date().timeIntervalSince(last.at) < 1.5 { return }
        lastLink = (url, Date())
        if ready { Router.shared.open(url) } else { link = url }
    }

    /// The first screen is on.
    static func opened() {
        if UIApplication.shared.applicationState == .active { moved(to: .active) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            ready = true
            if let url = link { link = nil; Router.shared.open(url) }
        }
        if let s = shortcut { shortcut = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { run(s) } } else if news && link == nil && !Safety.calm {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if Router.shared.sheet == nil { Router.shared.sheet = .news } }
        }
        news = false
        if Safety.calm {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                Snack.shared.show(L("Прошлые запуски обрывались, открываю в простом виде. Отчёт: Настройки → О приложении", "The last starts failed, so this is a simple one. Report: Settings → About"), icon: "bandage.fill")
            }
        }
    }

    /// Forgets everything. The app has to be opened again afterwards.
    static func wipe() {
        wiped = true
        let store = Store.shared
        store.saveBackup(name: "before-reset")
        Sync.shared.stop()
        RestTimer.shared.stop()
        FocusTimer.shared.stop()
        MindTimer.shared.cancel()
        store.flushNow()
        try? FileManager.default.removeItem(at: store.disk.root)
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        center.setBadgeCount(0)
        if UIApplication.shared.alternateIconName != nil { UIApplication.shared.setAlternateIconName(nil) }
        UIApplication.shared.shortcutItems = []
        if let folder = AppGroup.folder {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("snapshot.json"))
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func moved(to phase: ScenePhase) {
        if wiped { if phase == .background { exit(0) } else { return } }
        let lock = Lock.shared
        switch phase {
        case .active:
            lock.covered = false
            lock.went(background: false)
            WidgetBridge.applyPending()
            Store.shared.newDay()
            RestTimer.shared.check()
            FocusTimer.shared.check()
            MindTimer.shared.check()
            Notifier.shared.refreshStatus()
            Store.shared.outside()
            // The rest can wait until the first screen is drawn and still.
            calm?.cancel()
            calm = Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled || Safety.calm { return }
                Store.shared.autoBackup()
                await Store.shared.checkAwards()
            }
            Sync.shared.start()
            Task { await Sync.shared.dailyCheck() }
        case .inactive:
            if lock.enabled { lock.covered = true }
        case .background:
            Safety.settled()
            calm?.cancel()
            lock.went(background: true)
            schedule()
            // The time to finish saving and sending after the app is closed.
            endBackground()
            backgroundId = UIApplication.shared.beginBackgroundTask { Launch.endBackground() }
            Task { @MainActor in
                Store.shared.flushNow()
                Notifier.shared.replan()
                WidgetBridge.update()
                await Sync.shared.leaving()
                await LiveTimer.settled()
                Launch.endBackground()
            }
        @unknown default: break
        }
    }

    private static var calm: Task<Void, Never>?
    private static var backgroundId = UIBackgroundTaskIdentifier.invalid

    private static func endBackground() {
        guard backgroundId != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundId)
        backgroundId = .invalid
    }

    static func dayChanged() {
        let old = Store.shared.today
        Store.shared.newDay()
        let r = Router.shared
        if r.taskDay == old { r.taskDay = Store.shared.today }
        if r.trainingDay == old { r.trainingDay = Store.shared.today }
        if r.foodDay == old { r.foodDay = Store.shared.today }
        Store.shared.outside()
    }

    private static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: refreshId)
        // Shortly after midnight the plan for the new day is made.
        request.earliestBeginDate = (Day.today + 1).at(minutes: 5)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func background() async {
        WidgetBridge.applyPending()
        Store.shared.newDay()
        settle()
        schedule()
        // Notifications are handed over in the background, give iOS a moment.
        try? await Task.sleep(for: .seconds(2))
    }

    // MARK: Quick actions of the app icon

    static func updateShortcuts() {
        func item(_ id: String, _ title: String, _ icon: String) -> UIApplicationShortcutItem {
            UIApplicationShortcutItem(type: id, localizedTitle: title, localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: icon))
        }
        UIApplication.shared.shortcutItems = [
            item("task", L("Новая задача", "New task"), "plus.circle"), item("water", L("Вода +250 мл", "Water +250 ml"), "drop.fill"),
            item("focus", L("Фокус", "Focus"), "scope"), item("training", L("Тренировка", "Workout"), "dumbbell.fill"),
        ]
    }

    static func run(_ id: String) {
        let r = Router.shared
        switch id {
        case "task": r.go(.tasks, day: Store.shared.today); r.sheet = .newTask(Store.shared.blankTask(Store.shared.today))
        case "water":
            Store.shared.addQuick(.water, 250, Store.shared.today)
            Snack.shared.show(L("Вода +250 мл", "Water +250 ml"), icon: "drop.fill")
        case "focus": r.sheet = .focus(nil)
        case "training": r.trainingDay = Store.shared.today; r.go(.training)
        default: break
        }
    }
}
