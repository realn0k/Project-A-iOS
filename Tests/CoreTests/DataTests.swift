import XCTest
@testable import ProjectACore

private func d(_ key: String) -> Day { Day(key: key)! }

private enum Files {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static func lines(_ name: String) -> [String] {
        let text = (try? String(contentsOf: root.appendingPathComponent("Resources/\(name)"), encoding: .utf8)) ?? ""
        return Lines.split(text)
    }
    static let library = Dictionary(uniqueKeysWithValues: LibraryExercise.parse(lines("library.txt")).map { ($0.id, $0) })
}

final class TrainingTests: XCTestCase {
    func testBuiltInData() {
        XCTAssertEqual(Files.library.count, 137)
        let catalog = TrainingProgram.parse(Files.lines("catalog.txt"))
        XCTAssertEqual(catalog.count, 41)
        for p in catalog {
            XCTAssertEqual(p.days.count, 7)
            for e in p.days.flatMap(\.exercises) { XCTAssertNotNil(Files.library[e.exId], "\(p.id) \(e.exId)") }
        }
        XCTAssertEqual(TrainingProgram.parse(Files.lines("default_program.txt")).first?.daysPerWeek, 5)
        for id in Files.library.keys { XCTAssertNotNil(English.exercises[id], id) }
        for e in Files.library.values { XCTAssertNotNil(English.equipment[e.equipment], e.equipment) }
    }

    func testProgramRoundTrip() {
        let all = TrainingProgram.parse(Files.lines("catalog.txt"))
        XCTAssertEqual(TrainingProgram.parse(TrainingProgram.lines(all)), all)
    }

    /// Everything the app itself brings has an English text, generated programs included.
    func testEnglishTexts() {
        English.source = { Files.lines("english.txt") }
        Lang.english = true
        defer { Lang.english = false; English.source = { [] } }
        XCTAssertEqual(Supplement.unitTitle("порц.", 1), "serving")
        XCTAssertEqual(Supplement.unitTitle("порц.", 2), "servings")
        func check(_ texts: [String], _ place: String) {
            for t in texts { XCTAssertNil(t.range(of: "[а-яА-ЯёЁ]", options: .regularExpression), "\(place): \(t)") }
        }
        var programs = TrainingProgram.parse(Files.lines("catalog.txt")) + TrainingProgram.parse(Files.lines("default_program.txt"))
        for goal in TrainingProgram.goals {
            for place in ["gym", "home"] {
                for sex in ["m", "f"] {
                    for (n, age) in [(2, 16), (3, 30), (4, 50), (5, 30), (6, 30)] {
                        var q = Questionnaire()
                        q.goal = goal; q.place = place; q.sex = sex; q.age = age
                        q.weekdays = Array(0..<n)
                        programs += Generator.make(q, library: Files.library)
                    }
                }
            }
        }
        for p in programs {
            check([p.title, p.aboutText, p.facts], p.id)
            for day in p.days {
                check([day.shortTitle, day.focusTitle] + day.noteList, p.id)
                for e in day.exercises { check([e.repsText, e.noteText], "\(p.id) \(e.exId)") }
            }
        }
        for e in Files.library.values { check([e.title, e.equipmentTitle, e.purposeText, e.levelTitle] + e.tipList, e.id) }
        // The user's own words stay as they are.
        XCTAssertEqual(English.text("Мой комплекс"), "Мой комплекс")
    }

    func testCustomExercise() {
        var e = LibraryExercise(id: "my_1", name: "Моё", group: "Грудь")
        e.primary = ["Грудные"]
        e.kind = "base"
        e.equipment = "Гантели"
        e.purpose = "Зачем"
        e.tips = ["Раз", "Два"]
        e.icon = "sym:star:#0A84FF"
        e.level = 3
        let back = LibraryExercise.parse([e.customLine], custom: true).first
        XCTAssertEqual(back?.icon, e.icon)
        XCTAssertEqual(back?.tips, e.tips)
        XCTAssertEqual(back?.level, 3)
        XCTAssertEqual(back?.purpose, "Зачем")
        XCTAssertEqual(back?.pattern, "custom")
        // A short row of the computer, and a picture instead of a symbol.
        let short = LibraryExercise.parse(["my_2\tТяга\t\tБицепс\t\t1", "bench\tЧужое\tГрудь\t\t\t0"], custom: true)
        XCTAssertEqual(short.count, 1)
        XCTAssertEqual(short.first?.group, "Руки")
        XCTAssertEqual(short.first?.kind, "base")
        e.icon = "img:iVBORw0KGgo="
        XCTAssertEqual(LibraryExercise.parse([e.customLine], custom: true).first?.icon, "img:iVBORw0KGgo=")
    }

