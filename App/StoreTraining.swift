import SwiftUI

extension Store {
    // MARK: Programs

    var active: TrainingProgram? {
        programs.first { $0.id == profile["activeProgram"] } ?? programs.first
    }

    func setActive(_ id: String) {
        setProfile("activeProgram", id)
        Haptic.success()
    }

    func program(_ id: String) -> TrainingProgram? { programs.first { $0.id == id } ?? catalog.first { $0.id == id } }

    /// The goal and level of the user stand in when a program does not name them.
    func score(_ p: TrainingProgram) -> ProgramScore { Rater.rate(p, library: library, goal: profile["goal"] ?? "", level: profile["level"] ?? "") }

    func newProgram() -> TrainingProgram {
        var p = TrainingProgram(name: L("Моя программа", "My program"))
        p.goal = profile["goal"] ?? "mass"
        p.level = profile["level"] ?? "intermediate"
        return p
    }

    func saveProgram(_ p: TrainingProgram, activate: Bool = false) {
        if programsAreDefault {
            // The starter program becomes a real one only when something else is saved.
            programsAreDefault = false
            if programs.first?.id != p.id && profile["activeProgram"] == nil { programs = [] }
        }
        if let i = programs.firstIndex(where: { $0.id == p.id }) { programs[i] = p } else { programs.append(p) }
        touch("programs.txt")
        if activate { setActive(p.id) }
    }

    func deleteProgram(_ id: String) {
        programsAreDefault = false
        programs.removeAll { $0.id == id }
        if profile["activeProgram"] == id { setProfile("activeProgram", programs.first?.id) }
        touch("programs.txt")
    }

    /// Copy of a catalog or own program with a new id.
    func copyProgram(_ p: TrainingProgram, activate: Bool) -> TrainingProgram {
        var c = p
        c.id = Ids.new()
        if programs.contains(where: { $0.name == c.name }) { c.name = L("\(c.name) — копия", "\(c.name) — copy") }
        saveProgram(c, activate: activate)
        return c
    }

    // MARK: The day

    func planned(_ day: Day) -> PlanDay { active?.days[day.weekday] ?? .rest(day.weekday) }

    /// The program day that was really trained, when the user swapped it.
    func actual(_ day: Day) -> PlanDay {
        guard let i = logs[day]?.day, i != -1 else { return planned(day) }
        return (0..<7).contains(i) ? active?.days[i] ?? .rest(i) : .rest(day.weekday)
    }

    /// Exercises of the day: the plan without removed ones, plus added ones, in the user's order.
    func exercises(_ day: Day) -> [PlanExercise] {
        let log = logs[day] ?? WorkoutLog()
        var seen = Set<String>()
        var list = actual(day).exercises.filter { !log.removed.contains($0.exId) && seen.insert($0.exId).inserted }
        for id in log.extra where !list.contains(where: { $0.exId == id }) { list.append(standardPlan(id)) }
        // Marks made on the computer for exercises outside the plan.
        for id in log.done.keys.sorted() where !list.contains(where: { $0.exId == id }) && !log.removed.contains(id) { list.append(standardPlan(id)) }
        if let order = sessions[day]?.order, !order.isEmpty {
            let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            list = list.enumerated().sorted { (place[$0.element.exId] ?? 100 + $0.offset) < (place[$1.element.exId] ?? 100 + $1.offset) }.map(\.element)
        }
        return list
    }

    /// Name of the workout of a day.
    func workoutTitle(_ day: Day) -> String {
        let plan = actual(day)
        if !plan.isRest { return plan.focusTitle }
        return exercises(day).isEmpty ? L("Отдых", "Rest") : L("Своя тренировка", "My workout")
    }

