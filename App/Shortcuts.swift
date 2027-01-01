import AppIntents
import SwiftUI

// Commands for Siri, the Shortcuts app, the Action button and automations. iOS reads their titles
// while the app is built, so those are plain texts; the English ones are in Localizable.strings.

private func say(_ ru: String, _ en: String) -> IntentDialog { IntentDialog(stringLiteral: L(ru, en)) }

// MARK: Tasks

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Добавить задачу"
    static var description = IntentDescription("Понимает дату, время и повтор: «Купить хлеб завтра в 18».")

    @Parameter(title: "Задача", requestValueDialog: "Что добавить?") var text: String

    static var parameterSummary: some ParameterSummary { Summary("Добавить задачу \(\.$text)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        let q = QuickAdd.parse(text, today: store.today)
        guard !q.title.isEmpty else { return .result(dialog: say("Не понял название задачи.", "I did not catch the task.")) }
        let t = store.quickTask(q, day: store.today, list: nil)
        store.saveTask(t, replacing: nil)
        Launch.settle()
        var when = t.repeats ? t.rule.text : Names.relative(t.from, today: store.today).lowercased()
        if let time = t.time { when += L(" в ", " at ") + Clock.text(time) }
        return .result(dialog: say("Добавлено: \(t.title), \(when).", "Added: \(t.title), \(when)."))
    }
}

struct TaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Задача"
    static var defaultQuery = TaskQuery()

    var id: String
    var title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

/// Unfinished tasks of today.
struct TaskQuery: EntityStringQuery {
    @MainActor
    private func open() -> [TaskEntity] {
        let store = Store.shared
        store.newDay()
        let list = store.book.tasks(on: store.today).filter { $0.kind == .manual && !store.book.isDone($0, store.today) }
        return store.sorted(list, store.today).map { TaskEntity(id: $0.id, title: $0.title) }
    }

    @MainActor
    func entities(for identifiers: [String]) async throws -> [TaskEntity] {
        identifiers.compactMap { id in Store.shared.book.latest(id).map { TaskEntity(id: id, title: $0.title) } }
    }

    @MainActor
    func entities(matching string: String) async throws -> [TaskEntity] {
        let words = string.lowercased().split(separator: " ").map(String.init)
        return open().filter { t in words.allSatisfy { t.title.lowercased().contains($0) } }
    }

    @MainActor
    func suggestedEntities() async throws -> [TaskEntity] { open() }
}

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Отметить задачу выполненной"
    static var description = IntentDescription("Ставит галочку в сегодняшней задаче.")

    @Parameter(title: "Задача", requestValueDialog: "Какую задачу отметить?") var task: TaskEntity

    static var parameterSummary: some ParameterSummary { Summary("Отметить \(\.$task) выполненной") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        store.setTask(task.id, store.today, done: true)
        Launch.settle()
        let p = store.book.progress(store.today)
        return .result(dialog: p.done == p.total ? say("Готово. Все дела на сегодня сделаны!", "Done. Everything for today is finished!") : say("Готово. Осталось: \(p.total - p.done).", "Done. \(p.total - p.done) left."))
    }
}

struct TodayIntent: AppIntent {
    static var title: LocalizedStringResource = "Что сегодня"
    static var description = IntentDescription("Коротко: сколько дел осталось, что ближайшее и какая тренировка.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        let day = store.today, now = Clock.minutes(of: Date())
        let left = store.sorted(store.book.tasks(on: day).filter { !store.book.isDone($0, day) && !store.book.state($0.id, day).skip }, day)
        var parts: [String] = []
        if left.isEmpty { parts.append(L("Дел на сегодня не осталось.", "No tasks are left for today.")) } else {
            parts.append(L("Осталось дел: \(left.count).", "Tasks left: \(left.count)."))
            let next = left.first { ($0.time ?? -1) >= now } ?? left[0]
            parts.append(L("Ближайшее: ", "Next: ") + (next.time.map { Clock.text($0) + ", " } ?? "") + next.title + ".")
        }
        if !store.exercises(day).isEmpty {
            parts.append(store.visits.contains(day) ? L("Тренировка отмечена.", "The workout is logged.") : L("Тренировка: ", "Workout: ") + store.workoutTitle(day) + ".")
        }
        return .result(dialog: IntentDialog(stringLiteral: parts.joined(separator: " ")))
    }
}

// MARK: Food and body

struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Записать воду"
    static var description = IntentDescription("Добавляет выпитую воду в миллилитрах.")

    @Parameter(title: "Миллилитры", default: 250, inclusiveRange: (10, 5000)) var amount: Int

    static var parameterSummary: some ParameterSummary { Summary("Записать \(\.$amount) мл воды") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        store.addQuick(.water, Double(amount), store.today)
        Launch.settle()
        let total = store.totals(store.today)[Metric.water.rawValue], goal = store.goal(.water)
        let tail = goal > 0 ? L(" из \(Fmt.whole(goal))", " of \(Fmt.whole(goal))") : ""
        return .result(dialog: say("Записал. Сегодня \(Fmt.whole(total))\(tail) мл.", "Logged. \(Fmt.whole(total))\(tail) ml today."))
    }
}

struct LogProteinIntent: AppIntent {
    static var title: LocalizedStringResource = "Записать белок"
    static var description = IntentDescription("Добавляет белок в граммах.")