    func testWorkoutLog() {
        let logs = WorkoutLog.parse(["2026-05-13\t2\tbench:4,squat:3\tplank\tcrunch,neck", "2026-05-14\t-1\t\t\t"])
        XCTAssertEqual(logs[d("2026-05-13")]?.done, ["bench": 4, "squat": 3])
        XCTAssertEqual(WorkoutLog.lines(logs), ["2026-05-13\t2\tbench:4,squat:3\tplank\tcrunch,neck"])
        // A day swapped for rest, and a tick without the number of sets.
        let more = WorkoutLog.parse(["2026-05-15\t-2\t\t\t", "2026-05-16\t9\tbench\t\t"])
        XCTAssertEqual(more[d("2026-05-15")]?.day, WorkoutLog.rest)
        XCTAssertEqual(more[d("2026-05-16")]?.day, -1)
        XCTAssertEqual(more[d("2026-05-16")]?.done, ["bench": 3])
        XCTAssertEqual(WorkoutLog.lines(more), ["2026-05-15\t-2\t\t\t", "2026-05-16\t-1\tbench:3\t\t"])
    }

    func testStrength() {
        XCTAssertEqual(Strength.oneRepMax(weight: 100, reps: 1), 100)
        XCTAssertEqual(Strength.oneRepMax(weight: 100, reps: 5), 114.6, accuracy: 0.5)
        XCTAssertEqual(Strength.repRange("8–10")?.hi, 10)
        XCTAssertNil(Strength.repRange("30–45 с"))
        XCTAssertNil(Strength.repRange("15–20 мин"))
        let bench = Files.library["bench"]
        let plan = PlanExercise(exId: "bench", sets: 4, reps: "6–8")
        let top = StrengthRecord(exId: "bench", day: d("2026-05-01"), isMax: false, weight: 60, reps: 8)
        XCTAssertEqual(Strength.target(last: top, plan: plan, exercise: bench)?.weight, 62.5)
        let mid = StrengthRecord(exId: "bench", day: d("2026-05-01"), isMax: false, weight: 60, reps: 7)
        XCTAssertEqual(Strength.target(last: mid, plan: plan, exercise: bench)?.reps, 8)
        let low = StrengthRecord(exId: "bench", day: d("2026-05-01"), isMax: false, weight: 60, reps: 3)
        XCTAssertEqual(Strength.target(last: low, plan: plan, exercise: bench)?.mood, .down)
        XCTAssertEqual(Strength.repRange("до отказа")?.hi, 0)
        XCTAssertEqual(Strength.step(Files.library["squat"]), 5)
        XCTAssertEqual(Strength.step(Files.library["bench"]), 2.5)
        let free = StrengthRecord(exId: "pullup", day: d("2026-05-01"), isMax: false, weight: 0, reps: 9)
        XCTAssertEqual(Strength.target(last: free, plan: PlanExercise(exId: "pullup", sets: 3, reps: "до отказа"), exercise: Files.library["pullup"])?.text, "свой вес × 10–11")
        XCTAssertNil(Strength.target(last: free, plan: PlanExercise(exId: "plank", sets: 3, reps: "30–45 с"), exercise: Files.library["plank"]))
        let r = Strength.plates(total: 102.5, bar: 20, available: [25, 20, 15, 10, 5, 2.5, 1.25])
        XCTAssertEqual(r.plates, [25, 15, 1.25])
        XCTAssertEqual(r.missing, 0)
        XCTAssertEqual(Strength.warmup(to: 100).map(\.weight), [20, 50, 70, 85])
    }

    func testMuscleGroups() {
        for e in Files.library.values where e.group != "Кардио" && e.group != "Шея" {
            for m in e.primary { XCTAssertNotEqual(Muscles.group(of: m), "Кардио", "\(e.id) \(m)") }
        }
        XCTAssertEqual(Muscles.group(of: "Бицепс бедра"), "Ноги")
        XCTAssertEqual(Muscles.group(of: "Плечевая"), "Руки")
        XCTAssertEqual(Muscles.group(of: "Средние дельты"), "Плечи")
        XCTAssertEqual(Muscles.group(of: "Мышцы шеи"), "Шея")
    }

