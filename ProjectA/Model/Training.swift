import Foundation

// Логика тренировок — один в один как в Windows-версии (Workout.cs)
extension DataStore {

    // MARK: программа

    var activeProgram: TrainingProgram? {
        programs.first(where: { $0.id == activeProgramId }) ?? programs.first
    }

    var programName: String { activeProgram?.displayTitle ?? "Project A" }

    func planDay(_ index: Int) -> PlanDay {
        guard let p = activeProgram, index >= 0, index < p.days.count else { return PlanDay(index: index) }
        return p.days[index]
    }

    func exName(_ id: String) -> String { library[id]?.displayTitle ?? id }

    func exInfo(_ id: String) -> LibraryExercise? { library[id] }

    // MARK: что было в конкретный день

    func log(_ d: Date) -> WorkoutLog { logs[Days.key(d)] ?? WorkoutLog() }

    func actualDay(_ d: Date) -> Int {
        let l = log(d)
        return l.day != -1 ? l.day : Days.dow(d)
    }

    func isMoved(_ d: Date) -> Bool {
        let l = log(d)
        return l.day != -1 || !l.extra.isEmpty || !l.removed.isEmpty
    }

    func sessionExercises(_ d: Date) -> [PlanExercise] {
        let l = log(d)
        var list: [PlanExercise] = []
        let idx = actualDay(d)
        if idx >= 0 && idx <= 6 {
            for e in planDay(idx).exercises where !l.removed.contains(e.id) { list.append(e) }
        }
        for id in l.extra where !list.contains(where: { $0.id == id }) {
            let s = defaultScheme(id)
            list.append(PlanExercise(id: id, sets: s.sets, reps: s.reps, note: ""))
        }
        return list
    }

    // название тренировки этой даты
    func sessionTitle(_ d: Date) -> (short: String, focus: String) {
        let idx = actualDay(d)
        let list = sessionExercises(d)
        if list.isEmpty { return (tr("Отдых","Rest"), tr("Отдых","Rest")) }
        if idx >= 0 && idx <= 6 {
            let p = planDay(idx)
            if !p.isRest { return (localizedContent(p.short), localizedContent(p.focus)) }
        }
        return (tr("Своя","Custom"), tr("Своя тренировка","Custom workout"))
    }

    func defaultScheme(_ id: String) -> (sets: Int, reps: String) {
        switch id {
        case "cardio", "walk", "rowing": return (1, "20–30 мин")
        case "hiit": return (1, "15–20 мин")
        case "burpees": return (3, "10")
        case "jump_rope", "jumping_jacks", "mountain_climber": return (3, "45 с")
        case "plank", "side_plank", "wall_sit": return (3, "30–60 с")
        case "farmer_walk": return (3, "30–40 с")
        case "nordic_curl": return (3, "4–6")
        default: break
        }
        let info = library[id]
        switch info?.kind ?? "" {
        case "core": return (3, "12–15")
        case "base": return (3, (info?.level ?? 1) >= 3 ? "5–8" : "8–10")
        case "iso": return (3, "10–15")
        default: return (3, "10–12")
        }
    }

    func isDone(_ d: Date, _ id: String) -> Bool { log(d).done[id] != nil }

    func doneCount(_ d: Date, _ list: [PlanExercise]) -> Int {
        let l = log(d)
        return list.filter { l.done[$0.id] != nil }.count
    }

    // возвращает true, если день впервые отмечен в календаре
    @discardableResult
    func setDone(_ d: Date, _ ex: PlanExercise, _ on: Bool) -> Bool {
        let key = Days.key(d)
        var l = logs[key] ?? WorkoutLog()
        if on { l.done[ex.id] = max(1, ex.sets) } else { l.done[ex.id] = nil }
        logs[key] = l
        var visit = false
        if on && !visits.contains(key) {
            visits.insert(key)
            visit = true
        }
        saveWorkouts()
        if visit { saveVisits() }
        return visit
    }

