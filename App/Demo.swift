#if DEBUG
import SwiftUI

/// Sample data for tests in a simulator. Starts with `-demo` in the launch arguments and is not
/// part of release builds.
@MainActor
enum Demo {
    nonisolated static func has(_ name: String) -> Bool { CommandLine.arguments.contains("-" + name) }

    static func start() {
        // `-trace` alone keeps the data of the start before.
        if has("demo") || has("trace") { Trace.start() }
        guard has("demo") else { return }
        let prefs = Prefs.shared
        prefs.welcomed = !has("welcome")
        prefs.version = AppInfo.version
        // `-pc` talks to tools/fake_pc.py.
        prefs.syncMode = has("pc") ? "live" : "off"
        prefs.pcHost = has("pc") ? "127.0.0.1" : ""
        prefs.pcCode = has("pc") ? "482153" : ""
        prefs.syncOnce = false
        prefs.pcStamp = ""
        prefs.awardsReady = false
        prefs.english = has("english")
        prefs.ownBackground = has("light") ? "light" : ""
        // Every test starts from the same data, whatever the previous one left.
        for key in ["timer.rest", "focus.state", "mind.end"] { UserDefaults.standard.removeObject(forKey: key) }
        let store = Store.shared
        store.reset(Set(Store.Part.allCases))
        store.markSent()
        Theme.shared.apply(profile: store.profile)
        guard !has("empty") else { return }
        profile(store)
        workouts(store)
        food(store)
        tasks(store)
        // The workout test needs something to train, whatever the day.
        if has("train"), store.planned(store.today).isRest { store.swapDay(store.today, to: store.active?.trainingDays.first?.index) }
        store.outside()
    }

    private static func profile(_ store: Store) {
        for (key, value) in ["sex": "m", "age": "27", "height": "181", "weight": "78", "goal": "mass", "activity": "mid", "autoMacros": "1", "track": "protein,kcal,carbs,fat,water"] { store.setProfile(key, value) }
        let today = store.today
        for back in stride(from: 90, through: 0, by: -3) { store.weights[today - back] = 75.2 + Double(90 - back) * 0.03 + Double(back * 7 % 5) * 0.12 }
        for (i, back) in [84, 56, 28, 2].enumerated() {
            let n = Double(i)
            store.measures[today - back] = ["waist": 84 - n * 0.6, "chest": 101 + n * 0.9, "bicepsL": 35.5 + n * 0.5, "bicepsR": 36 + n * 0.5, "thighL": 56 + n * 0.7]
        }
        Prefs.shared.goalWeight = 82
    }

    private static func workouts(_ store: Store) {
        let today = store.today
        for back in stride(from: 100, through: 1, by: -1) {
            let day = today - back
            let plan = store.planned(day)
            // A few days are missed, as in life.
            guard !plan.isRest, back % 17 != 5 else { continue }
            var log = WorkoutLog()
            var sets: [String: [SetEntry]] = [:]
            let begin = day.at(minutes: 18 * 60 + 10).timeIntervalSince1970
            var clock = begin
            for e in plan.exercises {
                let base = store.library[e.exId]?.kind == "base"
                let raw = (base ? 50.0 : 14.0) + Double(100 - back) * (base ? 0.3 : 0.07)
                let weight = (raw / 2.5).rounded() * 2.5
                let range = Strength.repRange(e.reps)
                var list: [SetEntry] = []
                for i in 0..<e.sets {
                    clock += 150
                    var s = SetEntry()
                    s.done = true
                    s.weight = range == nil ? 0 : weight
                    s.reps = range.map { max($0.lo, $0.hi - i) } ?? 1
                    s.at = clock
                    list.append(s)
                }
                sets[e.exId] = list
                log.done[e.exId] = e.sets
                if let range { store.strength.append(StrengthRecord(exId: e.exId, day: day, isMax: false, weight: weight, reps: range.hi)) }
            }
            var info = SessionInfo()
            info.start = begin
            info.end = clock + 120
            info.feel = 3 + back % 3
            store.sessions[day] = info
            store.logs[day] = log
            store.sets[day] = sets
            store.visits.insert(day)
        }
    }

    private static func food(_ store: Store) {
        let today = store.today
        let meals: [(Int, Int, Double)] = [(3, 510, 250), (40, 780, 300), (12, 800, 180), (75, 990, 200), (20, 1170, 220)]
        for back in 0..<21 {
            for (index, time, grams) in meals where back > 0 || time < 900 {
                let item = store.foodTable[(index + back * 5) % max(1, store.foodTable.count)]
                store.food[today - back, default: []].append(FoodEntry(time: Clock.text(time), name: "\(item.title) \(Int(grams)) \(L("г", "g"))", values: item.portion(grams)))
            }
            store.food[today - back, default: []].append(FoodEntry(time: "12:00", name: "", values: [60, 900, 90, 20, 8, 12, back == 0 ? 1250 : 2300]))
        }
        store.supplements = Array(SuppPreset.all.prefix(6).map(\.item))
        for back in 0..<20 {
            for (i, s) in store.supplements.enumerated() where back > 0 || i < 2 { store.suppTaken[today - back, default: [:]][s.id] = [0] }
        }
        if let first = store.supplements.first { store.stock[first.id] = 45 }
    }

