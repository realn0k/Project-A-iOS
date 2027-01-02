import SwiftUI
import UserNotifications

/// Hands the plan to iOS and carries out the buttons on notifications.
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    /// nil until iOS answers.
    private(set) var allowed: Bool?
    private(set) var planned: [Reminder] = []
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    static let sounds: [(id: String, ru: String, en: String)] = [
        ("default", "Системный", "System"), ("chime", "Перезвон", "Chime"), ("bell", "Колокол", "Bell"), ("soft", "Мягкий", "Soft"),
        ("pop", "Капля", "Drop"), ("digital", "Цифровой", "Digital"), ("none", "Без звука", "Silent"),
    ]

    static func sound(_ id: String) -> UNNotificationSound? {
        switch id {
        case "default": return .default
        case "none": return nil
        default: return UNNotificationSound(named: UNNotificationSoundName("\(id).wav"))
        }
    }

    func start() {
        center.delegate = self
        registerCategories()
        refreshStatus()
    }

    func refreshStatus() {
        center.getNotificationSettings { s in
            let ok = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
            let asked = s.authorizationStatus != .notDetermined
            DispatchQueue.main.async { self.allowed = asked ? ok : nil }
        }
    }

    /// Asks once; later calls only report the answer.
    func ask(_ done: ((Bool) -> Void)? = nil) {
        #if DEBUG
        // The system question would get in the way of the interface tests.
        if Demo.has("demo") { done?(false); return }
        #endif
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            DispatchQueue.main.async {
                self.allowed = ok
                done?(ok)
                if ok { self.replan() }
            }
        }
    }

    func registerCategories() {
        let snooze = Prefs.shared.reminders.snooze
        func action(_ id: String, _ title: String, _ icon: String, open: Bool = false) -> UNNotificationAction {
            UNNotificationAction(identifier: id, title: title, options: open ? [.foreground] : [], icon: UNNotificationActionIcon(systemImageName: icon))
        }
        let later = action("snooze", L("Отложить на \(snooze) мин", "Snooze \(snooze) min"), "clock.arrow.circlepath")
        let hour = action("hour", L("Через час", "In an hour"), "clock")
        func category(_ id: String, _ actions: [UNNotificationAction]) -> UNNotificationCategory {
            UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: L("Напоминание", "Reminder"), options: [.customDismissAction])
        }
        center.setNotificationCategories([
            category("TASK", [action("done", L("Выполнено", "Done"), "checkmark.circle"), later, hour, action("tomorrow", L("Завтра", "Tomorrow"), "arrow.right.circle")]),
            category("TASKS", [action("done", L("Выполнены все", "All done"), "checkmark.circle"), later, hour]),
            category("SUPP", [action("take", L("Принял", "Taken"), "checkmark.circle"), later, hour]),
            category("WATER", [action("water250", L("+250 мл", "+250 ml"), "drop"), action("water500", L("+500 мл", "+500 ml"), "drop.fill")]),
            category("REST", [action("rest30", L("+30 секунд", "+30 seconds"), "plus.circle"), action("restStart", L("Новый отдых", "Rest again"), "timer")]),
            category("FOCUS", [action("break", L("Перерыв", "Break"), "cup.and.saucer"), action("again", L("Ещё раунд", "One more round"), "scope")]),
            category("PLAIN", []),
        ])
    }

    private static func category(_ kind: Reminder.Kind) -> String {
        switch kind {
        case .task: return "TASK"
        case .tasks: return "TASKS"
        case .supplement: return "SUPP"
        case .water: return "WATER"
        default: return "PLAIN"
        }
    }

    // MARK: Planning

    private func planner() -> ReminderPlanner {
        let store = Store.shared
        let tabs = Prefs.shared.tabs
        var p = ReminderPlanner(settings: Prefs.shared.reminders, book: store.book, now: Date())
        p.settings.enabled = store.remindersOn
        p.intakes = { day in
            store.supplements.filter(\.active).map { ReminderPlanner.Intake(supplement: $0, plan: store.plan($0, day), taken: store.taken($0, day)) }
        }
        p.workout = { day in
            let list = store.exercises(day)
            guard !list.isEmpty else { return nil }
            var body = countText(list.count, "упражнение", "упражнения", "упражнений", "exercise", "exercises")
            let up = list.filter { store.target($0, day)?.mood == .up }.compactMap { store.library[$0.exId]?.title }
            if !up.isEmpty { body += L(". Прибавь вес: ", ". Add weight: ") + up.prefix(2).joined(separator: ", ") }
            return ReminderPlanner.Workout(title: store.workoutTitle(day), body: body, done: store.visits.contains(day))
        }
        if store.flag("remindWorkout", true), tabs.contains("training") { p.workoutTime = store.workoutTime }
        let goals = store.foodKeys.filter { store.tracked.contains($0) && !$0.isLimit && store.goal($0) > 0 }
        if store.flag("remindNutr", true), tabs.contains("food"), !goals.isEmpty {
            p.nutritionTimes = store.foodTimes
            let totals = store.totals(store.today)
            p.missingToday = goals.compactMap { m in
                let goal = store.goal(m), have = totals[m.rawValue]
                return have < goal * 0.98 ? "\(m.title) \(Fmt.whole(goal - have)) \(m.unit)" : nil
            }
        }
        let water = store.goal(.water)
        p.waterDone = water > 0 && store.totals(store.today)[6] >= water
        p.weighedToday = store.weights[store.today] != nil
        p.weekSummary = weekSummary(store)
        p.snoozed = Prefs.shared.snoozed.filter { $0.at > Date().timeIntervalSince1970 }
        return p
    }

    private func weekSummary(_ store: Store) -> String {
        let start = store.today.weekStart
        var done = 0, total = 0
        for i in 0...store.today.weekday { let p = store.progress(start + i); done += p.done; total += p.total }
        var parts: [String] = []
        if total > 0 { parts.append(L("Задачи: \(done) из \(total)", "Tasks: \(done) of \(total)")) }
        let visits = VisitStats.count(store.visits, from: start, to: start + 6)
        parts.append(L("тренировок: \(visits)", "workouts: \(visits)"))
        return parts.joined(separator: ", ")
    }

    /// Plans at once. For the moments when iOS may stop the app right after.
    func replan() {
        dropOldSnoozes()
        hand(planner().plan())
    }

    /// The same while the app is in use: nothing on the screen waits for it.
    @MainActor
    func replanSoon() async {
        dropOldSnoozes()
        var p = planner()
        var intakes: [Day: [ReminderPlanner.Intake]] = [:], workouts: [Day: ReminderPlanner.Workout] = [:]
        // Only the store knows these two. They are asked for day by day, with room for a frame between.
        for day in (0..<p.horizon).map({ Store.shared.today + $0 }) + p.snoozed.map(\.day) where intakes[day] == nil {
            intakes[day] = p.intakes(day)
            workouts[day] = p.workout(day)
            await Task.yield()
            if Task.isCancelled { return }
        }
        let takes = intakes, trains = workouts
        p.intakes = { takes[$0] ?? [] }
        p.workout = { trains[$0] }
        let ready = p
        let plan = await Task.detached(priority: .utility) { ready.plan() }.value
        if !Task.isCancelled { hand(plan) }
    }

    private func dropOldSnoozes() {
        let prefs = Prefs.shared
        let fresh = prefs.snoozed.filter { $0.at > Date().timeIntervalSince1970 }
        if fresh != prefs.snoozed { prefs.snoozed = fresh }
    }

    private func hand(_ plan: [Reminder]) {
        planned = plan
        let store = Store.shared
        let settings = Prefs.shared.reminders
        let sound = Notifier.sound(settings.sound)
        var badges: [Day: Int] = [:]
        func left(_ day: Day) -> Int {
            if let n = badges[day] { return n }
            let p = store.progress(day)
            badges[day] = p.total - p.done
            return p.total - p.done
        }
        let requests = plan.map { r -> UNNotificationRequest in
            let c = UNMutableNotificationContent()
            c.title = r.title
            c.body = r.body
            c.categoryIdentifier = Notifier.category(r.kind)
            c.threadIdentifier = r.kind.rawValue
            c.sound = sound
            c.interruptionLevel = r.kind == .water || r.kind == .refresh ? .passive : .active
            if settings.badge && settings.tasks { c.badge = NSNumber(value: left(r.day)) }
            c.userInfo = ["kind": r.kind.rawValue, "items": r.items, "day": r.day.key, "sig": "\(r.title)|\(r.body)|\(r.at.timeIntervalSince1970)|\(settings.sound)|\(settings.badge ? left(r.day) : -1)"]
            let parts = Day.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: r.at)
            return UNNotificationRequest(identifier: "p|" + r.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
        center.getPendingNotificationRequests { [center] old in
            // Only what changed is touched, so a planned notification never disappears for a moment.
            let current = Dictionary(old.filter { $0.identifier.hasPrefix("p|") }.map { ($0.identifier, $0.content.userInfo["sig"] as? String ?? "") }, uniquingKeysWith: { a, _ in a })
            let wanted = Set(requests.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: current.keys.filter { !wanted.contains($0) })
            for r in requests where current[r.identifier] != r.content.userInfo["sig"] as? String { center.add(r) }
        }
        center.setBadgeCount(settings.badge && settings.tasks && store.remindersOn ? left(store.today) : 0)
        clearOld(store)
    }

    /// Takes away delivered reminders that are of no use any more: it is done, or its day is over.
    private func clearOld(_ store: Store) {
        let book = store.book, taken = store.suppTaken, visits = store.visits, weighed = Set(store.weights.keys), today = store.today
        center.getDeliveredNotifications { [center] list in
            let gone = list.filter { n in
                let info = n.request.content.userInfo
                guard let day = (info["day"] as? String).flatMap(Day.init(key:)), let kind = (info["kind"] as? String).flatMap(Reminder.Kind.init(rawValue:)) else { return false }
                let items = info["items"] as? [String] ?? []
                switch kind {
                case .task, .tasks: return items.allSatisfy { id in book.version(id, on: day).map { book.isDone($0, day) || book.state(id, day).skip } ?? true }
                case .supplement: return items.allSatisfy { slot in
                    let p = slot.components(separatedBy: ":")
                    return p.count == 2 && (taken[day]?[p[0]]?.contains(Int(p[1]) ?? -1) ?? false)
                }
                case .workout: return day < today || visits.contains(day)
                case .weigh: return day < today || weighed.contains(day)
                case .journal: return book.journalDays.contains(day)
                case .morning, .streak, .nutrition, .water: return day < today
                case .refresh: return true
                case .evening, .weekly, .measure: return false
                }
            }.map(\.request.identifier)
            if !gone.isEmpty { center.removeDeliveredNotifications(withIdentifiers: gone) }
        }
    }

    func test() {
        let c = UNMutableNotificationContent()
        c.title = L("Проверка уведомлений", "Notification test")
        c.body = L("Так будут выглядеть напоминания. Потяни вниз — появятся кнопки.", "This is how reminders look. Pull down to see the buttons.")
        c.sound = Notifier.sound(Prefs.shared.reminders.sound)
        c.categoryIdentifier = "TASK"
        c.userInfo = ["kind": "test"]
        center.add(UNNotificationRequest(identifier: "test", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))
    }

    // MARK: Delegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        let category = notification.request.content.categoryIdentifier
        // The app already shows its own timers.
        done(["REST", "FOCUS", "MIND"].contains(category) ? [.sound] : [.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        DispatchQueue.main.async {
            self.handle(action, info)
            Store.shared.flushNow()
            self.replan()
            WidgetBridge.update()
            Task { @MainActor in
                await LiveTimer.settled()
                done()
            }
        }
    }

    private func handle(_ action: String, _ info: [AnyHashable: Any]) {
        let store = Store.shared
        let kind = info["kind"] as? String ?? ""
        let items = info["items"] as? [String] ?? []
        let day = (info["day"] as? String).flatMap(Day.init(key:)) ?? store.today

        func snooze(_ minutes: Int) {
            guard !items.isEmpty else { return }
            let at = Date().addingTimeInterval(Double(minutes * 60)).timeIntervalSince1970
            Prefs.shared.snoozed.append(Snooze(kind: kind == "supplement" ? "supplement" : "task", items: items, day: day, at: at))
        }

        switch action {
        case "done":
            for id in items { store.setTask(id, day, done: true) }
        case "take":
            for slot in items {
                let p = slot.components(separatedBy: ":")
                if p.count == 2, let n = Int(p[1]) { store.setIntake(p[0], n, day, true) }
            }
        case "snooze": snooze(Prefs.shared.reminders.snooze)
        case "hour": snooze(60)
        case "tomorrow":
            for id in items {
                if let t = store.book.version(id, on: day) { store.moveTask(t, from: day, to: store.today + 1) }
            }
        case "water250": store.addQuick(.water, 250, store.today)
        case "water500": store.addQuick(.water, 500, store.today)
        case "rest30": RestTimer.shared.run(30)
        case "restStart": RestTimer.shared.run(Prefs.shared.restSeconds)
        case "break": FocusTimer.shared.begin(nil, minutes: Prefs.shared.breakMinutes, rest: true)
        case "again": FocusTimer.shared.begin(nil, minutes: Prefs.shared.focusMinutes)
        case UNNotificationDefaultActionIdentifier: open(kind, items, day)
        default: break
        }
    }

    private func open(_ kind: String, _ items: [String], _ day: Day) {
        let r = Router.shared
        switch kind {
        case "task":
            r.go(.tasks, day: day)
            if let id = items.first { r.sheet = .task(id, day) }
        case "tasks", "morning", "streak": r.go(.tasks, day: day)
        case "evening": r.go(.tasks, day: day); r.sheet = .review(day)
        case "supplement": r.go(.supps)
        case "workout", "REST": r.go(.training)
        case "nutrition", "water": r.go(.food)
        case "weekly": r.go(.progress)
        case "weigh": r.go(.progress); r.sheet = .weight
        case "measure": r.go(.progress); r.sheet = .measures
        case "journal": r.sheet = .journal(day)
        case "FOCUS": r.sheet = .focus(nil)
        case "MIND": r.sheet = .meditation
        default: break
        }
    }
}