    func setSessionDay(_ d: Date, _ day: Int) {
        let key = Days.key(d)
        var l = logs[key] ?? WorkoutLog()
        let same = day == Days.dow(d) || (day == -2 && planDay(Days.dow(d)).isRest)
        l.day = same ? -1 : day
        l.removed = []
        logs[key] = l
        saveWorkouts()
    }

    func addExtra(_ d: Date, _ id: String) {
        let key = Days.key(d)
        var l = logs[key] ?? WorkoutLog()
        l.removed.removeAll { $0 == id }
        let idx = l.day != -1 ? l.day : Days.dow(d)
        let planned = idx >= 0 && idx <= 6 && planDay(idx).exercises.contains(where: { $0.id == id })
        if !planned && !l.extra.contains(id) { l.extra.append(id) }
        logs[key] = l
        saveWorkouts()
    }

    func removeFromSession(_ d: Date, _ id: String) {
        let key = Days.key(d)
        var l = logs[key] ?? WorkoutLog()
        if l.extra.contains(id) { l.extra.removeAll { $0 == id } } else if !l.removed.contains(id) { l.removed.append(id) }
        l.done[id] = nil
        logs[key] = l
        saveWorkouts()
    }

    func resetSession(_ d: Date) {
        let key = Days.key(d)
        var l = logs[key] ?? WorkoutLog()
        l.day = -1
        l.extra = []
        l.removed = []
        logs[key] = l
        saveWorkouts()
    }

    // MARK: посещения

    func hasVisit(_ d: Date) -> Bool { visits.contains(Days.key(d)) }

    func toggleVisit(_ d: Date) {
        let key = Days.key(d)
        if visits.contains(key) { visits.remove(key) } else { visits.insert(key) }
        saveVisits()
    }

    func visitsInWeek(_ start: Date) -> Int {
        (0..<7).filter { hasVisit(Days.add(start, $0)) }.count
    }

    // серия: дни подряд с тренировкой, дни отдыха по плану не прерывают
    var streak: Int {
        var d = Days.today
        if !hasVisit(d) { d = Days.add(d, -1) }
        var n = 0
        for _ in 0..<800 {
            if hasVisit(d) { n += 1 } else if !planDay(Days.dow(d)).isRest { break }
            d = Days.add(d, -1)
        }
        return n
    }

    // MARK: силовые

    func records(_ exId: String) -> [StrengthRecord] {
        strength.filter { $0.exId == exId }.sorted { a, b in
            a.date != b.date ? a.date < b.date : a.seq < b.seq
        }
    }

    func lastWorking(_ exId: String) -> StrengthRecord? {
        records(exId).last(where: { !$0.isMax })
    }

    func bestMax(_ exId: String) -> StrengthRecord? {
        var best: StrengthRecord? = nil
        for r in records(exId) where r.isMax {
            if best == nil || r.weight >= best!.weight { best = r }
        }
        return best
    }

    func addRecord(_ exId: String, isMax: Bool, weight: Double, reps: Int, date: Date) {
        let seq = (strength.map { $0.seq }.max() ?? 0) + 1
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
        strength.append(StrengthRecord(id: id, exId: exId, date: Days.key(date), isMax: isMax, weight: weight, reps: reps, seq: seq))
        saveStrength()
    }

    func deleteRecord(_ id: String) {
        strength.removeAll { $0.id == id }
        saveStrength()
    }

    static func setScore(_ r: StrengthRecord) -> Double {
        if r.weight <= 0 { return Double(r.reps) }
        return r.weight * (1 + Double(min(r.reps, 15)) / 30.0)
    }

    func formatSet(_ r: StrengthRecord, bodyweight: Bool) -> String {
        formatWeight(r.weight, bodyweight: bodyweight) + " × \(r.reps)"
    }

    func formatWeight(_ w: Double, bodyweight: Bool) -> String {
        if w <= 0 { return tr("свой вес","body weight") }
        return (bodyweight ? "+" : "") + Fmt.show(w) + tr(" кг"," kg")
    }

    // MARK: цели: +1–2 повтора или прибавить вес

