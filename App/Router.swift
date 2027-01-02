import SwiftUI
import WidgetKit

enum TabID: String, CaseIterable, Identifiable {
    case today, tasks, training, food, supps, progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return L("Сегодня", "Today")
        case .tasks: return L("Задачи", "Tasks")
        case .training: return L("Тренировка", "Training")
        case .food: return L("Питание", "Food")
        case .supps: return L("Добавки", "Pills")
        case .progress: return L("Прогресс", "Progress")
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.max.fill"
        case .tasks: return "checklist"
        case .training: return "dumbbell.fill"
        case .food: return "fork.knife"
        case .supps: return "pills.fill"
        case .progress: return "chart.line.uptrend.xyaxis"
        }
    }
}

/// Which tab and sheet are open. Notifications, widgets and links change it from outside.
@Observable
final class Router {
    static let shared = Router()

    enum Sheet: Identifiable {
        case newTask(TaskItem), task(String, Day), focus(String?), settings, journal(Day), meditation, review(Day)
        case addFood(Day), weight, measures, awards, templates, news

        var id: String {
            switch self {
            case .newTask(let t): return "new" + t.id
            case .task(let id, let day): return "task\(id)\(day.key)"
            case .focus: return "focus"
            case .settings: return "settings"
            case .journal(let day): return "journal\(day.key)"
            case .meditation: return "meditation"
            case .review(let day): return "review\(day.key)"
            case .addFood(let day): return "food\(day.key)"
            case .weight: return "weight"
            case .measures: return "measures"
            case .awards: return "awards"
            case .templates: return "templates"
            case .news: return "news"
            }
        }
    }

    var tab: TabID = .today
    var sheet: Sheet?
    var taskDay = Day.today
    var trainingDay = Day.today
    var foodDay = Day.today
    /// Shows the summary of a finished workout.
    var finishedDay: Day?
    var focusDone: FocusTimer.State?
    /// A backup file opened from another app.
    var incoming: Backup.Content?

    private init() {
        let p = Prefs.shared
        let first = p.startTab == "last" ? p.lastTab : p.startTab
        tab = visible.first { $0.rawValue == first && !Safety.calm } ?? visible.first ?? .today
    }

    var visible: [TabID] {
        let list = Prefs.shared.tabs.compactMap(TabID.init(rawValue:))
        return list.isEmpty ? [.today] : list
    }

    func go(_ t: TabID, day: Day? = nil) {
        // A hidden tab is still reachable from a notification.
        if let day { taskDay = day }
        guard tab != t else { return }
        Motion.run(Motion.spring) { tab = t }
        Prefs.shared.lastTab = t.rawValue
    }

    /// `projectaday://tasks`, `…/task/<id>/<date>`, `…/new`, or a `.pab` file.
    func open(_ url: URL) {
        if url.isFileURL {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let content = Backup.parse(String(decoding: data, as: UTF8.self)) else {
                Snack.shared.show(L("Это не файл Project A", "Not a Project A file"), icon: "exclamationmark.triangle.fill")
                return
            }
            offer(content)
            return
        }
        let parts = url.pathComponents.filter { $0 != "/" }
        clear()
        switch url.host() ?? "" {
        case "task":
            let day = parts.count > 1 ? Day(key: parts[1]) ?? .today : .today
            go(.tasks, day: day)
            if let id = parts.first { sheet = .task(id, day) }
        case "new":
            go(.tasks, day: .today)
            sheet = .newTask(Store.shared.blankTask(.today))
        case "journal": sheet = .journal(.today)
        case "meditation": sheet = .meditation
        case "focus": sheet = .focus(nil)
        case "review": sheet = .review(.today)
        case "eat": sheet = .addFood(.today)
        case "weight": sheet = .weight
        case "measures": sheet = .measures
        case "awards": sheet = .awards
        case "templates": sheet = .templates
        case "settings": sheet = .settings
        case let name: if let t = TabID(rawValue: name) { go(t, day: t == .tasks ? .today : nil) }
        }
    }

    /// Asks before loading a file. The question needs a free screen, so an open sheet closes first.
    func offer(_ content: Backup.Content) {
        guard sheet != nil || finishedDay != nil || focusDone != nil else { incoming = content; return }
        clear()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.incoming = content }
    }

    func clear() {
        sheet = nil
        finishedDay = nil
        focusDone = nil
    }
}