    /// Sets and reps for an exercise added by hand, the same as on the computer.
    func standardPlan(_ id: String) -> PlanExercise {
        func plan(_ sets: Int, _ reps: String) -> PlanExercise { PlanExercise(exId: id, sets: sets, reps: reps) }
        switch id {
        case "cardio", "walk", "rowing": return plan(1, "20–30 мин")
        case "hiit": return plan(1, "15–20 мин")
        case "burpees": return plan(3, "10")
        case "jump_rope", "jumping_jacks", "mountain_climber": return plan(3, "45 с")
        case "plank", "side_plank", "wall_sit": return plan(3, "30–60 с")
        case "farmer_walk": return plan(3, "30–40 с")
        case "nordic_curl": return plan(3, "4–6")
        default: break
        }
        let e = library[id]
        switch e?.kind {
        case "core": return plan(3, "12–15")
        case "base": return plan(3, (e?.level ?? 1) >= 3 ? "5–8" : "8–10")
        case "iso": return plan(3, "10–15")
        case "cardio": return plan(1, "20–30 мин")
        default: return plan(3, "10–12")
        }
    }

    func isTraining(_ day: Day) -> Bool { !actual(day).isRest || !(logs[day]?.extra.isEmpty ?? true) }

    func doneSets(_ id: String, _ day: Day) -> Int { logs[day]?.done[id] ?? 0 }

    func isComplete(_ e: PlanExercise, _ day: Day) -> Bool {
        let n = doneSets(e.exId, day)
        return n >= e.sets || n > 0 && (sessions[day]?.finished.contains(e.exId) ?? false) || n > 0 && sets[day]?[e.exId] == nil
    }

    func workoutProgress(_ day: Day) -> (done: Int, total: Int) {
        let list = exercises(day)
        return (list.filter { isComplete($0, day) }.count, list.count)
    }

    private func setLog(_ day: Day, _ log: WorkoutLog) {
        logs[day] = log.isEmpty ? nil : log
        if !log.done.isEmpty {
            if visits.insert(day).inserted { autoVisits.insert(day); touch("visits.txt") }
        } else if autoVisits.remove(day) != nil, visits.remove(day) != nil {
            // Only a visit that came from a tick goes away with it.
            touch("visits.txt")
        }
        touch("workouts.txt")
    }

    func toggleVisit(_ day: Day) {
        autoVisits.remove(day)
        if visits.remove(day) == nil { visits.insert(day) }
        touch("visits.txt")
        Haptic.firm()
    }

    /// Ticks the whole exercise, or takes the tick back.
    func setComplete(_ e: PlanExercise, _ day: Day, _ done: Bool) {
        if done && Prefs.shared.askLog && doneSets(e.exId, day) == 0 {
            // Every set counts as done with the numbers on the screen.
            var list = entries(e, day)
            for i in list.indices where list[i].kind != .warm {
                list[i].done = true
                if day == today { list[i].at = Date().timeIntervalSince1970 }
            }
            logSets(e, day, list)
            Haptic.success()
            Sound.play("tick")
            return
        }
        var log = logs[day] ?? WorkoutLog()
        var info = sessions[day] ?? SessionInfo()
        let closedEarly = info.finished.contains(e.exId) && doneSets(e.exId, day) < e.sets && sets[day]?[e.exId] != nil
        info.finished.removeAll { $0 == e.exId }
        if !done && closedEarly {
            // Opens the exercise again, its sets stay.
            setSession(day, info)
            Haptic.tap()
            return
        }
        if done {
            let logged = sets[day]?[e.exId]?.filter { $0.done && $0.kind != .warm }.count ?? 0
            log.done[e.exId] = logged > 0 ? logged : e.sets
            info.finished.append(e.exId)
            if info.start == nil && day == today { info.start = Date().timeIntervalSince1970 }
        } else {
            log.done[e.exId] = nil
            if var list = sets[day]?[e.exId] {
                for i in list.indices { list[i].done = false }
                sets[day]?[e.exId] = list
                touch("sets.txt")
            }
        }
        sessions[day] = info
        setLog(day, log)
        touch("sessions.txt")
        done ? Haptic.success() : Haptic.tap()
        if done { Sound.play("tick"); checkFinished(day) }
    }