    func testGeneratorAndRater() {
        for n in 2...6 {
            for goal in TrainingProgram.goals {
                for level in TrainingProgram.levels {
                    for (sex, place) in [("m", "gym"), ("f", "gym"), ("m", "home")] {
                        var q = Questionnaire()
                        q.goal = goal; q.level = level; q.sex = sex; q.place = place
                        q.weekdays = Array([0, 2, 4, 5, 1, 3].prefix(n))
                        let list = Generator.make(q, library: Files.library)
                        XCTAssertEqual(list.count, place == "gym" ? 3 : 1)
                        var best = 0.0
                        for p in list {
                            XCTAssertEqual(p.daysPerWeek, n)
                            for day in p.trainingDays {
                                XCTAssertGreaterThanOrEqual(day.exercises.count, 4, "\(p.name) \(day.focus)")
                                XCTAssertEqual(Set(day.exercises.map(\.exId)).count, day.exercises.count)
                                for e in day.exercises { XCTAssertNotNil(Files.library[e.exId], e.exId) }
                            }
                            let s = Rater.rate(p, library: Files.library)
                            XCTAssertTrue((0...10).contains(s.score))
                            best = max(best, s.score)
                        }
                        // A program for a gym has to be a good one. Six heavy days leave too little rest, and at
                        // home there is no weight to add: the rating says so.
                        XCTAssertGreaterThanOrEqual(best, place == "home" ? 2 : n == 6 ? 4.5 : 6, "\(n) \(goal) \(level) \(sex) \(place): \(list.map { Rater.rate($0, library: Files.library).score })")
                    }
                }
            }
        }
        let empty = Rater.rate(TrainingProgram(name: "x"), library: Files.library)
        XCTAssertEqual(empty.score, 0)
        XCTAssertEqual(empty.tips.count, 1)
    }

    func testGoalAndLevelMayBeEmpty() {
        let p = TrainingProgram.parse(["P\tx\tИмя\tТекст\t\t\tgym", "P\ty\tИмя"])
        XCTAssertEqual(p.map(\.goal), ["", ""])
        XCTAssertEqual(p.map(\.level), ["", ""])
        XCTAssertEqual(TrainingProgram.lines(p).first, "P\tx\tИмя\tТекст\t\t\tgym")
        XCTAssertEqual(p[0].facts, "Зал")
        XCTAssertEqual(TrainingProgram.goalTitle(""), "—")
        // The profile of the user decides then.
        let s = Rater.rate(p[0], library: Files.library, goal: "strength", level: "advanced")
        XCTAssertEqual([s.goal, s.level], ["strength", "advanced"])
    }

    func testVisits() {
        let today = d("2026-05-13")
        let visits: Set<Day> = [today, today - 2, today - 7, today - 8, today - 9, today - 14, today - 15]
        XCTAssertEqual(VisitStats.weekStreak(visits, perWeek: 2, today: today).current, 3)
        XCTAssertEqual(VisitStats.byWeek(visits, weeks: 3, today: today).map(\.count), [2, 3, 2])
        XCTAssertEqual(VisitStats.byMonth(visits, year: 2026)[4], 5)
    }
}

final class FoodTests: XCTestCase {
    func testFoodLines() {
        let line = "2026-05-13\tabc\t08:30\tТворог\t18\t79\t1.8\t0.2\t0\t0\t0"
        let zero = "2026-05-13\tx\t—\tВода без газа\t0\t0\t0\t0\t0\t0\t0"
        let food = FoodEntry.parse([line, zero, "bad"])
        XCTAssertEqual(food[d("2026-05-13")]?.count, 2)
        XCTAssertEqual(FoodEntry.lines(food), [line, zero])
        let foods = FoodItem.parse(Files.lines("foods.txt"))
        XCTAssertGreaterThan(foods.count, 200)
        XCTAssertEqual(foods.first { $0.name == "Банан" }?.portion(200)[1], 178)
    }

    func testNorms() {
        var n = Norms(profile: ["weight": "80", "height": "180", "age": "30", "sex": "m", "goal": "mass", "autoMacros": "1", "activity": "low"], trainingDays: 4)
        XCTAssertEqual(n.bmr, 1780)
        XCTAssertEqual(n.goal(.protein), 144)
        XCTAssertEqual(n.goal(.water), 2650)
        XCTAssertEqual(n.goal(.kcal), 2820)
        XCTAssertGreaterThan(n.goal(.carbs), 200)
        n.profile["goal.kcal"] = "2000"
        XCTAssertEqual(n.goal(.kcal), 2000)
        XCTAssertEqual(n.goal(.sugar), 50)
        XCTAssertEqual(Norms(profile: [:], trainingDays: nil).goal(.protein), 0)
    }

