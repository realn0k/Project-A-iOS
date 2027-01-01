import Foundation

/// Everything the user can set about notifications.
struct ReminderSettings: Codable, Equatable {
    enum Quiet: String, Codable { case skip, shift }

    var enabled = true
    var tasks = true
    /// Important tasks come once more after half an hour.
    var again = true
    /// Show "Task at 18:00" instead of its title.
    var hideTitles = false
    var snooze = 10
    /// Reminder for tasks without a time, minutes after midnight; nil is off.
    var untimed: Int?

    var morning = false
    var morningTime = 8 * 60
    var evening = false
    var eveningTime = 21 * 60
    var weekly = false
    var weeklyTime = 19 * 60
    var streak = true
    var streakTime = 20 * 60
    var journal = false
    var journalTime = 22 * 60

    var supplements = true
    var missedWorkout = false
    var workoutBefore = 0
    var weigh = false
    var weighMask = 1
    var weighTime = 8 * 60
    var measure = false

    var water = false
    var waterFrom = 10 * 60
    var waterTo = 21 * 60
    var waterEvery = 120

    var quiet = false
    var quietFrom = 23 * 60
    var quietTo = 7 * 60
    var quietMode: Quiet = .shift

    var sound = "default"
    var badge = true

    init() {}

    /// Missing keys keep their defaults, so new settings can be added later.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ into: inout T) { if let v = try? c.decodeIfPresent(T.self, forKey: key) { into = v } }
        get(.enabled, &enabled); get(.tasks, &tasks); get(.again, &again); get(.hideTitles, &hideTitles); get(.snooze, &snooze)
        untimed = (try? c.decodeIfPresent(Int.self, forKey: .untimed)) ?? nil
        get(.morning, &morning); get(.morningTime, &morningTime); get(.evening, &evening); get(.eveningTime, &eveningTime)
        get(.weekly, &weekly); get(.weeklyTime, &weeklyTime); get(.streak, &streak); get(.streakTime, &streakTime)
        get(.journal, &journal); get(.journalTime, &journalTime); get(.supplements, &supplements); get(.missedWorkout, &missedWorkout)
        get(.workoutBefore, &workoutBefore); get(.weigh, &weigh); get(.weighMask, &weighMask); get(.weighTime, &weighTime); get(.measure, &measure)
        get(.water, &water); get(.waterFrom, &waterFrom); get(.waterTo, &waterTo); get(.waterEvery, &waterEvery)
        get(.quiet, &quiet); get(.quietFrom, &quietFrom); get(.quietTo, &quietTo); get(.quietMode, &quietMode)
        get(.sound, &sound); get(.badge, &badge)
    }
}

/// One notification to schedule.
struct Reminder: Equatable, Identifiable {
    enum Kind: String {
        case task, tasks, supplement, workout, nutrition, water, morning, evening, weekly, streak, weigh, journal, measure, refresh
    }

    var id: String
    var at: Date
    var kind: Kind
    var title: String
    var body: String
    var day: Day
    /// Task ids, or `supplement id:intake index`.
    var items: [String] = []
}

/// A reminder the user put off.
struct Snooze: Codable, Equatable {
    var kind: String
    var items: [String]
    var day: Day
    var at: Double
}

/// Decides what to remind about. Pure logic: the app only hands the result to iOS.
///
/// iOS keeps at most 64 waiting notifications, so the plan is a sliding window that is rebuilt
/// each time something changes; less important kinds are dropped first when there are too many.
struct ReminderPlanner {
    struct Intake {
        var supplement: Supplement
        var plan: SuppPlan
        var taken: Set<Int>
    }

    struct Workout {
        var title: String
        var body: String
        var done: Bool
    }

    var settings: ReminderSettings
    var book: TaskBook
    var now: Date
    var horizon = 14
    var limit = 60

    var intakes: (Day) -> [Intake] = { _ in [] }
    /// The planned workout of a day, nil on rest days.
    var workout: (Day) -> Workout? = { _ in nil }
    var workoutTime: Int?
    var nutritionTimes: [Int] = []
    /// What is still missing today, such as "Белок: 45 г". Empty when the goals are reached.
    var missingToday: [String] = []
    var waterDone = false
    var weighedToday = false
    var weekSummary = ""
    var snoozed: [Snooze] = []

    private func weight(_ k: Reminder.Kind) -> Int {
        switch k {
        case .task, .tasks: return 60
        case .supplement: return 50
        case .workout: return 45
        case .refresh: return 200
        case .morning, .evening, .streak: return 30
        case .nutrition, .weigh, .journal, .weekly, .measure: return 20
        case .water: return 0
        }
    }