    private func checkFinished(_ day: Day) {
        let p = workoutProgress(day)
        guard p.total > 0, p.done == p.total, day == today else { return }
        var info = sessions[day] ?? SessionInfo()
        if info.end == nil {
            info.end = Date().timeIntervalSince1970
            sessions[day] = info
            touch("sessions.txt")
            RestTimer.shared.stop()
            Party.shared.start()
            Router.shared.finishedDay = day
        }
    }

    func finishWorkout(_ day: Day) {
        var info = sessions[day] ?? SessionInfo()
        info.end = Date().timeIntervalSince1970
        sessions[day] = info
        touch("sessions.txt")
        RestTimer.shared.stop()
        Party.shared.start()
        Router.shared.finishedDay = day
    }

    func setSession(_ day: Day, _ info: SessionInfo) {
        sessions[day] = info
        touch("sessions.txt")
    }

    /// Sessions left open on earlier days end with their last set.
    func closeOldSessions() {
        for (day, info) in sessions where day < today && info.start != nil && info.end == nil {
            var closed = info
            let last = sets[day]?.values.flatMap { $0 }.compactMap(\.at).max()
            closed.end = last ?? (info.start ?? 0) + 3600
            sessions[day] = closed
            touch("sessions.txt", quiet: true)
        }
    }

    // MARK: Sets

    /// Logged sets, or a fresh list with the suggested weight.
    func entries(_ e: PlanExercise, _ day: Day) -> [SetEntry] {
        if let list = sets[day]?[e.exId], !list.isEmpty { return list }
        let t = target(e, day)
        let last = lastEntries(e.exId, before: day)
        // Ticked without details, here or on the computer.
        let done = doneSets(e.exId, day)
        let known = strength.last { $0.exId == e.exId && $0.day == day && !$0.isMax }
        let planned = Strength.repRange(e.reps)?.lo ?? Strength.time(e.reps)?.value ?? 0
        return (0..<max(1, e.sets, done)).map { i in
            // Fixed ids: the list is made anew on every redraw until something is saved.
            var s = SetEntry(id: "\(i)")
            let old = last.indices.contains(i) ? last[i] : last.last
            s.done = i < done
            s.weight = (s.done ? known?.weight : nil) ?? t?.weight ?? old?.weight ?? 0
            s.reps = (s.done ? known?.reps : nil) ?? t?.reps ?? old?.reps ?? planned
            return s
        }
    }

    /// Seconds of rest after a set.
    func rest(after e: PlanExercise, warm: Bool = false) -> Int {
        let p = Prefs.shared
        let base = library[e.exId]?.kind == "base" || p.restIso == 0 ? p.restSeconds : p.restIso
        return warm ? max(20, base / 2) : base
    }

    func startWorkout(_ day: Day) {
        var info = sessions[day] ?? SessionInfo()
        if info.start == nil { info.start = Date().timeIntervalSince1970 }
        info.end = nil
        setSession(day, info)
        Haptic.success()
    }

    /// A workout is going on right now.
    var training: Bool { sessions[today].map { $0.start != nil && $0.end == nil } ?? false }

    /// Rough length of a plan in minutes.
    func minutes(_ list: [PlanExercise]) -> Int {
        var sum = 0.0
        for e in list {
            if let t = Strength.time(e.reps), t.minutes { sum += Double(t.value * e.sets); continue }
            sum += Double(e.sets * (40 + rest(after: e))) / 60 + 1.5
        }
        return Int(sum.rounded())
    }

    /// Working sets from the previous time.
    func lastEntries(_ id: String, before day: Day) -> [SetEntry] {
        let days = sets.keys.filter { $0 < day && sets[$0]?[id]?.contains { $0.done && $0.kind != .warm } ?? false }
        guard let last = days.max() else { return [] }
        return sets[last]?[id]?.filter { $0.done && $0.kind != .warm } ?? []
    }

