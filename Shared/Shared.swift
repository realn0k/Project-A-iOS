import ActivityKit
import AppIntents
import Foundation
import SwiftUI
import WidgetKit

/// Folder that the app and its widgets share. AltStore renames the group while signing and
/// writes the real name into Info.plist, so it is read from there first.
enum AppGroup {
    static let id: String = {
        if let list = Bundle.main.infoDictionary?["ALTAppGroups"] as? [String], let own = list.first(where: { $0.contains("projecta") }) ?? list.first {
            return own
        }
        return "group.com.alikhan.projecta"
    }()

    /// nil when the app was signed without the group: widgets then show a hint.
    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
}

/// Everything the widgets need, written by the app after each change.
struct Snapshot: Codable {
    struct Item: Codable, Identifiable, Hashable {
        var id: String
        var title: String
        var icon: String
        var color: String
        var time: Int?
        var done: Bool
        var fraction: Double
        var priority: Int
        /// Journal and meditation finish by themselves.
        var auto: Bool
        var goal: Int
        var count: Int
    }

    struct DayPlan: Codable, Hashable {
        var day: Int
        var tasks: [Item]
        var workout: String?
        var exercises: [String]
        var workoutDone: Int
        var workoutTotal: Int
        var suppDone: Int
        var suppTotal: Int
    }

    struct Value: Codable, Identifiable, Hashable {
        var id: Int
        var title: String
        var unit: String
        var icon: String
        var color: String
        var value: Double
        var goal: Double
    }

    var english = false
    var accent = "#0A84FF"
    /// Page and card colours of the theme; nil follows the system.
    var page: String?
    var card: String?
    var light: Bool?
    var hideTitles = false
    var days: [DayPlan] = []
    var nutrition: [Value] = []
    /// Ordinals of days with a workout.
    var visits: [Int] = []
    var weekGoal = 3
    var weekStreak = 0
    /// Seconds of meditation by day for the last two weeks.
    var mind: [Int: Int] = [:]

    func plan(_ day: Day) -> DayPlan? { days.first { $0.day == day.ordinal } }

    private static var file: URL? { AppGroup.folder?.appendingPathComponent("snapshot.json") }

    static func load() -> Snapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save() {
        guard let file = Snapshot.file, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static let sample: Snapshot = {
        let today = Day.today
        func item(_ t: String, _ i: String, _ c: String, _ time: Int?, _ done: Bool) -> Item {
            Item(id: t, title: t, icon: i, color: c, time: time, done: done, fraction: done ? 1 : 0, priority: 0, auto: false, goal: 1, count: 0)
        }
        var s = Snapshot()
        s.days = [DayPlan(day: today.ordinal, tasks: [
            item(L("Зарядка", "Morning exercise"), "sf:figure.run", "#FF9F0A", 450, true), item(L("Отправить отчёт", "Send the report"), "sf:paperplane.fill", "#0A84FF", 720, false),
            item(L("Купить продукты", "Buy groceries"), "sf:cart.fill", "#30D158", 1110, false), item(L("Почитать", "Read"), "sf:book.fill", "#BF5AF2", nil, false),
        ], workout: L("Спина + бицепс", "Back + biceps"), exercises: [], workoutDone: 2, workoutTotal: 6, suppDone: 1, suppTotal: 3)]
        s.nutrition = [
            Value(id: 0, title: L("Белок", "Protein"), unit: L("г", "g"), icon: "fork.knife", color: "#0A84FF", value: 96, goal: 144),
            Value(id: 1, title: L("Калории", "Calories"), unit: L("ккал", "kcal"), icon: "flame.fill", color: "#FF9F0A", value: 1650, goal: 2600),
            Value(id: 6, title: L("Вода", "Water"), unit: L("мл", "ml"), icon: "waterbottle.fill", color: "#64D2FF", value: 1500, goal: 2600),
        ]
        s.visits = (0..<120).filter { [0, 2, 4].contains((today - $0).weekday) }.map { today.ordinal - $0 }
        s.mind = [today.ordinal: 600, today.ordinal - 1: 300, today.ordinal - 3: 900, today.ordinal - 4: 600]
        return s
    }()
}

/// What widget buttons ask for. The app sets these at launch: iOS runs the intents below inside
/// the app, so a ticked task also loses its reminder.
enum WidgetCommands {
    /// Task id, day, and whether to add one instead of ticking.
    static var task: ((String, Day, Bool) -> Void)?
    static var water: ((Double) -> Void)?
}

/// Taps wait here if the app could not take them, and are applied when it opens.
struct PendingAction: Codable {
    var kind: String
    var id: String
    var day: Int
    var amount: Double
    var at: Double