/// Gives widgets a fresh copy of today's data and applies the taps made on them.
enum WidgetBridge {
    private static let queue = DispatchQueue(label: "projecta.widgets", qos: .utility)

    /// `wait` is for the moments when iOS may stop the app right after.
    static func update(wait: Bool = true) {
        guard AppGroup.folder != nil else { return }
        let store = Store.shared
        var s = Snapshot()
        s.english = Lang.english
        s.accent = Theme.shared.accentHex
        if !Theme.shared.followsSystem {
            let look = BackgroundChoice.find(Theme.shared.backgroundId)
            s.page = look.page
            s.card = look.card
            s.light = look.light
        }
        s.hideTitles = Prefs.shared.reminders.hideTitles
        s.days = (0..<3).map { offset in
            let day = store.today + offset
            let sections = store.taskSections(day)
            let tasks = sections.open.flatMap(\.items) + sections.done.filter { !store.book.state($0.id, day).skip }
            let work = store.workoutProgress(day), supp = store.suppProgress(day)
            let exercises = store.exercises(day)
            return Snapshot.DayPlan(
                day: day.ordinal,
                tasks: tasks.prefix(14).map { t in
                    Snapshot.Item(id: t.id, title: t.title, icon: t.icon, color: t.color, time: t.time, done: store.book.isDone(t, day), fraction: store.book.fraction(t, day),
                                  priority: t.priority.rawValue, auto: t.isAuto, goal: t.goal, count: store.book.state(t.id, day).count)
                },
                workout: exercises.isEmpty ? nil : store.workoutTitle(day), exercises: exercises.prefix(6).compactMap { store.library[$0.exId]?.title },
                workoutDone: work.done, workoutTotal: work.total, suppDone: supp.done, suppTotal: supp.total)
        }
        let totals = store.totals(store.today)
        var metrics = store.tracked
        if !metrics.contains(.water) { metrics.append(.water) }
        s.nutrition = metrics.map { m in
            Snapshot.Value(id: m.rawValue, title: m.title, unit: m.unit, icon: m.icon, color: m.color, value: totals[m.rawValue], goal: store.goal(m))
        }
        s.visits = store.visits.filter { store.today - $0 < 190 }.map(\.ordinal)
        s.weekGoal = max(1, store.active?.daysPerWeek ?? 3)
        s.weekStreak = VisitStats.weekStreak(store.visits, perWeek: s.weekGoal, today: store.today).current
        for i in 0..<14 { s.mind[store.today.ordinal - i] = store.book.sessions[store.today - i]?.reduce(0, +) }
        let ready = s, disk = store.disk
        let work = {
            ready.save()
            // Own pictures on tasks have to be in the shared folder too.
            let icons = ready.days.flatMap(\.tasks).map(\.icon).filter { $0.hasPrefix("img:") }
            if !icons.isEmpty { copyIcons(Set(icons.map { String($0.dropFirst(4)) }), from: disk) }
            WidgetCenter.shared.reloadAllTimelines()
        }
        if wait { queue.sync(execute: work) } else { queue.async(execute: work) }
    }

    private static func copyIcons(_ names: Set<String>, from disk: Disk) {
        guard let target = AppGroup.folder?.appendingPathComponent("Icons", isDirectory: true) else { return }
        let source = disk.folder("Icons"), files = FileManager.default
        try? files.createDirectory(at: target, withIntermediateDirectories: true)
        for name in names where !files.fileExists(atPath: target.appendingPathComponent(name).path) {
            try? files.copyItem(at: source.appendingPathComponent(name), to: target.appendingPathComponent(name))
        }
    }

    static func applyPending() {
        let store = Store.shared
        for a in PendingAction.takeAll() {
            switch a.kind {
            case "task": store.setTask(a.id, Day(ordinal: a.day), done: a.amount > 0)
            case "count": store.stepTask(a.id, Day(ordinal: a.day))
            case "water": store.addQuick(.water, a.amount, Day(ordinal: a.day))
            default: break
            }
        }
    }
}