    private static func tasks(_ store: Store) {
        let today = store.today
        let lists = [TaskList(name: L("Дом", "Home"), icon: "sf:house.fill", color: "#FF9F0A"), TaskList(name: L("Работа", "Work"), icon: "sf:briefcase.fill", color: "#0A84FF"), TaskList(name: L("Здоровье", "Health"), icon: "sf:heart.fill", color: "#FF375F")]
        for l in lists { store.saveList(l) }

        func add(_ title: String, _ icon: String, _ color: String, _ time: Int?, _ rule: RepeatRule = .once, from: Int = 0, list: Int? = nil, _ change: (inout TaskItem) -> Void = { _ in }) -> TaskItem {
            var t = TaskItem(title: title, on: today + from, rule: rule)
            t.icon = icon
            t.color = color
            t.time = time
            t.list = list.map { lists[$0].id }
            change(&t)
            store.saveTask(t, replacing: nil)
            return t
        }

        let habits = [
            add(L("Зарядка", "Morning exercise"), "sf:figure.run", "#FF9F0A", 450, .daily, from: -45, list: 2),
            add(L("Почитать 20 страниц", "Read 20 pages"), "sf:book.fill", "#BF5AF2", 1290, .daily, from: -45),
            add(L("Стакан воды", "Glass of water"), "💧", "#64D2FF", nil, .daily, from: -30, list: 2) { $0.goal = 6 },
            add(L("Растяжка", "Stretching"), "sf:figure.flexibility", "#30D158", nil, RepeatRule(.quota, n: 3), from: -45, list: 2),
            add(L("Планёрка", "Team meeting"), "sf:person.3.fill", "#0A84FF", 600, RepeatRule(.week, mask: 31), from: -45, list: 1) { $0.length = 30 },
        ]
        for back in 1...45 {
            for (i, t) in habits.enumerated() where t.falls(on: today - back) && (back * 7 + i * 3) % 9 > i % 3 { store.setTask(t.id, today - back, done: true) }
        }
        store.setTask(habits[0].id, today, done: true)
        store.stepTask(habits[2].id, today)
        store.stepTask(habits[2].id, today)
        _ = add(L("Отправить отчёт", "Send the report"), "sf:paperplane.fill", "#FF453A", 720, list: 1) { t in
            t.priority = .high
            t.note = L("Цифры за квартал — в общей папке.", "The quarter numbers are in the shared folder.")
            t.subtasks = [Subtask(title: L("Собрать цифры", "Collect the numbers")), Subtask(title: L("Проверить таблицу", "Check the sheet")), Subtask(title: L("Написать письмо", "Write the letter"))]
            t.alerts = [30, 0]
        }
        _ = add(L("Купить продукты", "Buy groceries"), "sf:cart.fill", "#30D158", 1110, list: 0) { $0.priority = .medium; $0.length = 40; $0.tags = [L("магазин", "shop")] }
        _ = add(L("Позвонить бабушке", "Call grandma"), "sf:phone.fill", "#FF6482", nil)
        _ = add(L("Оплатить интернет", "Pay for internet"), "sf:wifi", "#5E5CE6", nil, RepeatRule(.month), from: 2, list: 0)
        _ = add(L("Записаться к врачу", "Book a doctor"), "sf:cross.case.fill", "#FF375F", nil, from: -3, list: 2) { $0.carry = false }
        _ = add(L("День рождения друга", "Friend's birthday"), "🎂", "#FFD60A", 1080, RepeatRule(.year), from: 5)
        _ = add(L("Разобрать шкаф", "Tidy the wardrobe"), "sf:tshirt.fill", "#AC8E68", 840, from: 1, list: 0)
        for back in 0..<14 {
            var m = DayMood()
            m.mood = 2 + (back * 5 + 3) % 4
            m.energy = 2 + back % 4
            if back > 0 { store.setMood(today - back, m) }
            if back % 3 == 1 {
                store.setNote(today - back, L("Хороший день: успел всё, что планировал, и немного отдохнул.", "A good day: everything planned is done, and some rest too."))
                store.addMeditation(end: (today - back).at(minutes: 1320), seconds: 600)
            }
        }
    }
}
#endif
