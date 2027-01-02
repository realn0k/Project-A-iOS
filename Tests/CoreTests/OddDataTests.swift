import XCTest
@testable import ProjectACore

/// The same numbers on every run.
private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

/// Files may be damaged, old or made elsewhere. Whatever they hold, reading them must not stop the
/// app: it would stop at every start, and the owner could not get in any more.
final class OddDataTests: XCTestCase {
    private let today = Day(key: "2026-05-13")!

    private func b64(_ text: String) -> String { Data(text.utf8).base64EncodedString() }

    /// One good line of every kind.
    private var good: [String: [String]] {
        var task = TaskItem(title: "Вода", on: today - 9, rule: RepeatRule(.days, n: 2))
        task.time = 600; task.length = 45; task.goal = 6; task.alerts = [0, 30]; task.nag = 15
        task.subtasks = [Subtask(id: "s1", title: "Раз")]
        var state = TaskState()
        state.count = 2; state.subs = ["s1"]; state.focus = 90; state.at = 1_778_000_000
        var mood = DayMood()
        mood.mood = 4; mood.energy = 2; mood.tags = ["сон"]
        var set = SetEntry()
        set.weight = 60; set.reps = 8; set.done = true; set.at = 1_778_000_000
        var session = SessionInfo()
        session.start = 1_778_000_000; session.end = 1_778_003_600; session.feel = 4; session.order = ["bench"]
        var supp = Supplement()
        supp.id = "c1"; supp.name = "Креатин"; supp.start = today - 20; supp.courseWeeks = 4; supp.breakWeeks = 1
        supp.loadDays = 3; supp.loadDose = 20; supp.loadTimes = 4; supp.nutr = [1, 2, 3, 4, 5, 6, 7]
        let list = TaskList(name: "Дом", icon: "sf:house.fill", color: "#FF9F0A")
        return [
            "daily.txt": [
                "T.a.2026-05-01\t10\t127|-|08:30|0|1|0|\(b64("Зарядка"))|1", "T.a.2026-05-08\t12\t31|2026-06-01|09:00|3|2|0|\(b64("Зарядка"))|0",
                "T.b.2026-05-04\t11\t\(TaskBook.encode(task))", "T.c.2026-05-02\t11\t127|2026-05-02|-|5|3|0|\(b64("Разово"))|0", "T.a.2026-05-12\t13\t-",
                "T.j.2026-05-01\t10\t127|-|21:00|7|4|1|\(b64("Дневник"))|0", "T.m.2026-05-01\t10\t127|-|-|4|5|2|\(b64("Тишина"))|0",
                "D.2026-05-07.a\t20\t1", "D.2026-05-08.b\t21\t1", "J.2026-05-07\t22\t\(b64("Запись"))", "M.2026-05-07.1778000000000\t23\t600",
            ],
            "tasks_plus.txt": [
                "X.b.2026-05-04\t11\t\(Json.encode(TaskExtra(task)))", "S.2026-05-08.b\t12\t\(Json.encode(state))", "O.a\t13\t2",
                "L.l1\t14\t\(Json.encode(list))", "R.2026-05-07\t15\t\(Json.encode(mood))", "P.p1\t16\t\(Json.encode(TaskTemplate(task)))",
            ],
            "programs.txt": ["P\tx\tСвоя\tО чём\tmass\tbeginner\tgym", "D\t0\tГрудь\tГрудь и трицепс\tГрудные|Трицепс\tРаз|Два", "E\t0\tbench\t4\t6–8\tНе спеши"],
            "workouts.txt": ["2026-05-13\t2\tbench:4,squat:3\tplank\tcrunch,neck"],
            "strength.txt": ["r1\tbench\t2026-05-01\tW\t60\t8", "r2\tsquat\t2026-05-02\tM\t100"],
            "sets.txt": ["2026-05-13\tbench\t\(Json.encode([set]))"],
            "sessions.txt": ["2026-05-13\t\(Json.encode(session))"],
            "food.txt": ["2026-05-13\tabc\t08:30\tТворог\t18\t79\t1.8\t0.2\t0\t0\t0"],
            "foods.txt": [Json.encode(FoodItem(name: "Каша", values: [3, 90, 15, 2, 1, 1, 0]))],
            "supplements.txt": [supp.line],
            "profile.txt": ["weight=80", "height=180", "age=30", "sex=m", "goal=mass", "autoMacros=1", "goal.kcal=2500", "proteinPerKg=2", "customPerKg=1", "dietPace=1", "track=protein,water"],
            "visits.txt": ["2026-05-13", "2026-05-11", "2026-05-04"],
            "custom_exercises.txt": ["my_1\tМоё\tГрудь\tГрудные\tТрицепс\t0\tbase\tГантели\tЗачем\tРаз|Два\tsym:star:#0A84FF\t2"],
        ]
    }