    func logSets(_ e: PlanExercise, _ day: Day, _ list: [SetEntry]) {
        let before = bestMax(e.exId)
        sets[day, default: [:]][e.exId] = list
        let done = list.filter { $0.done && $0.kind != .warm }.count
        var log = logs[day] ?? WorkoutLog()
        log.done[e.exId] = done > 0 ? done : nil
        if day == today && done > 0 && sessions[day]?.start == nil {
            var info = sessions[day] ?? SessionInfo()
            info.start = Date().timeIntervalSince1970
            sessions[day] = info
            touch("sessions.txt")
        }
        setLog(day, log)
        touch("sets.txt")
        updateRecord(e.exId, day, timed: Strength.time(e.reps) != nil)
        let after = bestMax(e.exId)
        if day == today && before > 0 && after > before * 1.001 {
            Party.shared.start()
            Snack.shared.show(L("Новый рекорд: \(Fmt.num(after)) кг на раз", "New record: \(Fmt.num(after)) kg one-rep max"), icon: "trophy.fill")
        }
        if done >= e.sets { checkFinished(day) }
    }

    /// Keeps the best working set of the day in the log shared with the computer.
    private func updateRecord(_ id: String, _ day: Day, timed: Bool) {
        // Zero kilograms mean something only for body weight exercises.
        let free = library[id]?.bodyweight ?? false
        let done = timed ? [] : (sets[day]?[id] ?? []).filter { $0.done && $0.kind != .warm && $0.reps > 0 && ($0.weight > 0 || free) }
        let old = strength.firstIndex { $0.exId == id && $0.day == day && !$0.isMax }
        guard let best = done.max(by: { a, b in
            let x = Strength.oneRepMax(weight: a.weight, reps: a.reps), y = Strength.oneRepMax(weight: b.weight, reps: b.reps)
            return (x, a.reps) < (y, b.reps)
        }) else {
            if let old { strength.remove(at: old); touch("strength.txt") }
            return
        }
        if let old {
            if strength[old].weight == best.weight && strength[old].reps == best.reps { return }
            strength[old].weight = best.weight
            strength[old].reps = best.reps
        } else {
            strength.append(StrengthRecord(exId: id, day: day, isMax: false, weight: best.weight, reps: best.reps))
        }
        touch("strength.txt")
    }

    func addRecord(_ r: StrengthRecord) {
        strength.append(r)
        touch("strength.txt")
        Haptic.success()
    }

    func deleteRecord(_ id: String) {
        strength.removeAll { $0.id == id }
        touch("strength.txt")
    }

    func records(_ id: String) -> [StrengthRecord] {
        strength.filter { $0.exId == id }.sorted { ($0.day, $0.oneRepMax) < ($1.day, $1.oneRepMax) }
    }

    func lastRecord(_ id: String, before day: Day) -> StrengthRecord? {
        records(id).last { $0.day < day && !$0.isMax }
    }

    func bestMax(_ id: String) -> Double {
        strength.reduce(0) { $1.exId == id ? max($0, $1.oneRepMax) : $0 }
    }

    func target(_ e: PlanExercise, _ day: Day) -> Strength.Target? {
        Strength.target(last: lastRecord(e.exId, before: day), plan: e, exercise: library[e.exId])
    }

    // MARK: Changing the day

    /// `index` is a day of the program, `WorkoutLog.rest`, or nil for the day as planned.
    func swapDay(_ day: Day, to index: Int?) {
        var log = logs[day] ?? WorkoutLog()
        let same = index == day.weekday || index == WorkoutLog.rest && planned(day).isRest
        log.day = same ? -1 : index ?? -1
        log.removed = []
        setLog(day, log)
        Haptic.firm()
    }