    func testSupplements() {
        var s = Supplement()
        s.id = "s1"; s.name = "Креатин"; s.start = d("2026-05-01"); s.courseWeeks = 1; s.breakWeeks = 1
        s.loadDays = 2; s.loadDose = 20; s.loadTimes = 4; s.nutr = [24, 120, 3, 2, 0, 2, 0]
        let back = Supplement.parse(s.line)
        XCTAssertEqual(back, s)
        XCTAssertTrue(SuppPlan.make(s, on: d("2026-05-02"), isTraining: false).loading)
        XCTAssertEqual(SuppPlan.make(s, on: d("2026-05-02"), isTraining: false).times.count, 4)
        XCTAssertTrue(SuppPlan.make(s, on: d("2026-05-07"), isTraining: false).scheduled)
        XCTAssertFalse(SuppPlan.make(s, on: d("2026-05-08"), isTraining: false).scheduled)
        XCTAssertTrue(SuppPlan.make(s, on: d("2026-05-15"), isTraining: false).scheduled)
        XCTAssertFalse(SuppPlan.make(s, on: d("2026-04-30"), isTraining: false).scheduled)
        s.courseWeeks = 0; s.loadDays = 0; s.days = "training"
        XCTAssertFalse(SuppPlan.make(s, on: d("2026-05-15"), isTraining: false).scheduled)
        XCTAssertTrue(SuppPlan.make(s, on: d("2026-05-15"), isTraining: true).scheduled)
        XCTAssertFalse(SuppPreset.all.contains { Supplement.parse($0.item.line) == nil })
    }

    func testBody() {
        XCTAssertEqual(BodyStats.bmi(weight: 80, height: 180)!, 24.69, accuracy: 0.01)
        XCTAssertEqual(BodyStats.fat(sex: "m", height: 180, waist: 85, neck: 38, hips: 0)!, 16, accuracy: 1.5)
        XCTAssertNil(BodyStats.fat(sex: "m", height: 180, waist: 30, neck: 38, hips: 0))
        let today = d("2026-05-13")
        let line = (0..<5).map { (today - $0 * 7, 80.0 + Double($0) * 0.5) }
        XCTAssertEqual(BodyStats.trend(line, days: 60, today: today)!, -0.5, accuracy: 0.001)
    }
}

final class BackupTests: XCTestCase {
    func testBundle() {
        let files = ["visits.txt": ["2026-05-13"], "daily.txt": ["J.2026-05-13\t1\tabc", "D.2026-05-13.x\t1\t1"], "tasks_plus.txt": ["O.x\t1\t0"]]
        let pc = Backup.forComputer(files: files, changed: ["visits.txt", "tasks_plus.txt"], profileKeys: ["weight"], auto: true,
                                    app: "2.0.0", device: "iPhone", created: "2026-05-13 10:00", shareJournal: false)
        let parsed = Backup.parse(pc)
        XCTAssertEqual(parsed?.meta["source"], "iphone")
        XCTAssertEqual(parsed?.meta["changed"], "visits.txt")
        XCTAssertEqual(parsed?.files["daily.txt"], ["D.2026-05-13.x\t1\t1"])
        XCTAssertEqual(parsed?.files.count, Backup.shared.count)
        XCTAssertNil(parsed?.files["tasks_plus.txt"])
        let full = Backup.parse(Backup.full(files: files, app: "2.0.0", device: "iPhone", created: "2026-05-13 10:00"))
        XCTAssertEqual(full?.files["tasks_plus.txt"], ["O.x\t1\t0"])
        XCTAssertEqual(full?.files["daily.txt"]?.count, 2)
        XCTAssertNil(Backup.parse("hello"))
        XCTAssertEqual(Backup.parse("PROJECTA-BACKUP 1\n@@FILE ../../x.txt\nevil\n@@FILE visits.txt\n2026-01-01\n")?.files.keys.sorted(), ["visits.txt"])
        XCTAssertEqual(Csv.line(["a;b", "c\"d", "e"]), "\"a;b\";\"c\"\"d\";e")
    }

    func testNumbers() {
        XCTAssertEqual(Fmt.file(62.5), "62.5")
        XCTAssertEqual(Fmt.file(0.1 + 0.2), "0.3")
        XCTAssertEqual(Fmt.file(-3), "-3")
        XCTAssertEqual(Fmt.num(62.5), "62,5")
        XCTAssertEqual(Fmt.double("1 234,5"), 1234.5)
        // A finger that stays on a key must not stop the app.
        for text in ["99999999999999999999", "1e300", "nan", "inf", "-"] { XCTAssertNil(Fmt.double(text), text) }
        XCTAssertEqual(Fmt.file(1e300), "1000000000000")
        XCTAssertEqual(Fmt.whole(-1e300).count, Fmt.whole(-1e12).count)
        XCTAssertEqual(countText(21, "задача", "задачи", "задач", "task", "tasks"), "21 задача")
        XCTAssertEqual(countText(12, "задача", "задачи", "задач", "task", "tasks"), "12 задач")
    }
}