    @Parameter(title: "Граммы", inclusiveRange: (1, 300), requestValueDialog: "Сколько граммов?") var amount: Int

    static var parameterSummary: some ParameterSummary { Summary("Записать \(\.$amount) г белка") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        store.addQuick(.protein, Double(amount), store.today)
        Launch.settle()
        let left = store.goal(.protein) - store.totals(store.today)[Metric.protein.rawValue]
        return .result(dialog: left > 0 ? say("Записал. Осталось \(Fmt.whole(left)) г.", "Logged. \(Fmt.whole(left)) g to go.") : say("Записал. Норма белка выполнена.", "Logged. The protein goal is reached."))
    }
}

struct LogWeightIntent: AppIntent {
    static var title: LocalizedStringResource = "Записать вес"
    static var description = IntentDescription("Сохраняет вес тела за сегодня.")

    @Parameter(title: "Килограммы", inclusiveRange: (25, 400), requestValueDialog: "Сколько килограммов?") var kilos: Double

    static var parameterSummary: some ParameterSummary { Summary("Записать вес \(\.$kilos) кг") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        store.newDay()
        let before = store.weights.keys.filter { $0 < store.today }.max().flatMap { store.weights[$0] }
        store.setWeight((kilos * 100).rounded() / 100, on: store.today)
        Launch.settle()
        let change = before.map { L(", изменение \(Fmt.signed(kilos - $0)) кг", ", change \(Fmt.signed(kilos - $0)) kg") } ?? ""
        return .result(dialog: say("Записал \(Fmt.num(kilos)) кг\(change).", "Logged \(Fmt.num(kilos)) kg\(change)."))
    }
}

// MARK: Timers. The protocol lets them start on the lock screen without opening the app.

struct StartRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Начать отдых"
    static var description = IntentDescription("Запускает таймер отдыха между подходами.")

    @Parameter(title: "Секунды", description: "0 — как в настройках", default: 0, inclusiveRange: (0, 3600)) var seconds: Int

    @MainActor
    func perform() async throws -> some IntentResult {
        RestTimer.shared.run(seconds > 0 ? seconds : Prefs.shared.restSeconds)
        await LiveTimer.settled()
        return .result()
    }
}

struct StartFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Начать фокус"
    static var description = IntentDescription("Запускает таймер фокуса.")

    @Parameter(title: "Минуты", description: "0 — как в настройках", default: 0, inclusiveRange: (0, 240)) var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult {
        FocusTimer.shared.begin(nil, minutes: minutes > 0 ? minutes : Prefs.shared.focusMinutes)
        await LiveTimer.settled()
        return .result()
    }
}

// MARK: Opening

enum TabChoice: String, AppEnum {
    case today, tasks, training, food, supps, progress

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Вкладка"
    static var caseDisplayRepresentations: [TabChoice: DisplayRepresentation] = [
        .today: "Сегодня", .tasks: "Задачи", .training: "Тренировка", .food: "Питание", .supps: "Добавки", .progress: "Прогресс",
    ]
}

struct OpenTabIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть вкладку"
    static var openAppWhenRun = true

    @Parameter(title: "Вкладка", requestValueDialog: "Какую вкладку открыть?") var tab: TabChoice

    static var parameterSummary: some ParameterSummary { Summary("Открыть \(\.$tab)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.clear()
        if let t = TabID(rawValue: tab.rawValue) { Router.shared.go(t, day: t == .tasks ? .today : nil) }
        return .result()
    }
}

struct ProjectAShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .blue

    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(), phrases: ["Добавь задачу в \(.applicationName)", "Новая задача в \(.applicationName)", "Запиши дело в \(.applicationName)"], shortTitle: "Новая задача", systemImageName: "plus.circle.fill")
        AppShortcut(intent: CompleteTaskIntent(), phrases: ["Отметь задачу в \(.applicationName)", "Я сделал дело в \(.applicationName)"], shortTitle: "Отметить задачу", systemImageName: "checkmark.circle.fill")
        AppShortcut(intent: TodayIntent(), phrases: ["Что сегодня в \(.applicationName)", "Какие дела в \(.applicationName)"], shortTitle: "Что сегодня", systemImageName: "sun.max.fill")
        AppShortcut(intent: LogWaterIntent(), phrases: ["Запиши воду в \(.applicationName)", "Я выпил воды в \(.applicationName)"], shortTitle: "Вода", systemImageName: "drop.fill")
        AppShortcut(intent: LogWeightIntent(), phrases: ["Запиши вес в \(.applicationName)", "Мой вес в \(.applicationName)"], shortTitle: "Вес", systemImageName: "scalemass.fill")
        AppShortcut(intent: LogProteinIntent(), phrases: ["Запиши белок в \(.applicationName)"], shortTitle: "Белок", systemImageName: "fork.knife")
        AppShortcut(intent: StartRestIntent(), phrases: ["Начни отдых в \(.applicationName)", "Таймер отдыха в \(.applicationName)"], shortTitle: "Отдых", systemImageName: "timer")
        AppShortcut(intent: StartFocusIntent(), phrases: ["Начни фокус в \(.applicationName)"], shortTitle: "Фокус", systemImageName: "scope")
        AppShortcut(intent: OpenTabIntent(), phrases: ["Открой \(\.$tab) в \(.applicationName)"], shortTitle: "Открыть вкладку", systemImageName: "square.grid.2x2.fill")
    }
}