    func plan() -> [Reminder] {
        guard settings.enabled else { return [] }
        let today = Day(now)
        var out: [Reminder] = snoozes()
        for offset in 0..<horizon {
            let day = today + offset
            if settings.tasks { out += tasks(day, today) }
            if settings.supplements { out += supplements(day) }
            out += workouts(day, today)
            out += daily(day, today)
        }
        let live = out.filter { $0.at > now }
        guard !live.isEmpty else { return [] }

        // A day further away costs 10 points, so tasks survive six days longer than water.
        let ranked = live.sorted {
            let a = ($0.day - today) * 10 - weight($0.kind), b = ($1.day - today) * 10 - weight($1.kind)
            return (a, $0.at, $0.id) < (b, $1.at, $1.id)
        }
        var kept = Array(ranked.prefix(limit - 1))
        let end = today + horizon
        kept.append(Reminder(id: "refresh", at: end.at(minutes: 12 * 60), kind: .refresh, title: "Project A",
                             body: L("Открой приложение, чтобы напоминания продолжили приходить.", "Open the app so that reminders keep coming."), day: end))
        return kept.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    /// Applies quiet hours. nil means the reminder is dropped.
    private func settle(_ day: Day, _ minutes: Int, important: Bool) -> Date? {
        let clock = ((minutes % 1440) + 1440) % 1440
        guard settings.quiet, Clock.inside(clock, from: settings.quietFrom, to: settings.quietTo) else { return day.at(minutes: minutes) }
        guard important, settings.quietMode == .shift else { return nil }
        let wait = (settings.quietTo - clock + 1440) % 1440
        return day.at(minutes: minutes + wait)
    }

    private func snoozes() -> [Reminder] {
        snoozed.compactMap { s in
            let at = Date(timeIntervalSince1970: s.at)
            guard at > now else { return nil }
            let id = "snooze|\(s.kind)|\(s.items.joined(separator: ","))|\(s.day.key)"
            switch s.kind {
            case "task":
                let open = s.items.compactMap { book.version($0, on: s.day) }.filter { !book.isDone($0, s.day) && !book.state($0.id, s.day).skip }
                guard !open.isEmpty else { return nil }
                return Reminder(id: id, at: at, kind: open.count == 1 ? .task : .tasks, title: open.count == 1 ? name(open[0]) : L("Задачи", "Tasks"),
                                body: open.count == 1 ? L("Отложенное напоминание", "Snoozed reminder") : list(open), day: s.day, items: open.map(\.id))
            case "supplement":
                let all = intakes(s.day)
                let open = s.items.filter { slot in
                    let p = slot.components(separatedBy: ":")
                    guard p.count == 2, let n = Int(p[1]), let i = all.first(where: { $0.supplement.id == p[0] }) else { return false }
                    return !i.taken.contains(n)
                }
                guard !open.isEmpty else { return nil }
                let names = open.compactMap { slot in all.first { slot.hasPrefix($0.supplement.id + ":") }?.supplement.name }
                return Reminder(id: id, at: at, kind: .supplement, title: L("Пора принять добавки", "Time for supplements"), body: names.joined(separator: ", "), day: s.day, items: open)
            default:
                return nil
            }
        }
    }

    private func name(_ t: TaskItem) -> String {
        if settings.hideTitles { return L("Есть задача", "You have a task") }
        return (t.priority == .high ? "❗️ " : "") + t.title
    }

    private func list(_ tasks: [TaskItem]) -> String {
        if settings.hideTitles { return countText(tasks.count, "задача", "задачи", "задач", "task", "tasks") }
        let shown = tasks.prefix(4).map(\.title).joined(separator: ", ")
        return tasks.count > 4 ? L("\(shown) и ещё \(tasks.count - 4)", "\(shown) and \(tasks.count - 4) more") : shown
    }

    private func tasks(_ day: Day, _ today: Day) -> [Reminder] {
        var byMinute: [Int: [TaskItem]] = [:]
        var nags: [Reminder] = []
        for t in book.tasks(on: day) {
            if book.isDone(t, day) || book.state(t.id, day).skip { continue }
            guard let time = t.time else {
                if let m = settings.untimed { byMinute[m, default: []].append(t) }
                continue
            }
            for m in t.alertMinutes { byMinute[m, default: []].append(t) }
            // Repeats until done are planned only for the nearest days, they are many.
            let step = t.nag > 0 ? t.nag : settings.again && t.priority == .high ? 30 : 0
            if step > 0 && day - today < 2 {
                for k in 1...(t.nag > 0 ? 4 : 1) where time + k * step < 1440 {
                    if let at = settle(day, time + k * step, important: false) {
                        nags.append(Reminder(id: "n|\(t.id)|\(day.key)|\(k)", at: at, kind: .task, title: name(t),
                                             body: L("Всё ещё не сделано", "Still not done"), day: day, items: [t.id]))
                    }
                }
            }
        }
        var out = nags
        for (minute, list) in byMinute {
            guard let at = settle(day, minute, important: true) else { continue }
            if list.count > 3 {
                out.append(Reminder(id: "g|\(day.key)|\(minute)", at: at, kind: .tasks,
                                    title: countText(list.count, "задача", "задачи", "задач", "task", "tasks") + L(" на сейчас", " for now"),
                                    body: self.list(list), day: day, items: list.map(\.id)))
                continue
            }
            for t in list {
                out.append(Reminder(id: "t|\(t.id)|\(day.key)|\(minute)", at: at, kind: .task, title: name(t), body: body(t, minute, day), day: day, items: [t.id]))
            }
        }
        return out
    }

    private func body(_ t: TaskItem, _ minute: Int, _ day: Day) -> String {
        var parts: [String] = []
        if let time = t.time {
            let before = time - minute
            if before >= 1440 {
                parts.append(L("\(Names.relative(day, today: Day(at(minute, day)))) в \(Clock.text(time))", "\(Names.relative(day, today: Day(at(minute, day)))) at \(Clock.text(time))"))
            } else if before > 0 {
                parts.append(L("Через \(Fmt.duration(minutes: before)), в \(Clock.text(time))", "In \(Fmt.duration(minutes: before)), at \(Clock.text(time))"))
            } else {
                parts.append(L("Сейчас, \(Clock.text(time))", "Now, \(Clock.text(time))"))
            }
        }
        if !settings.hideTitles {
            if t.counts {
                let done = book.state(t.id, day).count
                parts.append("\(done) / \(t.goal) \(t.unit)".trimmingCharacters(in: .whitespaces))
            }
            if !t.subtasks.isEmpty { parts.append(countText(t.subtasks.count, "пункт", "пункта", "пунктов", "step", "steps")) }
            if !t.note.isEmpty { parts.append(String(t.note.prefix(120))) }
        }
        return parts.joined(separator: " · ")
    }

    private func at(_ minute: Int, _ day: Day) -> Date { day.at(minutes: minute) }

    private func supplements(_ day: Day) -> [Reminder] {
        var slots: [Int: [(String, String)]] = [:]
        for i in intakes(day) where i.supplement.remind && i.plan.scheduled {
            let s = i.supplement
            let dose = "\(s.name) \(Fmt.num(i.plan.dose, 2)) \(Supplement.unitTitle(s.unit, i.plan.dose))"
            if s.anyTime {
                let all = i.plan.times.count, left = (0..<all).filter { !i.taken.contains($0) }
                guard let next = left.first else { continue }
                let rest = all > 1 ? L(" (ещё \(left.count) из \(all))", " (\(left.count) of \(all) left)") : ""
                slots[Clock.parse(s.remindAt) ?? 1200, default: []].append(("\(s.id):\(next)", dose + rest))
            } else {
                for (n, time) in i.plan.times.enumerated() where !i.taken.contains(n) {
                    if let m = Clock.parse(time) { slots[m, default: []].append(("\(s.id):\(n)", dose)) }
                }
            }
        }
        return slots.compactMap { minute, list in
            guard let at = settle(day, minute, important: true) else { return nil }
            return Reminder(id: "s|\(day.key)|\(minute)", at: at, kind: .supplement,
                            title: list.count == 1 ? L("Пора принять добавку", "Time for a supplement") : L("Пора принять добавки", "Time for supplements"),
                            body: list.map(\.1).sorted().joined(separator: ", "), day: day, items: list.map(\.0).sorted())
        }
    }

    private func workouts(_ day: Day, _ today: Day) -> [Reminder] {
        guard let w = workout(day), !w.done else { return [] }
        var out: [Reminder] = []
        if let time = workoutTime, let at = settle(day, time - settings.workoutBefore, important: false) {
            let soon = settings.workoutBefore > 0 ? L("Через \(Fmt.duration(minutes: settings.workoutBefore)). ", "In \(Fmt.duration(minutes: settings.workoutBefore)). ") : ""
            out.append(Reminder(id: "w|\(day.key)", at: at, kind: .workout, title: L("Сегодня: \(w.title)", "Today: \(w.title)"), body: soon + w.body, day: day))
        }
        if settings.missedWorkout, day - today < 7, let at = settle(day, 21 * 60 + 30, important: false) {
            out.append(Reminder(id: "wm|\(day.key)", at: at, kind: .workout, title: L("Тренировка не отмечена", "Workout is not logged"),
                                body: L("Если занимался — отметь. Если нет — перенеси день в программе.", "Log it if you trained, or move the day in your program."), day: day))
        }
        return out
    }

    private func daily(_ day: Day, _ today: Day) -> [Reminder] {
        var out: [Reminder] = []
        func add(_ id: String, _ kind: Reminder.Kind, _ minute: Int, _ title: String, _ body: String, items: [String] = []) {
            if let at = settle(day, minute, important: false) {
                out.append(Reminder(id: "\(id)|\(day.key)", at: at, kind: kind, title: title, body: body, day: day, items: items))
            }
        }
        let tasks = book.tasks(on: day).filter { !book.state($0.id, day).skip }
        let open = tasks.filter { !book.isDone($0, day) }

        if settings.morning {
            var parts: [String] = []
            if !tasks.isEmpty { parts.append(countText(tasks.count, "задача", "задачи", "задач", "task", "tasks") + (settings.hideTitles ? "" : ": " + list(tasks.sorted { $0.priority > $1.priority }))) }
            if let w = workout(day) { parts.append(L("Тренировка: \(w.title)", "Workout: \(w.title)")) }
            let doses = intakes(day).filter { $0.plan.scheduled }.count
            if doses > 0 { parts.append(L("Добавок: \(doses)", "Supplements: \(doses)")) }
            add("m", .morning, settings.morningTime, L("План на день", "Plan for today"), parts.isEmpty ? L("На сегодня ничего не запланировано.", "Nothing planned for today.") : parts.joined(separator: ". "))
        }
        if settings.evening && !tasks.isEmpty && (day > today || !open.isEmpty) {
            let done = tasks.count - open.count
            let body = day == today
                ? L("Сделано \(done) из \(tasks.count). Осталось: \(list(open))", "Done \(done) of \(tasks.count). Left: \(list(open))")
                : L("Отметь сделанное и перенеси остальное на завтра.", "Tick what is done and move the rest to tomorrow.")
            add("e", .evening, settings.eveningTime, L("Итоги дня", "Day review"), body)
        }
        if settings.streak && day - today < 2 {
            let risk = open.filter { $0.repeats && $0.rule.kind != .quota }.compactMap { t -> (TaskItem, Int)? in
                if day > today && !book.isDone(t, today) && t.falls(on: today) { return nil }
                let n = book.currentStreak(t.id, today: today)
                return n >= 3 ? (t, n) : nil
            }.sorted { $0.1 > $1.1 }
            if let (t, n) = risk.first {
                let title = L("Серия \(n) \(plural(n, "день", "дня", "дней")) под угрозой", "\(n)-day streak at risk")
                add("r", .streak, settings.streakTime, title, settings.hideTitles ? L("Осталось одно дело на сегодня.", "One habit is left for today.") : L("Осталось: \(list(risk.map(\.0)))", "Left: \(list(risk.map(\.0)))"), items: [t.id])
            }
        }
        if settings.journal && !book.journalDays.contains(day) {
            add("j", .journal, settings.journalTime, L("Как прошёл день?", "How was your day?"), L("Запиши пару строк в дневник.", "Write a line or two in the journal."))
        }
        if settings.weigh && settings.weighMask >> day.weekday & 1 == 1 && !(day == today && weighedToday) {
            add("b", .weigh, settings.weighTime, L("Пора взвеситься", "Time to weigh in"), L("Утром натощак, в одинаковых условиях.", "In the morning before breakfast, always the same way."))
        }
        if settings.measure && day.dayOfMonth == 1 {
            add("z", .measure, settings.weighTime, L("Замеры тела", "Body measurements"), L("Новый месяц — сними замеры и сделай фото.", "A new month: take measurements and a photo."))
        }
        if settings.weekly && day.weekday == 6 {
            add("k", .weekly, settings.weeklyTime, L("Итоги недели", "Week in review"),
                day == today && !weekSummary.isEmpty ? weekSummary : L("Посмотри, как прошла неделя: задачи, тренировки, вес.", "See how the week went: tasks, workouts, weight."))
        }
        for (i, minute) in nutritionTimes.enumerated() where day > today || !missingToday.isEmpty {
            let body = day == today ? L("Осталось: ", "Left: ") + missingToday.joined(separator: ", ") : L("Проверь, добрал ли норму за день.", "Check if you have reached today's goals.")
            add("f\(i)", .nutrition, minute, L("Добери норму питания", "Reach your food goals"), body)
        }
        if settings.water && day - today < 3 && !(day == today && waterDone) && settings.waterEvery >= 30 {
            var m = settings.waterFrom, i = 0
            while m <= settings.waterTo && i < 24 {
                add("v\(i)", .water, m, L("Выпей воды", "Drink some water"), L("Стакан воды — и дальше по делам.", "A glass of water, then back to work."))
                m += settings.waterEvery
                i += 1
            }
        }
        return out
    }
}