final class PlannerTests: XCTestCase {
    let today = d("2026-05-13")

    private func planner(_ book: TaskBook, minute: Int = 600, _ change: (inout ReminderSettings) -> Void = { _ in }) -> ReminderPlanner {
        var s = ReminderSettings()
        change(&s)
        return ReminderPlanner(settings: s, book: book, now: today.at(minutes: minute))
    }

    private func timed(_ title: String, _ time: Int, daily: Bool = false) -> TaskItem {
        var t = TaskItem(title: title, on: today, rule: daily ? .daily : .once)
        t.time = time
        return t
    }

    func testTaskReminders() {
        var book = TaskBook()
        var t = timed("Созвон", 720)
        t.alerts = [0, 15]
        book.save(t, replacing: nil, today: today)
        let plan = planner(book).plan()
        XCTAssertEqual(plan.filter { $0.kind == .task }.map { Clock.minutes(of: $0.at) }, [705, 720])
        XCTAssertEqual(plan.last?.kind, .refresh)
        book.setDone(t.id, today, true)
        XCTAssertTrue(planner(book).plan().isEmpty)
    }

    func testGroupingLimitAndQuietHours() {
        var book = TaskBook()
        for i in 0..<5 { book.save(timed("Дело \(i)", 720), replacing: nil, today: today) }
        XCTAssertEqual(planner(book).plan().filter { $0.kind == .tasks }.first?.items.count, 5)

        for i in 0..<12 { book.save(timed("Каждый день \(i)", 800 + i, daily: true), replacing: nil, today: today) }
        let plan = planner(book) { $0.water = true }.plan()
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(Set(plan.map(\.id)).count, 60)
        XCTAssertEqual(plan, plan.sorted { ($0.at, $0.id) < ($1.at, $1.id) })

        var night = TaskBook()
        night.save(timed("Ночь", 23 * 60 + 30), replacing: nil, today: today)
        let shifted = planner(night) { $0.quiet = true }.plan().first { $0.kind == .task }
        XCTAssertEqual(shifted.map { Day($0.at) }, today + 1)
        XCTAssertEqual(shifted.map { Clock.minutes(of: $0.at) }, 7 * 60)
        XCTAssertNil(planner(night) { $0.quiet = true; $0.quietMode = .skip }.plan().first { $0.kind == .task })
    }

    func testStreakNagSnoozeAndPrivacy() {
        var book = TaskBook()
        var t = timed("Зарядка", 660, daily: true)
        t.from = today - 5; t.anchor = t.from; t.nag = 30
        book.save(t, replacing: nil, today: today - 5)
        for i in 1...5 { book.setDone(t.id, today - i, true) }
        var p = planner(book) { $0.hideTitles = true }
        p.snoozed = [Snooze(kind: "task", items: [t.id], day: today, at: today.at(minutes: 640).timeIntervalSince1970)]
        let plan = p.plan()
        XCTAssertTrue(plan.contains { $0.kind == .streak })
        XCTAssertTrue(plan.contains { $0.id.hasPrefix("snooze|task") })
        XCTAssertEqual(plan.filter { $0.id.hasPrefix("n|") && $0.day == today }.count, 4)
        XCTAssertFalse(plan.contains { $0.title.contains("Зарядка") || $0.body.contains("Зарядка") })
        XCTAssertTrue(planner(book) { $0.enabled = false }.plan().isEmpty)
    }

    func testImportantComeAgain() {
        var book = TaskBook()
        var t = timed("Врач", 700)
        t.priority = .high
        book.save(t, replacing: nil, today: today)
        XCTAssertEqual(planner(book).plan().filter { $0.kind == .task }.map { Clock.minutes(of: $0.at) }, [700, 730])
        XCTAssertEqual(planner(book) { $0.again = false }.plan().filter { $0.kind == .task }.count, 1)
    }

    func testSettingsSurviveNewKeys() {
        var s = ReminderSettings()
        s.water = true
        s.untimed = 540
        XCTAssertEqual(Json.decode(ReminderSettings.self, Json.encode(s)), s)
        XCTAssertEqual(Json.decode(ReminderSettings.self, "{\"evening\":true}")?.evening, true)
        XCTAssertEqual(Json.decode(ReminderSettings.self, "{}"), ReminderSettings())
    }
}