    private static var file: URL? { AppGroup.folder?.appendingPathComponent("actions.json") }

    static func add(_ a: PendingAction) {
        guard let file else { return }
        var list = read()
        list.append(a)
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: file, options: .atomic) }
    }

    private static func read() -> [PendingAction] {
        guard let file, let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([PendingAction].self, from: data)) ?? []
    }

    static func takeAll() -> [PendingAction] {
        let list = read()
        if let file, !list.isEmpty { try? FileManager.default.removeItem(at: file) }
        return list
    }
}

/// Ticks a task right on the widget. The protocol is the one that runs in the app's process.
struct ToggleTaskIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Отметить задачу"
    static var isDiscoverable = false

    @Parameter(title: "Задача") var task: String
    @Parameter(title: "День") var day: Int
    @Parameter(title: "Прибавить один") var add: Bool

    init() {}
    init(task: String, day: Int, add: Bool) { self.task = task; self.day = day; self.add = add }

    func perform() async throws -> some IntentResult {
        let id = task, ordinal = day, step = add
        let handled = await MainActor.run { () -> Bool in
            guard let run = WidgetCommands.task else { return false }
            run(id, Day(ordinal: ordinal), step)
            return true
        }
        if handled { return .result() }
        guard var s = Snapshot.load(), let d = s.days.firstIndex(where: { $0.day == ordinal }), let i = s.days[d].tasks.firstIndex(where: { $0.id == id }) else { return .result() }
        var t = s.days[d].tasks[i]
        t.count = step ? min(t.goal, t.count + 1) : t.done ? 0 : t.goal
        t.done = step ? t.count >= t.goal : !t.done
        t.fraction = t.done ? 1 : Double(t.count) / Double(max(1, t.goal))
        s.days[d].tasks[i] = t
        s.save()
        PendingAction.add(PendingAction(kind: step ? "count" : "task", id: id, day: ordinal, amount: t.done ? 1 : 0, at: Date().timeIntervalSince1970))
        return .result()
    }
}

/// Adds a glass of water from the widget.
struct AddWaterIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Добавить воду с виджета"
    static var isDiscoverable = false

    @Parameter(title: "Миллилитры") var amount: Double

    init() {}
    init(amount: Double) { self.amount = amount }

    func perform() async throws -> some IntentResult {
        let ml = amount
        let handled = await MainActor.run { () -> Bool in
            guard let run = WidgetCommands.water else { return false }
            run(ml)
            return true
        }
        if handled { return .result() }
        if var s = Snapshot.load(), let i = s.nutrition.firstIndex(where: { $0.id == 6 }) {
            s.nutrition[i].value += ml
            s.save()
        }
        PendingAction.add(PendingAction(kind: "water", id: "", day: Day.today.ordinal, amount: ml, at: Date().timeIntervalSince1970))
        return .result()
    }
}

/// Timer on the lock screen and in the Dynamic Island.
struct TimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        var title: String
        var detail: String
        var finished: String
    }

    /// rest, focus or mind
    var kind: String
    var color: String
    var icon: String
    var english = false
}

/// Buttons of the lock screen timer. They run inside the app, which sets the handler.
enum TimerCommands {
    static var handler: ((String, Int) -> Void)?
    /// Waits until the lock screen shows the change.
    static var settled: (() async -> Void)?
}

struct TimerAddIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Добавить время"
    static var isDiscoverable = false

    @Parameter(title: "Таймер") var kind: String
    @Parameter(title: "Секунды") var seconds: Int

    init() {}
    init(kind: String, seconds: Int) { self.kind = kind; self.seconds = seconds }

    func perform() async throws -> some IntentResult {
        let k = kind, s = seconds
        await MainActor.run { TimerCommands.handler?(k, s) }
        await TimerCommands.settled?()
        return .result()
    }
}

struct TimerStopIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Остановить таймер"
    static var isDiscoverable = false

    @Parameter(title: "Таймер") var kind: String

    init() {}
    init(kind: String) { self.kind = kind }

    func perform() async throws -> some IntentResult {
        let k = kind
        await MainActor.run { TimerCommands.handler?(k, 0) }
        await TimerCommands.settled?()
        return .result()
    }
}