    func addExercise(_ id: String, _ day: Day) {
        var log = logs[day] ?? WorkoutLog()
        log.removed.removeAll { $0 == id }
        if !actual(day).exercises.contains(where: { $0.exId == id }) && !log.extra.contains(id) { log.extra.append(id) }
        setLog(day, log)
        Haptic.tap()
    }

    func removeExercise(_ id: String, _ day: Day) {
        var log = logs[day] ?? WorkoutLog()
        log.extra.removeAll { $0 == id }
        log.done[id] = nil
        if actual(day).exercises.contains(where: { $0.exId == id }) && !log.removed.contains(id) { log.removed.append(id) }
        sets[day]?[id] = nil
        setLog(day, log)
        touch("sets.txt")
        updateRecord(id, day, timed: false)
        Haptic.tap()
    }

    /// Puts another exercise in place of one, only for this day.
    func replaceExercise(_ old: String, with new: String, _ day: Day) {
        var order = exercises(day).map(\.exId)
        if let i = order.firstIndex(of: old) { order[i] = new }
        removeExercise(old, day)
        addExercise(new, day)
        setExerciseOrder(order, day)
    }

    func setExerciseOrder(_ ids: [String], _ day: Day) {
        var info = sessions[day] ?? SessionInfo()
        info.order = ids
        setSession(day, info)
    }

    func resetDay(_ day: Day) {
        logs[day] = nil
        sets[day] = nil
        sessions[day] = nil
        strength.removeAll { $0.day == day && !$0.isMax }
        visits.remove(day)
        touch("workouts.txt", "sets.txt", "sessions.txt", "strength.txt", "visits.txt")
    }

    func superset(of id: String, _ day: Day) -> [String]? { sessions[day]?.supersets.first { $0.contains(id) } }

    func setSuperset(_ ids: [String], _ day: Day) {
        var info = sessions[day] ?? SessionInfo()
        info.supersets = info.supersets.map { $0.filter { !ids.contains($0) } }.filter { $0.count > 1 }
        if ids.count > 1 { info.supersets.append(ids) }
        setSession(day, info)
    }

    // MARK: Numbers

    /// Sets per muscle group for a list of exercises.
    func muscleSets(_ list: [PlanExercise], done day: Day? = nil) -> [(group: String, sets: Double)] {
        var sum: [String: Double] = [:]
        for e in list {
            guard let ex = library[e.exId] else { continue }
            let n = Double(day.map { doneSets(e.exId, $0) } ?? e.sets)
            var seen = Set<String>()
            for m in ex.primary { let g = Muscles.group(of: m); if seen.insert(g).inserted { sum[g, default: 0] += n } }
            for m in ex.secondary { let g = Muscles.group(of: m); if seen.insert(g).inserted { sum[g, default: 0] += n / 2 } }
        }
        var out: [(group: String, sets: Double)] = []
        for g in Muscles.groups { if let n = sum[g], n > 0 { out.append((group: g, sets: n)) } }
        return out.sorted { $0.sets > $1.sets }
    }

    func volume(_ day: Day) -> Double { VolumeStats.volume(sets[day] ?? [:]) }

    /// Days when each muscle group was last trained.
    func lastTrained() -> [String: Day] {
        var out: [String: Day] = [:]
        for (day, log) in logs where today - day < 30 {
            for id in log.done.keys {
                for m in library[id]?.primary ?? [] {
                    let g = Muscles.group(of: m)
                    if out[g] == nil || out[g]! < day { out[g] = day }
                }
            }
        }
        return out
    }

    // MARK: Own exercises

    func saveExercise(_ e: LibraryExercise) {
        if let i = custom.firstIndex(where: { $0.id == e.id }) { custom[i] = e } else { custom.append(e) }
        setLibrary(e, id: e.id)
        touch("custom_exercises.txt")
    }