    /// Goes through everything the app counts from these files when it starts and when its tabs open.
    private func useAll(_ files: [String: [String]]) {
        var book = TaskBook(base: files["daily.txt"] ?? [], plus: files["tasks_plus.txt"] ?? [])
        for item in book.overview() {
            _ = (book.streak(item.id, today: today), book.currentStreak(item.id, today: today), book.totals(item.id, from: today - 30, to: today, today: today))
            _ = (item.rule.text, item.alertMinutes, book.isEnded(item.id, today: today), item.time.map { Clock.text($0 + (item.length ?? 0)) })
            _ = (TaskPalette.legacy(color: item.color), Fmt.duration(minutes: item.length ?? 0), item.carried + 1)
            book.add(1, to: item, today)
            book.toggle(item, today)
            book.addFocus(60, item.id, today)
        }
        for back in -8...8 {
            let day = today + back
            _ = (book.tasks(on: day).map { book.fraction($0, day) }, book.progress(day), book.note(day))
        }
        _ = (book.perfectStreak(today: today), book.allTags, book.search("за"), book.sessions.values.reduce(0) { $0 + $1.reduce(0, +) })
        var settings = ReminderSettings()
        settings.morning = true; settings.evening = true; settings.weekly = true; settings.journal = true; settings.weigh = true; settings.untimed = 540; settings.quiet = true
        var planner = ReminderPlanner(settings: settings, book: book, now: today.at(minutes: 500))

        let programs = TrainingProgram.parse(files["programs.txt"] ?? [])
        let records = StrengthRecord.parse(files["strength.txt"] ?? [])
        for p in programs {
            _ = (p.weeklySets, p.facts, Rater.rate(p, library: [:]).score, TrainingProgram.lines([p]))
            for e in p.days.flatMap(\.exercises) { _ = (Strength.target(last: records.last, plan: e, exercise: nil), Strength.time(e.reps), e.sets * 200) }
        }
        for r in records { _ = (r.oneRepMax, r.line, Strength.warmup(to: r.weight), Strength.plates(total: r.weight, bar: 20, available: [25, 20, 10, 2.5, 1.25])) }
        let logs = WorkoutLog.parse(files["workouts.txt"] ?? [])
        for log in logs.values { for n in log.done.values { XCTAssertTrue((1...100).contains(n)) } }
        _ = WorkoutLog.lines(logs)
        var tonnage = 0.0
        for line in files["sets.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count == 3, let list = Json.decode([SetEntry].self, p[2]) { tonnage += VolumeStats.volume(["x": list]) }
        }
        for line in files["sessions.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count == 2, let s = Json.decode(SessionInfo.self, p[1]) { _ = Fmt.duration(minutes: s.minutes ?? 0) }
        }

        let food = FoodEntry.parse(files["food.txt"] ?? [])
        _ = (FoodEntry.lines(food), food.values.flatMap { $0 }.map(\.energy).map(Fmt.whole))
        for line in files["foods.txt"] ?? [] { _ = Json.decode(FoodItem.self, line).map { $0.portion(150).map { Fmt.num($0) } } }
        let supplements = (files["supplements.txt"] ?? []).compactMap(Supplement.parse)
        planner.intakes = { day in supplements.map { ReminderPlanner.Intake(supplement: $0, plan: SuppPlan.make($0, on: day, isTraining: true), taken: []) } }
        let profile = Profile.parse(files["profile.txt"] ?? [])
        let norms = Norms(profile: profile, trainingDays: programs.first?.daysPerWeek)
        for m in Metric.allCases { _ = Fmt.whole(norms.goal(m)) }
        _ = (Metric.list(profile["track"] ?? ""), BodyStats.bmi(weight: norms.weight, height: norms.number("height")))
        let visits = Set((files["visits.txt"] ?? []).compactMap { Day(key: $0) })
        _ = (VisitStats.weekStreak(visits, perWeek: 2, today: today), VisitStats.byWeek(visits, weeks: 12, today: today), VisitStats.byMonth(visits, year: 2026))
        _ = LibraryExercise.parse(files["custom_exercises.txt"] ?? [], custom: true).map(\.customLine)
        var facts = Awards.Facts()
        facts.tonnage = tonnage
        _ = Awards.all(facts)
        _ = planner.plan()
        _ = Backup.parse(Backup.full(files: files, app: "2", device: "iPhone", created: "x"))?.summary
    }

