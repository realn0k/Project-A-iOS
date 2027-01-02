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
        prefs.startTab = "today"
        for key in ["timer.rest", "focus.state", "mind.end", "startTab", "quietHours", "privateTasks"] { UserDefaults.standard.removeObject(forKey: key) }
        let store = Store.shared
        store.reset(Set(Store.Part.allCases))
        store.markSent()
        Theme.shared.apply(profile: store.profile)
        guard !has("empty") else { return }
        guard !has("wild") else { return wild(store) }
        profile(store)
        workouts(store)
        food(store)
        tasks(store)
        // The workout test needs something to train, whatever the day.
        if has("train"), store.planned(store.today).isRest { store.swapDay(store.today, to: store.active?.trainingDays.first?.index) }
        store.outside()
        if has("old") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { old(store) } }
    }

    /// Leaves what version 1 had, so that the next start is the first one after the update. Its
    /// computer is switched off.
    private static func old(_ store: Store) {
        store.flushNow()
        store.disk.delete("tasks_plus.txt")
        store.disk.finish()
        let d = UserDefaults.standard
        for key in ["app.version", "reminders.v2", "tabs.v2", "startTab.v2", "lastTab.v2", "ui.motion", "sync.mode", "updates.day"] { d.removeObject(forKey: key) }
        d.set(5, forKey: "startTab")
        d.set(2, forKey: "quietHours")
        d.set(true, forKey: "privateTasks")
        d.set(true, forKey: "ui.anim")
        d.set("192.168.77.77", forKey: "pc.host")
        d.set("482153", forKey: "pc.code")
        d.set(true, forKey: "sync.once")
    }

    /// What old versions, the computer and files edited by hand can leave behind. Written as files
    /// and read like at a normal start: nothing of it may stop the app.
    private static func wild(_ store: Store) {
        let today = store.today, disk = store.disk
        func b(_ text: String) -> String { Data(text.utf8).base64EncodedString() }
        func day(_ n: Int) -> String { (today + n).key }
        let long = String(repeating: "Очень длинное название без конца ", count: 15)

        var daily: [String] = [], plus: [String] = []
        /// A row as version 1 wrote it, and for some tasks the one of version 2 next to it.
        func task(_ id: String, _ from: Int, _ title: String, mask: Int = 127, until: Int? = nil, time: String = "-", icon: Int = 0, kind: Int = 0, more: ((inout TaskItem) -> Void)? = nil) {
            daily.append("T.\(id).\(day(from))\t10\t\(mask)|\(until.map(day) ?? "-")|\(time)|\(icon)|\(icon)|\(kind)|\(b(title))|\(icon % 2)")
            guard let more else { return }
            var t = TaskItem(title: title, on: today + from, rule: .daily)
            more(&t)
            plus.append("X.\(id).\(day(from))\t10\t\(Json.encode(TaskExtra(t)))")
        }
        task("v1a", -500, "Старая привычка", time: "07:30", icon: 3)
        task("v1b", -40, "По будням", mask: 31, time: "23:59", icon: 99)
        task("v1c", 0, "Разовая", until: 0)
        task("v1d", -5, "Забытая", until: -5, time: "00:00")
        task("v1e", -30, "Дневник", kind: 1)
        task("v1f", -30, "Медитация", kind: 2)
        task("v1g", -9, "", time: "25:99", icon: -4)
        task("old", -3650, "Десять лет назад", mask: 1)
        daily.append("T.far.0001-01-01\t10\t127|-|12:00|1|1|0|\(b("Две тысячи лет"))|0")
        daily.append("T.end.\(day(-60))\t10\t127|-|-|1|1|0|\(b("Закончилась"))|0")
        daily.append("T.end.\(day(-20))\t11\t-")
        task("w1", -20, long, time: "22:30") { $0.length = 9999; $0.goal = 99_999; $0.icon = "👨‍👩‍👧‍👦"; $0.note = long; $0.alerts = [0, 1440, -5, 525_600]; $0.nag = 1 }
        task("w2", -20, "Кружок") { $0.icon = "img:missing.jpg"; $0.color = "red"; $0.list = "gone"; $0.tags = ["", "метка", "метка", long] }
        task("w3", -20, "Пункты") { $0.icon = ""; $0.color = ""; $0.subtasks = [Subtask(id: "x", title: "Первый"), Subtask(id: "x", title: "Тот же номер"), Subtask(id: "", title: "")] }
        task("w4", -20, "Три раза в неделю") { $0.rule = RepeatRule(.quota, n: 30); $0.icon = "sf:" + "not.a.symbol" }
        task("w5", -20, "Раз в сто дней") { $0.rule = RepeatRule(.days, n: 100_000); $0.icon = "img:%%%" }
        task("w6", -33, "31 число") { $0.rule = RepeatRule(.month, n: 1); $0.time = 1439; $0.length = 600 }
        task("w7", 3, "Ещё не началась") { $0.rule = RepeatRule(.week, n: 2, mask: 0) }
        for back in 0..<40 {
            let d = day(-back)
            daily.append("D.\(d).v1a\t20\t\(back % 5 == 0 ? 0 : 1)")
            if back % 3 == 0 { daily.append("M.\(d).\(back)\t20\t\(back * 3000)") }
            plus.append("R.\(d)\t20\t{\"m\":\(back % 9 - 1),\"e\":99}")
            let at = back % 2 == 0 ? "-5" : "99999999999999"
            plus.append("S.\(d).w1\t20\t{\"c\":\(back * 7000),\"f\":\(back * 9000),\"t\":\(at)}")
        }
        daily += ["J.\(day(-1))\t20\t\(b(long))", "J.\(day(0))\t20\t###", "broken", "", "\t\t\t", "D..\t1\t1", "T.x\t1\t1"]
        plus += ["L.l1\t10\t{\"i\":\"l1\",\"n\":\"\",\"g\":\"\",\"c\":\"\",\"o\":0}", "L.l2\t10\t{\"i\":\"l2\",\"n\":\"\(long)\",\"g\":\"🏠\",\"c\":\"#12\",\"o\":-1e300}", "L.l3\t10\t{}"]
        plus += ["O.v1a\t10\t1e300", "O.w1\t10\tx", "P.p1\t10\t{}", "X.v1b.\(day(-40))\t10\t{\"icon\":1}"]

        var food: [String] = []
        for back in 0..<12 {
            let time = ["", "8:00", "99:99"][back % 3], name = back % 2 == 0 ? "" : long
            food.append("\(day(-back))\tsame\t\(time)\t\(name)\t999999999999\t-5\t1e9\tx\t\t0.0001\t100000")
        }
        let picture = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
        var files: [String: [String]] = ["daily.txt": daily, "tasks_plus.txt": plus, "food.txt": food]
        files["profile.txt"] = ["track=-", "height=0", "weight=0", "age=x", "sex=", "goal=?", "goal.kcal=-1", "goal.water=0", "activeProgram=77", "theme=?", "theme.accent=zzz",
                                "workoutTime=99:99", "remindNutrTimes=,,;", "remindNutrKeys=-", "proteinPerKg=-3", "customPerKg=1", "bar=0"]
        files["weight.txt"] = ["\(day(-9))\t0", "\(day(-8))\t0.1", "\(day(-2))\t99999", "\(day(5))\t70", "x\ty"]
        files["measures.txt"] = ["\(day(-5))\twaist\t0", "\(day(-4))\twaist\t-80", "\(day(-4))\tnose\t12"]
        files["visits.txt"] = ["0001-01-01", day(-1), day(-1), day(0), day(40), "2026-02-30"]
        files["programs.txt"] = ["P\tmine\t", "D\t0\t\t", "E\t0\tgone\t0\t\t", "E\t0\tmy_1\t99\t0\t", "E\t0\tmy_1\t3\tдо отказа\t", "E\t0\tmy_2\t3\t30–45 с\t", "D\t1\tОтдых", "P\tmine\tВторая с тем же номером", "P\tempty\tБез дней"]
        files["custom_exercises.txt"] = ["my_1\tСвоё с картинкой\tГрудь\tГрудные\tТрицепс\t0\tbase\tГантели\tЗачем\tРаз|Два\timg:\(picture)\t2",
                                         "my_2\tСвоё с эмодзи\tНет такой\t\t\t9\t?\t\t\t\t🏋️‍♂️\t99", "my_3\t\t\t\t\t\t\t\t\t\timg:???\t", "short"]
        files["workouts.txt"] = ["\(day(0))\t0\tmy_1:99,gone:0\tgone,gone\tmy_2", "\(day(-1))\t-2\t\t\t", "\(day(-2))\t6\tmy_2:-4\t\t"]
        files["sets.txt"] = ["\(day(0))\tmy_1\t[{\"i\":\"a\",\"w\":0,\"r\":0,\"d\":true},{\"i\":\"a\",\"w\":1e9,\"r\":99999,\"d\":true,\"t\":1e15},{\"i\":\"c\",\"k\":\"?\"}]",
                             "\(day(-1))\tgone\t[{\"i\":\"a\",\"w\":50,\"r\":5,\"d\":true}]", "\(day(-1))\tmy_2\t[]"]
        files["sessions.txt"] = ["\(day(0))\t{\"s\":5,\"f\":99,\"o\":[\"gone\",\"my_1\",\"my_1\"],\"g\":[[],[\"my_1\"],[\"gone\",\"my_2\"]]}", "\(day(-1))\t{\"s\":1e300,\"e\":-1,\"f\":-3}"]
        files["strength.txt"] = ["same\tmy_1\t\(day(-3))\tW\t0\t0", "same\tmy_1\t\(day(-2))\tM\t100000\t1", "same\tgone\t\(day(3))\tW\t50\t99999"]
        files["foods.txt"] = ["{\"i\":\"a\",\"n\":\"\",\"v\":[]}", "{\"i\":\"a\",\"n\":\"Каша\",\"v\":[1e300,-1],\"s\":0}", "{}"]
        files["supplements.txt"] = ["id=a\tname=Креатин\tdose=0\ttimes=,,\tdays=?\tmask=0\tstart=0001-01-01\tcourse=1\tbreak=99999\tloadDays=99999\tloadDose=5\tloadTimes=99\ticon=\tcolor=",
                                    "id=a\tname=Тот же номер\ttimes=08:00,08:00,08:00", "id=b\tname=\(long)\tcourse=-3\tstart=\(day(30))\tnutr=1e9,,x\tmode=day\ticon=img:missing.png"]
        files["supp_log.txt"] = ["\(day(0))\ta\t99", "\(day(0))\tgone\t0", "\(day(-1))\ta\t-1"]
        files["supp_stock.txt"] = ["a\t-5", "gone\t1e9"]
        for (name, lines) in files { disk.write(name, lines) }
        disk.finish()
        store.load()
        store.newDay()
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