    func deleteExercise(_ id: String) {
        custom.removeAll { $0.id == id }
        setLibrary(nil, id: id)
        for i in programs.indices { for d in programs[i].days.indices { programs[i].days[d].exercises.removeAll { $0.exId == id } } }
        touch("custom_exercises.txt", "programs.txt")
    }

    var allExercises: [LibraryExercise] { custom + libraryOrder.compactMap { library[$0] } }

    // MARK: Awards

    /// Everything awards depend on. Years of tasks are looked through away from the main thread, and
    /// only once per change.
    @MainActor
    func awardFacts() async -> Awards.Facts {
        let now = revision, today = self.today, book = self.book
        if let known = knownFacts, known.revision == now, known.day == today { return known.facts }
        let tasks = await Task.detached(priority: .utility) { TaskFacts(book, today: today) }.value
        var f = otherFacts()
        f.tasksDone = tasks.done
        f.perfectDays = tasks.perfect
        f.bestHabitStreak = tasks.bestStreak
        if revision == now { knownFacts = (now, today, f) }
        return f
    }

    private struct TaskFacts {
        var done = 0, perfect = 0, bestStreak = 0

        init(_ book: TaskBook, today: Day) {
            var day = max(book.series.values.compactMap(\.first?.from).min() ?? today, today - 1500)
            while day <= today {
                let p = book.progress(day)
                done += p.done
                if p.total > 0 && p.done == p.total { perfect += 1 }
                day = day + 1
            }
            bestStreak = book.overview().filter { $0.repeats && $0.rule.kind != .quota }.map { book.streak($0.id, today: today).best }.max() ?? 0
        }
    }

    private func otherFacts() -> Awards.Facts {
        var f = Awards.Facts()
        f.visits = visits.count
        f.bestWeekStreak = VisitStats.weekStreak(visits, perWeek: max(1, active?.daysPerWeek ?? 3), today: today).best
        var months: [Int: Int] = [:], years: [Int: Int] = [:]
        for d in visits { let p = d.parts; months[p.year * 12 + p.month, default: 0] += 1; years[p.year, default: 0] += 1 }
        f.bestMonth = months.values.max() ?? 0
        f.bestYear = years.values.max() ?? 0
        let protein = norms.goal(.protein)
        if protein > 0 { f.proteinDays = food.keys.filter { totals($0)[0] >= protein }.count }
        f.strengthRecords = strength.count
        f.strengthExercises = Set(strength.map(\.exId)).count
        f.weights = weights.count
        f.suppDays = suppTaken.keys.filter { let s = suppProgress($0); return s.total > 0 && s.done >= s.total }.count
        f.customExercises = custom.count
        f.journalDays = book.journalDays.count
        f.meditationMinutes = book.sessions.values.reduce(0) { $0 + $1.reduce(0, +) } / 60
        f.focusMinutes = focusTotal / 60
        f.tonnage = sets.values.reduce(0) { $0 + VolumeStats.volume($1) }
        f.measures = measures.count
        return f
    }

    var focusTotal: Int { UserDefaults.standard.integer(forKey: "focus.total") }

    /// Shows a message for awards earned since the last look.
    @MainActor
    func checkAwards() async {
        let got = Awards.all(await awardFacts()).filter(\.got)
        if Task.isCancelled { return }
        let seen = Set(Prefs.shared.seenAwards)
        let new = got.filter { !seen.contains($0.id) }
        guard !new.isEmpty else { Prefs.shared.awardsReady = true; return }
        Prefs.shared.seenAwards = got.map(\.id)
        // The first look after the update only remembers what was already earned.
        guard Prefs.shared.awardsReady else { Prefs.shared.awardsReady = true; return }
        Party.shared.start()
        Snack.shared.show(new.count == 1 ? L("Новая награда: «\(new[0].title)»", "New award: “\(new[0].title)”") : L("Новых наград: \(new.count)", "New awards: \(new.count)"), icon: "trophy.fill")
    }
}