    func testGoodLinesAreRead() {
        useAll(good)
        XCTAssertEqual(TaskBook(base: good["daily.txt"]!, plus: good["tasks_plus.txt"]!).overview().count, 5)
    }

    /// Takes good lines and puts something wrong into them.
    func testDamagedFiles() {
        let odd = ["", "-", "0", "-1", "1", "7", "99", "9223372036854775807", "-9223372036854775808", "99999999999999999999", "1e308", "-1e308", "nan", "inf", "0.00001", "2026-02-30",
                   "0000-01-01", "0001-01-01", "1970-01-01", "9999-12-31", "24:00", "-5:00", "{}", "[]", "null", "\"", "|", ":", ",", "=", ".", "\u{0}", "😀", "ё", "img:", "sf:", "true"]
        let breaks = CharacterSet(charactersIn: "\t|:,=.{}[]\"")
        var dice = Dice(state: 2026)
        let source = good
        let names = source.keys.sorted()
        for _ in 0..<2500 {
            var files = source
            for _ in 0..<Int.random(in: 1...3, using: &dice) {
                let name = names.randomElement(using: &dice)!
                var lines = files[name]!
                let i = Int.random(in: 0..<lines.count, using: &dice)
                var line = lines[i]
                switch Int.random(in: 0..<10, using: &dice) {
                case 0: line = String(line.prefix(Int.random(in: 0...line.count, using: &dice)))
                case 1: line += odd.randomElement(using: &dice)!
                case 2: lines.append(line)
                default:
                    // One value between two marks becomes another one.
                    var parts: [(from: String.Index, to: String.Index)] = [], start = line.startIndex
                    for j in line.indices where line[j].unicodeScalars.allSatisfy(breaks.contains) {
                        if start < j { parts.append((start, j)) }
                        start = line.index(after: j)
                    }
                    if start < line.endIndex { parts.append((start, line.endIndex)) }
                    if let p = parts.randomElement(using: &dice) { line.replaceSubrange(p.from..<p.to, with: odd.randomElement(using: &dice)!) }
                }
                lines[i] = line
                files[name] = lines
            }
            useAll(files)
        }
    }

    /// Foundation itself stops the app on these.
    func testControlCharactersInJson() {
        for bad in ["{\"\u{0}c\":1}", "{\"c\u{1}\":1}", "{\"c\":\"\u{2}\"}"] { XCTAssertNil(Json.decode(TaskState.self, bad)) }
        XCTAssertEqual(Json.decode(TaskState.self, "{\"c\":3}")?.count, 3)
        let list = TaskList(name: "Две\nстроки\u{1}", icon: "", color: "")
        XCTAssertEqual(Json.decode(TaskList.self, Json.encode(list)), list, "what the app writes must be read again")
    }

    /// The largest numbers in every field of the files in JSON.
    func testHugeNumbers() {
        for n in ["9223372036854775807", "-9223372036854775808", "1e300", "0", "-7"] {
            var files = good
            for (name, lines) in files {
                files[name] = lines.map { line in
                    guard let brace = line.firstIndex(where: { "{[".contains($0) }) else { return line }
                    let head = line[..<brace], body = String(line[brace...])
                    return head + body.replacingOccurrences(of: ":-?[0-9.]+([,}])", with: ":\(n)$1", options: .regularExpression)
                }
            }
            files["strength.txt"] = ["r1\tbench\t2026-05-01\tW\t\(n)\t\(n)"]
            files["workouts.txt"] = ["2026-05-13\t\(n)\tbench:\(n)\t\t"]
            files["programs.txt"] = ["P\tx\tСвоя", "D\t0\tA\tB", "E\t0\tbench\t\(n)\t\(n)–\(n)\t", "E\t0\tplank\t3\t\(n) с\t", "E\t0\trun\t\(n)\t\(n) мин\t"]
            files["supplements.txt"] = ["id=a\tname=b\tdose=\(n)\tcourse=\(n)\tbreak=\(n)\tloadDays=\(n)\tloadDose=\(n)\tloadTimes=\(n)\tmask=\(n)\tnutr=\(n),\(n)"]
            files["profile.txt"] = ["weight", "height", "age", "goal.kcal", "goal.water", "proteinPerKg", "dietPace"].map { "\($0)=\(n)" } + ["customPerKg=1"]
            useAll(files)
        }
    }

    /// A wrong year must not make the app count for minutes.
    func testAncientDates() {
        let start = Date()
        var daily: [String] = []
        for i in 0..<20 { daily.append("T.t\(i).000\(i % 9)-01-01\t10\t127|-|08:30|0|1|0|\(b64("Дело"))|0") }
        useAll(["daily.txt": daily, "visits.txt": ["0001-01-01", "2026-05-13"]])
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }
}