    static func parseReps(_ reps: String) -> Double {
        let r = reps.lowercased().trimmingCharacters(in: .whitespaces)
        if r.contains("мин") || r.contains("сек") || r.hasSuffix(" с") || r.hasSuffix(" с.") { return 0 }
        if r.contains("отказ") { return 12 }
        let nums = numbers(r)
        if nums.isEmpty { return 0 }
        if nums.count == 1 { return Double(nums[0]) }
        return Double(nums[0] + nums[1]) / 2
    }

    static func numbers(_ s: String) -> [Int] {
        var nums: [Int] = []
        var cur = ""
        for ch in s {
            if ch.isASCII && ch.isNumber {
                if cur.count < 4 { cur.append(ch) }
            } else if !cur.isEmpty {
                nums.append(Int(cur) ?? 0)
                cur = ""
            }
        }
        if !cur.isEmpty { nums.append(Int(cur) ?? 0) }
        return nums
    }

    static func repRange(_ reps: String) -> (lo: Int, hi: Int) {
        let r = reps.lowercased()
        if r.contains("отказ") { return (0, 0) }
        let nums = numbers(r)
        guard let a = nums.first else { return (0, 0) }
        let b = nums.count > 1 ? nums[1] : a
        return (min(a, b), max(a, b))
    }

    func needsLog(_ ex: PlanExercise) -> Bool {
        (library[ex.id]?.group ?? "") != "Кардио" && DataStore.parseReps(ex.reps) > 0
    }

    func weightStep(_ id: String) -> Double {
        guard let info = library[id] else { return 2.5 }
        let equip = info.equip.lowercased()
        if info.kind == "base" {
            if (info.pattern == "squat" || info.pattern == "hinge") && (equip.contains("штанга") || equip.contains("тренажёр")) { return 5 }
            if equip.hasPrefix("гантел") { return 2 }
            return 2.5
        }
        if equip.contains("тренажёр") || equip.contains("блок") { return 2.5 }
        return 1
    }

    func target(_ ex: PlanExercise) -> ProgressTarget {
        var t = ProgressTarget()
        if !needsLog(ex) { return t }
        let bw = library[ex.id]?.bodyweight ?? false
        let range = DataStore.repRange(ex.reps)
        let lo = range.lo, hi = range.hi
        guard let last = lastWorking(ex.id) else {
            t.hint = tr("запиши первый подход — потом подскажу, сколько добавить","Log your first set for a progression target")
            return t
        }
        t.has = true
        let w = last.weight
        let r = last.reps
        let noWeight = w <= 0
        if hi > 0 && r >= hi && noWeight {
            t.weight = 0
            t.reps = r + 1
            t.text = tr("свой вес × \(r + 1)–\(r + 2)","body weight × \(r + 1)–\(r + 2)")
            t.hint = tr("+1–2 повтора или повесь 2,5 кг","+1–2 reps or add 2.5 kg")
            return t
        }
        if hi > 0 && r >= hi {
            let step = weightStep(ex.id)
            t.weightUp = true
            t.weight = ((w + step) * 2).rounded() / 2
            t.reps = lo
            t.text = formatWeight(t.weight, bodyweight: bw) + " × \(lo)"
            t.hint = "+" + Fmt.show(step) + tr(" кг"," kg")
            return t
        }
        if lo > 0 && r < lo - 2 && !noWeight {
            t.weight = max(0, (w * 0.9 / 2.5).rounded() * 2.5)
            t.reps = lo
            t.text = formatWeight(t.weight, bodyweight: bw) + " × \(lo)"
            t.hint = tr("вес тяжеловат — сними около 10%","Try reducing the load by about 10%")
            return t
        }
        var rMin = r + 1
        var rMax = hi > 0 ? min(hi, r + 2) : r + 2
        if lo > 0 && rMin < lo { rMin = lo }
        if rMax < rMin { rMax = rMin }
        t.weight = w
        t.reps = rMin
        t.text = formatWeight(w, bodyweight: bw) + " × " + (rMin == rMax ? "\(rMin)" : "\(rMin)–\(rMax)")
        t.hint = rMax - r >= 2 ? tr("+1–2 повтора","+1–2 reps") : tr("+1 повтор","+1 rep")
        return t
    }
}
