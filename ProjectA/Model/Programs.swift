import Foundation

// MARK: - Мои программы

extension DataStore {

    func program(_ id: String) -> TrainingProgram? { programs.first { $0.id == id } }

    func setActive(_ id: String) {
        guard programs.contains(where: { $0.id == id }) else { return }
        activeProgramId = id
        if programsAreDefault { savePrograms() }
        setProfile([("activeProgram", id)])
    }

    // программа из каталога или подбора → в «Мои» и сразу активная
    @discardableResult
    func adopt(_ p: TrainingProgram) -> String {
        var copy = p
        copy.id = "my_" + Fmt.newId()
        copy.recommended = false
        programs.append(copy)
        savePrograms()
        setActive(copy.id)
        return copy.id
    }

    func replaceProgram(_ p: TrainingProgram) {
        if let i = programs.firstIndex(where: { $0.id == p.id }) {
            programs[i] = p
        } else {
            programs.append(p)
        }
        savePrograms()
    }

    func duplicateProgram(_ id: String) {
        guard var p = program(id) else { return }
        p.id = "my_" + Fmt.newId()
        p.name = p.name + tr(" (копия)", " (copy)")
        programs.append(p)
        savePrograms()
    }

    func deleteProgram(_ id: String) {
        programs.removeAll { $0.id == id }
        if programs.isEmpty {
            programs = DataStore.parsePrograms(DataStore.resource("default_program"))
        }
        savePrograms()
        if !programs.contains(where: { $0.id == activeProgramId }), let first = programs.first {
            setActive(first.id)
        }
    }

    func newEmptyProgram() -> TrainingProgram {
        var p = TrainingProgram.empty(id: "my_" + Fmt.newId(), name: tr("Моя программа", "My program"))
        p.goal = goal.isEmpty ? "mass" : goal
        p.level = level.isEmpty ? "intermediate" : level
        return p
    }

    func muscleList(_ d: PlanDay) -> [String] {
        if !d.muscles.isEmpty { return d.muscles }
        var list: [String] = []
        for e in d.exercises {
            for m in library[e.id]?.primary ?? [] where !list.contains(m) { list.append(m) }
        }
        return list
    }

    func libraryGroups() -> [String] {
        var seen: [String] = []
        for id in libraryOrder {
            if let g = library[id]?.group, !seen.contains(g) { seen.append(g) }
        }
        return seen
    }
}

// MARK: - Анкета и подбор программы (как Generator на компьютере)

struct Questionnaire {
    var name = ""
    var sex = ""
    var age = 0
    var weight: Double = 0
    var height: Double = 0
    var goal = ""
    var level = ""
    var days = 3
    var weekDays: [Int] = []          // выбранные дни недели (0 — понедельник)
    var perKg: Double = 1.8
    var customPerKg = false
}

enum Generator {
    private static let slots: [String: [String]] = [
        "squat": ["squat", "hack_squat", "leg_press", "goblet_squat"],
        "hinge": ["romanian_dl", "deadlift", "hyperext"],
        "lunge": ["bulgarian", "lunges"],
        "hpush": ["bench", "db_press", "incline_press", "dips"],
        "incline": ["incline_press", "db_press"],
        "vpush": ["db_ohp", "ohp"],
        "hpull": ["barbell_row", "seated_row", "db_row"],
        "vpull": ["pullup", "lat_pulldown", "close_pulldown"],
        "quad": ["leg_ext"],
        "ham": ["leg_curl", "seated_leg_curl"],
        "calf": ["calf_raise", "seated_calf"],
        "glute": ["hip_thrust", "glute_bridge"],
        "biceps": ["ez_curl", "db_curl", "hammer_curl", "preacher_curl"],
        "triceps": ["pushdown", "french_press", "close_bench"],
        "side": ["lateral_raise"],
        "rear": ["face_pull", "rear_delt_fly"],
        "chest_iso": ["cable_fly", "pec_deck"],
        "traps": ["shrug"],
        "core": ["crunch", "leg_raise", "plank", "russian_twist"],
        "forearm": ["wrist_curl", "reverse_wrist", "forearms"]
    ]

    private static let easy: [String: String] = [
        "squat": "leg_press", "hinge": "romanian_dl", "hpush": "db_press",
        "vpush": "db_ohp", "hpull": "seated_row", "vpull": "lat_pulldown"
    ]

    private static let compound: Set<String> = ["squat", "hinge", "lunge", "hpush", "incline", "vpush", "hpull", "vpull", "glute"]

    private static let templates: [String: [String]] = [
        "FB_A": ["squat", "hpush", "vpull", "side", "ham", "core"],
        "FB_B": ["hinge", "vpush", "hpull", "lunge", "triceps", "core:1"],
        "FB_C": ["squat:1", "incline", "hpull:1", "rear", "biceps", "calf"],
        "UP_1": ["hpush", "hpull", "vpush", "vpull:1", "biceps", "triceps"],
        "UP_2": ["incline", "vpull", "hpull:1", "side", "rear", "biceps:2", "triceps:1"],
        "LO_1": ["squat", "hinge", "squat:2", "ham", "calf", "core"],
        "LO_2": ["hinge:1", "squat:1", "lunge", "ham:1", "calf:1", "core:1"],
        "PUSH": ["hpush", "incline", "vpush", "side", "chest_iso", "triceps", "triceps:1"],
        "PULL": ["vpull", "hpull", "hpull:1", "rear", "traps", "biceps", "biceps:2"],
        "LEGS": ["squat", "hinge", "squat:2", "quad", "ham", "calf", "core"],
        "PUSH2": ["vpush:1", "hpush:1", "hpush:3", "side", "chest_iso:1", "triceps:1"],
        "PULL2": ["vpull:1", "hpull:2", "hinge:1", "rear:1", "biceps:1", "forearm"],
        "LEGS2": ["squat:1", "lunge", "glute", "ham:1", "quad", "calf:1", "core:1"],
        "CHEST": ["hpush", "incline", "hpush:1", "chest_iso", "hpush:3"],
        "BACK": ["hinge:1", "vpull", "hpull", "hpull:1", "traps"],
        "SHOULD": ["vpush:1", "vpush", "side", "rear:1", "rear"],
        "ARMS": ["biceps", "triceps:2", "biceps:2", "triceps:1", "biceps:3", "triceps", "forearm"],
        "ARMS_SH": ["side", "rear", "biceps", "triceps", "biceps:2", "triceps:1"],
        "GLUTE": ["glute", "hinge", "lunge", "ham:1", "glute:1", "calf"],
        "LEGQ": ["squat", "squat:2", "lunge:1", "quad", "calf", "core"]
    ]

    private static let dayNames: [String: (String, String)] = [
        "FB_A": ("Тело A", "Всё тело · A"), "FB_B": ("Тело B", "Всё тело · B"), "FB_C": ("Тело C", "Всё тело · C"),
        "UP_1": ("Верх", "Верх · 1"), "UP_2": ("Верх", "Верх · 2"), "LO_1": ("Низ", "Низ · 1"), "LO_2": ("Низ", "Низ · 2"),
        "PUSH": ("Push", "Грудь + плечи + трицепс"), "PULL": ("Pull", "Спина + бицепс"), "LEGS": ("Ноги", "Ноги + пресс"),
        "PUSH2": ("Push", "Плечи + грудь + трицепс"), "PULL2": ("Pull", "Спина + бицепс · 2"), "LEGS2": ("Ноги", "Ноги + ягодицы"),
        "CHEST": ("Грудь", "Грудь"), "BACK": ("Спина", "Спина"), "SHOULD": ("Плечи", "Плечи"), "ARMS": ("Руки", "Руки"),
        "ARMS_SH": ("Руки", "Плечи + руки"), "GLUTE": ("Ягодицы", "Ягодицы + бицепс бедра"), "LEGQ": ("Ноги", "Квадрицепсы + ягодицы")
    ]

    private static func variants(_ days: Int, female: Bool) -> [(String, [String])] {
        switch days {
        case 2:
            return [("Всё тело A/B", ["FB_A", "FB_B"]),
                    ("Верх / Низ", ["UP_1", "LO_1"]),
                    female ? ("Ягодицы + всё тело", ["GLUTE", "FB_A"]) : ("Всё тело: база", ["FB_C", "FB_B"])]
        case 3:
            return [("Всё тело A/B/C", ["FB_A", "FB_B", "FB_C"]),
                    ("Push / Pull / Legs", ["PUSH", "PULL", "LEGS"]),
                    female ? ("Ноги ×2 + верх", ["GLUTE", "UP_1", "LEGQ"]) : ("Верх / Низ / Всё тело", ["UP_1", "LO_1", "FB_C"])]
        case 4:
            return [("Верх / Низ", ["UP_1", "LO_1", "UP_2", "LO_2"]),
                    ("Push / Pull / Legs + Верх", ["PUSH", "PULL", "LEGS", "UP_2"]),
                    female ? ("Акцент на ягодицы", ["GLUTE", "UP_1", "LEGQ", "UP_2"]) : ("Push / Pull / Legs + Руки", ["PUSH", "PULL", "LEGS", "ARMS_SH"])]
        case 5:
            return [("Верх / Низ + Push / Pull / Legs", ["UP_1", "LO_1", "PULL", "LEGS", "PUSH"]),
                    ("Сплит по группам мышц", ["CHEST", "BACK", "LEGS", "SHOULD", "ARMS"]),
                    female ? ("Ягодицы ×2 + верх ×3", ["GLUTE", "UP_1", "LEGQ", "UP_2", "FB_C"]) : ("Верх / Низ ×2 + руки", ["UP_1", "LO_1", "UP_2", "LO_2", "ARMS_SH"])]
        default:
            return [("Push / Pull / Legs ×2", ["PUSH", "PULL", "LEGS", "PUSH2", "PULL2", "LEGS2"]),
                    ("Верх / Низ ×3", ["UP_1", "LO_1", "UP_2", "LO_2", "PUSH2", "LEGS2"]),
                    female ? ("Ягодицы + верх ×2", ["GLUTE", "UP_1", "LEGQ", "UP_2", "GLUTE", "FB_C"]) : ("Сплит по группам + всё тело", ["CHEST", "BACK", "LEGS", "SHOULD", "ARMS", "FB_C"])]
        }
    }

    static func schedule(_ days: Int) -> [Int] {
        switch days {
        case 2: return [0, 3]
        case 3: return [0, 2, 4]
        case 4: return [0, 1, 3, 4]
        case 5: return [0, 1, 3, 4, 5]
        default: return [0, 1, 2, 3, 4, 5]
        }
    }

    static func generate(_ q: Questionnaire) -> [TrainingProgram] {
        var days = max(2, min(6, q.days))
        var sched = schedule(days)
        let chosen = Array(Set(q.weekDays.filter { $0 >= 0 && $0 < 7 })).sorted()
        if chosen.count >= 2 && chosen.count <= 6 {
            sched = chosen
            days = chosen.count
        }
        let name = q.name.trimmingCharacters(in: .whitespaces)
        var result: [TrainingProgram] = []
        for (vi, v) in variants(days, female: q.sex == "f").enumerated() {
            var p = TrainingProgram.empty(id: "gen_" + Fmt.newId(), name: (name.isEmpty ? "" : name + " · ") + localizedContent(v.0))
            p.goal = q.goal
            p.level = q.level
            p.place = "gym"
            p.recommended = vi == 0
            for k in 0..<min(v.1.count, sched.count) {
                fillDay(&p.days[sched[k]], v.1[k], q)
            }
            p.description = "\(days) " + tr(Fmt.plural(days, "тренировка", "тренировки", "тренировок") + " в неделю · ", days == 1 ? "workout per week · " : "workouts per week · ") +
                Names.goal(q.goal) + " · " + Names.level(q.level)
            result.append(p)
        }
        return result
    }

    private static func fillDay(_ day: inout PlanDay, _ template: String, _ q: Questionnaire) {
        let names = dayNames[template] ?? ("День", "Тренировка")
        day.short = names.0
        day.focus = names.1
        day.exercises = []
        day.muscles = []
        let maxEx = q.level == "beginner" ? 5 : (q.level == "advanced" ? 7 : 6)
        let isoLimit = q.goal == "strength" ? 2 : 99
        var isoCount = 0
        var first = true
        for token in templates[template] ?? [] {
            if day.exercises.count >= maxEx { break }
            var slot = token
            var variant = 0
            if let colon = token.firstIndex(of: ":") {
                slot = String(token[..<colon])
                variant = Int(token[token.index(after: colon)...]) ?? 0
            }
            let isCompound = compound.contains(slot)
            if !isCompound && slot != "core" && isoCount >= isoLimit { continue }
            guard let id = pick(slot, variant, q, day) else { continue }
            let s = scheme(slot, isCompound, first, q, id)
            if isCompound { first = false } else if slot != "core" { isoCount += 1 }
            day.exercises.append(PlanExercise(id: id, sets: s.0, reps: s.1, note: ""))
        }
        if q.goal == "fat" { day.exercises.append(PlanExercise(id: "cardio", sets: 1, reps: "20–30 мин", note: "")) }
        var notes: [String] = []
        switch q.goal {
        case "strength": notes.append("Отдых между тяжёлыми подходами 2–4 минуты.")
        case "fat": notes.append("Отдых 45–60 секунд, в конце — кардио.")
        case "tone": notes.append("Отдых между подходами 60–90 секунд.")
        default: notes.append("Отдых между подходами 1,5–2 минуты.")
        }
        if q.age >= 45 { notes.append("Начинай с 10 минут разминки и лёгких подходов.") }
        if q.age > 0 && q.age < 18 { notes.append("Сначала техника, потом рабочие веса — лучше под присмотром тренера.") }
        day.notes = notes
    }

    private static func pick(_ slot: String, _ variant: Int, _ q: Questionnaire, _ day: PlanDay) -> String? {
        guard let cands = slots[slot], !cands.isEmpty else { return nil }
        var order: [String] = []
        if q.level == "beginner" && variant == 0, let e = easy[slot] { order.append(e) }
        for k in 0..<cands.count { order.append(cands[(variant + k) % cands.count]) }
        for id in order {
            var candidate = id
            if candidate == "deadlift" && (q.age >= 45 || q.level == "beginner") { candidate = "romanian_dl" }
            if !day.exercises.contains(where: { $0.id == candidate }) { return candidate }
        }
        return nil
    }

    private static func scheme(_ slot: String, _ isCompound: Bool, _ first: Bool, _ q: Questionnaire, _ id: String) -> (Int, String) {
        if slot == "core" {
            return (3, id == "plank" ? "30–60 с" : (q.goal == "fat" ? "15–20" : "12–15"))
        }
        var sets: Int
        var reps: String
        switch q.goal {
        case "strength":
            if isCompound {
                sets = first ? 5 : 4
                reps = first ? "3–5" : "5–6"
                if q.level == "beginner" { reps = "5" }
                if q.age >= 45 || (q.age > 0 && q.age < 18) { reps = "6–8" }
            } else {
                sets = 3
                reps = "8–10"
            }
        case "fat", "tone":
            sets = 3
            reps = isCompound ? "10–12" : "12–15"
        default:
            if isCompound {
                sets = 4
                reps = first ? "6–8" : "8–10"
            } else {
                sets = 3
                reps = "10–12"
            }
        }
        if q.level == "beginner" { sets = min(sets, 3) }
        if q.level == "advanced" && isCompound { sets = min(5, sets + 1) }
        return (sets, reps)
    }
}

// MARK: - Оценка программы от 0 до 10 (как ProgramRater на компьютере)

struct ScoreItem: Identifiable {
    let id = UUID()
    var level: Int        // 1 — хорошо, 0 — можно лучше, −1 — проблема
    var text: String
}

struct ScorePart: Identifiable {
    var name: String
    var value: Double
    var weight: Double
    var id: String { name }
}

struct ProgramScore {
    var total: Double = 0
    var verdict = ""
    var goal = ""
    var level = ""
    var days = 0
    var totalSets = 0
    var maxSessionSets = 0
    var penalty: Double = 0
    var parts: [ScorePart] = []
    var items: [ScoreItem] = []
    var sets = Array(repeating: 0.0, count: Rater.groupCount)
    var freq = Array(repeating: 0, count: Rater.groupCount)
    var lo = Array(repeating: 0.0, count: Rater.groupCount)
    var hi = Array(repeating: 0.0, count: Rater.groupCount)

    mutating func add(_ level: Int, _ text: String) { items.append(ScoreItem(level: level, text: text)) }
}

enum Rater {
    static let groupCount = 9
    static let groups = [tr("Грудь", "Chest"), tr("Спина", "Back"), tr("Плечи", "Shoulders"), tr("Бицепс", "Biceps"), tr("Трицепс", "Triceps"), tr("Квадрицепсы", "Quads"), tr("Ягодицы и бицепс бедра", "Glutes and hamstrings"), tr("Икры", "Calves"), tr("Пресс", "Abs")]
    private static let groupAcc = [tr("грудь", "chest"), tr("спину", "back"), tr("плечи", "shoulders"), tr("бицепс", "biceps"), tr("трицепс", "triceps"), tr("квадрицепсы", "quads"), tr("ягодицы и бицепс бедра", "glutes and hamstrings"), tr("икры", "calves"), tr("пресс", "abs")]
    static let major = [true, true, true, false, false, true, true, false, false]
    private static let advice = [
        tr("жим лёжа, жим гантелей на наклонной или отжимания на брусьях", "bench press, incline dumbbell press or dips"),
        tr("подтягивания или тягу верхнего блока и тягу в наклоне", "pull-ups or pulldowns and bent-over rows"),
        tr("жим стоя и махи гантелями в стороны", "overhead presses and lateral raises"),
        tr("сгибания рук со штангой или гантелями", "barbell or dumbbell curls"),
        tr("разгибания рук на блоке или французский жим", "triceps pushdowns or lying triceps extensions"),
        tr("присед, жим ногами или выпады", "squats, leg presses or lunges"),
        tr("румынскую тягу, ягодичный мост или сгибания ног", "Romanian deadlifts, glute bridges or leg curls"),
        tr("подъёмы на носки стоя и сидя", "standing and seated calf raises"),
        tr("подъём ног в висе, скручивания или планку", "hanging leg raises, crunches or planks")
    ]

    static func groupOf(_ muscle: String) -> Int {
        let m = muscle.lowercased().trimmingCharacters(in: .whitespaces)
        if m.contains("бицепс бедра") || m.contains("ягод") { return 6 }
        if m.contains("груд") { return 0 }
        if m.contains("широч") || m.contains("середина спины") || m.contains("ромб") || m.contains("кругл") || m == "спина" { return 1 }
        if m.contains("дельт") || m == "плечи" { return 2 }
        if m.contains("бицепс") || m.contains("плечевая") || m.contains("плечелуч") { return 3 }
        if m.contains("трицепс") { return 4 }
        if m.contains("квадр") { return 5 }
        if m.contains("икр") || m.contains("камбал") { return 7 }
        if m.contains("пресс") || m.contains("косые") || m.contains("живот") || m == "кор" { return 8 }
        return -1
    }

    static func parseReps(_ reps: String) -> Double {
        let r = reps.lowercased().trimmingCharacters(in: .whitespaces)
        if r.contains("мин") || r.contains("сек") || r.hasSuffix(" с") || r.hasSuffix(" с.") { return 0 }
        if r.contains("отказ") { return 12 }
        var nums: [Int] = []
        var cur = ""
        for ch in r {
            if ch.isASCII && ch.isNumber {
                if cur.count < 5 { cur.append(ch) }
            } else if !cur.isEmpty {
                nums.append(Int(cur) ?? 0)
                cur = ""
            }
        }
        if !cur.isEmpty { nums.append(Int(cur) ?? 0) }
        if nums.isEmpty { return 0 }
        if nums.count == 1 { return Double(nums[0]) }
        return Double(nums[0] + nums[1]) / 2
    }

    static func setsNum(_ v: Double) -> String { Fmt.show((v * 2).rounded() / 2) }

    static func setsWord(_ v: Double) -> String {
        let r = (v * 2).rounded() / 2
        if abs(r - r.rounded()) > 0.01 { return tr("подхода", "sets") }
        return Fmt.plural(Int(r.rounded()), tr("подход", "set"), tr("подхода", "sets"), tr("подходов", "sets"))
    }

    private static func clamp(_ v: Double) -> Double { max(0, min(10, v)) }

    @MainActor
    static func rate(_ p: TrainingProgram, store: DataStore) -> ProgramScore {
        var s = ProgramScore()
        let goal = !p.goal.isEmpty ? p.goal : (!store.goal.isEmpty ? store.goal : "mass")
        let level = !p.level.isEmpty ? p.level : (!store.level.isEmpty ? store.level : "intermediate")
        s.goal = goal
        s.level = level

        var day = Array(repeating: Array(repeating: 0.0, count: groupCount), count: 7)
        var pattern: [String: Double] = [:]
        var push = 0, pull = 0, cardioDays = 0, heavy = 0, hyper = 0, counted = 0, maxEx = 0
        for di in 0..<7 {
            let d = p.days[di]
            if d.isRest { continue }
            s.days += 1
            var session = 0
            var cardio = false
            maxEx = max(maxEx, d.exercises.count)
            for e in d.exercises {
                let sets = max(1, e.sets)
                session += sets
                let info = store.library[e.id]
                let pat = info?.pattern ?? ""
                if !pat.isEmpty { pattern[pat, default: 0] += Double(sets) }
                if pat == "hpush" || pat == "vpush" { push += sets }
                if pat == "hpull" || pat == "vpull" { pull += sets }
                if info?.group == "Кардио" || info?.kind == "cardio" {
                    cardio = true
                    continue
                }
                var prim: [Int] = []
                for m in info?.primary ?? [] {
                    let g = groupOf(m)
                    if g >= 0 && !prim.contains(g) { prim.append(g) }
                }
                var sec: [Int] = []
                for m in info?.secondary ?? [] {
                    let g = groupOf(m)
                    if g >= 0 && !prim.contains(g) && !sec.contains(g) { sec.append(g) }
                }
                for g in prim { day[di][g] += Double(sets) }
                for g in sec { day[di][g] += Double(sets) * 0.5 }
                let reps = parseReps(e.reps)
                if reps > 0 {
                    counted += sets
                    if info?.kind == "base" && reps <= 6 { heavy += sets }
                    if reps >= 6 && reps <= 15 { hyper += sets }
                }
            }
            s.totalSets += session
            s.maxSessionSets = max(s.maxSessionSets, session)
            if cardio { cardioDays += 1 }
        }

        if s.days == 0 {
            s.total = 0
            s.verdict = tr("Нет тренировок", "No training")
            s.add(-1, tr("В программе нет ни одного тренировочного дня — включи хотя бы 2–3 дня.", "There is no training day in the program, but at least two or three days."))
            return s
        }

        for g in 0..<groupCount {
            for di in 0..<7 {
                s.sets[g] += day[di][g]
                if day[di][g] >= 2 { s.freq[g] += 1 }
            }
        }

        // оптимальный объём под цель и уровень
        let base: [Double]
        switch goal {
        case "strength", "fat": base = [6, 16, 3, 12]
        case "tone": base = [8, 18, 4, 14]
        default: base = [10, 20, 6, 16]
        }
        var majLo = base[0], majHi = base[1], minLo = base[2], minHi = base[3]
        if level == "beginner" {
            majLo -= 2
            majHi -= 2
            minLo -= 2
            minHi -= 2
        } else if level == "advanced" {
            majHi += 4
            minHi += 2
        }
        for g in 0..<groupCount {
            s.lo[g] = major[g] ? majLo : minLo
            s.hi[g] = major[g] ? majHi : minHi
        }
        s.lo[7] = max(2, minLo - 2)
        s.lo[8] = 3
        s.hi[8] = 16

        // 1. объём
        var vs = 0.0, vw = 0.0
        for g in 0..<groupCount {
            let v = s.sets[g], lo = s.lo[g], hi = s.hi[g]
            let sc = v >= lo && v <= hi ? 1 : (v < lo ? v / lo : max(0.3, 1 - (v - hi) / hi))
            let w: Double = major[g] ? 2 : 1
            vs += sc * w
            vw += w
            let range = setsNum(lo) + "–" + setsNum(hi)
            if v < lo * 0.5 {
                if major[g] {
                    s.add(-1, tr("Мало нагрузки на ", "Not enough load on ") + groupAcc[g] + ": " + setsNum(v) + " " + setsWord(v) + tr(" в неделю, а нужно ", " a week, but I need ") + range + tr(". Добавь ", "Add ") + advice[g] + ".")
                } else if v < 0.5 {
                    s.add(0, groups[g] + tr(" отдельно не тренируется. Если хочешь развить — добавь ", " You don't train separately. If you want to develop, add ") + advice[g] + ".")
                }
            } else if v < lo {
                s.add(0, groups[g] + ": " + setsNum(v) + " " + setsWord(v) + tr(" в неделю — чуть меньше оптимума (", " A week - a little less than the optimum (") + range + ").")
            } else if v > hi * (major[g] ? 1.4 : 1.6) {
                s.add(-1, tr("Слишком много на ", "Too much for ") + groupAcc[g] + ": " + setsNum(v) + " " + setsWord(v) + tr(" в неделю (норма ", " per week (nominal) ") + range + tr(") — мышцы не успеют восстановиться.", ") is the muscle that will not recover."))
            } else if v > hi {
                s.add(0, groups[g] + ": " + setsNum(v) + " " + setsWord(v) + tr(" — у верхней границы (", " - at the upper border (") + range + tr("), следи за восстановлением.", "), watch the recovery."))
            }
        }
        let volume = 10 * vs / vw
        var majorOk = true
        for g in 0..<groupCount where major[g] && (s.sets[g] < s.lo[g] || s.sets[g] > s.hi[g] * 1.4) { majorOk = false }
        if majorOk { s.add(1, tr("Объём на крупные мышцы в оптимуме: ", "The big muscles in the optimum: ") + setsNum(majLo) + "–" + setsNum(majHi) + tr(" подходов в неделю.", " sets per week.")) }

        // 2. частота
        var fs = 0.0
        var fn = 0
        var once: [String] = []
        for g in 0..<groupCount {
            if !major[g] || s.sets[g] < 1 { continue }
            fn += 1
            if s.freq[g] >= 2 {
                fs += 1
            } else {
                fs += goal == "fat" || goal == "tone" ? 0.7 : 0.45
                once.append(groups[g].lowercased())
            }
        }
        let freq = fn > 0 ? 10 * fs / Double(fn) : 0
        if !once.isEmpty {
            s.add(0, Fmt.cap(once.joined(separator: ", ")) + " — " + (once.count == 1 ? tr("тренируется", "Training") : tr("тренируются", "Training")) + tr(" 1 раз в неделю. Для роста лучше 2 раза: раздели подходы на два дня.", " It's better for growth twice: split the sets for two days."))
        } else if fn > 0 {
            s.add(1, tr("Крупные мышцы нагружаются 2 и больше раз в неделю — оптимально для роста.", "The large muscles are loaded 2 times or more per week, optimal for growth."))
        }

        // 3. баланс
        var bal = 10.0
        if push + pull > 0 {
            let r = push == 0 ? 3 : Double(pull) / Double(push)
            if r < 0.6 {
                bal -= 3.5
                s.add(-1, tr("Жимов \(push) ","\(push) pushing ") + setsWord(Double(push)) + tr(", а тяг только \(pull). Такой перекос сутулит и перегружает плечи — добавь тяги для спины.",", but only \(pull) pulling sets. Add rows or pulldowns to balance the workload."))
            } else if r < 0.85 {
                bal -= 1.5
                s.add(0, tr("Жимов немного больше, чем тяг (\(push) против \(pull)). Лучше поровну или с перевесом тяг.","Slightly more pushes than pulls (\(push) vs \(pull)). Aim for equal volume or slightly more pulls."))
            } else if r > 2.2 && push < 6 {
                bal -= 1.5
                s.add(0, tr("Тяг заметно больше, чем жимов — грудь и трицепс отстают. Добавь жим лёжа или отжимания.", "The tension is markedly greater than the pushes, the chest and the triceps are behind you."))
            } else {
                s.add(1, tr("Жимы и тяги сбалансированы: \(push) и \(pull) подходов.","Push and pull volume is balanced: \(push) and \(pull) sets."))
            }
        }
        let quad = s.sets[5], post = s.sets[6], upper = s.sets[0] + s.sets[1] + s.sets[2], legs = quad + post
        if upper > 0 && legs < upper * 0.3 {
            bal -= 3
            s.add(-1, tr("Ноги почти не тренируются: ", "The legs are barely trained: ") + setsNum(legs) + " " + setsWord(legs) + tr(" против ", " v. ") + setsNum(upper) + tr(" на верх тела. Ноги — самые большие мышцы, их нельзя пропускать.", " The legs are the largest muscles, and they can't be missed."))
        } else if quad >= 2 && post >= 2 {
            let qr = post / quad
            if qr < 0.5 {
                bal -= 1.5
                s.add(0, tr("Задняя поверхность бедра отстаёт от квадрицепсов — добавь румынскую тягу или сгибания ног.", "The back surface of the thigh is behind the quadriceps, adding Romanian thrust or leg bend."))
            } else if qr > 3 && goal != "tone" {
                bal -= 1
                s.add(0, tr("Квадрицепсам мало работы по сравнению с ягодицами — добавь присед или жим ногами.", "Quadriceps are not much work compared to butts — add a seat or a foot."))
            }
        }
        let hasRear = p.days.contains { d in d.exercises.contains { ["face_pull", "rear_delt_fly", "band_pull_apart"].contains($0.id) } }
        if push >= 14 && !hasRear {
            bal -= 0.7
            s.add(0, tr("Много жимов — добавь лицевую тягу или разведения на задние дельты: это бережёт плечевые суставы.", "Many cleavages are added to the face or rear deltas: it preserves the shoulder joints."))
        }
        bal = clamp(bal)

        // 4. базовые движения
        let needKeys = ["squat", "hinge", "hpush", "vpush", "hpull", "vpull"]
        let needNames = [
            tr("присед или жим ногами", "squat or leg press"),
            tr("наклон с прямой спиной (румынская или становая тяга, ягодичный мост)", "Slide with straight back (Romanian or rail drive, axle)"),
            tr("горизонтальный жим (жим лёжа, отжимания)", "horizontal cleavage (squeezing, push-ups)"),
            tr("жим вверх (жим стоя или сидя)", "standing or seated overhead press"),
            tr("горизонтальная тяга (тяга в наклоне, тяга блока к поясу)", "horizontal traction (height, pack to belt)"),
            tr("вертикальная тяга (подтягивания, тяга верхнего блока)", "vertical traction (heighting, upper unit)")
        ]
        var cov = 10.0
        var missing: [String] = []
        for i in 0..<needKeys.count {
            var have = pattern[needKeys[i]] ?? 0
            if needKeys[i] == "squat" { have += pattern["lunge"] ?? 0 }
            if have < 1 {
                missing.append(needNames[i])
                cov -= 1.4
            }
        }
        if !missing.isEmpty {
            s.add(missing.count >= 3 ? -1 : 0, tr("Не хватает ", "Missing ") + (missing.count == 1 ? tr("базового движения", "of the base traffic") : tr("базовых движений", "Basic movements")) + ": " + missing.joined(separator: "; ") + ".")
        } else {
            s.add(1, tr("Есть все базовые движения: присед, наклон, жимы и тяги.", "All major movement patterns are covered — squat, hinge, push and pull."))
        }
        if s.sets[8] < 2 {
            cov -= 0.8
            s.add(0, tr("Нет упражнений на пресс и корпус — добавь планку или подъём ног на 2–3 подхода.", "No exercise on the press and the building - add a bar or foot up on a 2-3 set."))
        }
        cov = clamp(cov)

        // 5. восстановление
        var rec = 10.0
        if s.days == 1 {
            rec -= 4
            s.add(-1, tr("Одна тренировка в неделю — слишком редко для прогресса. Лучше 2–4.", "One exercise a week is too rare for progress."))
        }
        if s.days == 7 {
            rec -= 4
            s.add(-1, tr("Нет ни одного дня отдыха — мышцы растут, пока отдыхают.", "There is no day of rest, but muscles grow while they rest."))
        } else if s.days == 6 && level == "beginner" {
            rec -= 2
            s.add(0, tr("6 тренировок в неделю — много для новичка: 3–4 дня дадут тот же рост с меньшей усталостью.", "Six workouts a week are much for a newcomer: three or four days will be the same as the one with less fatigue."))
        }
        let minutes = Int((Double(s.maxSessionSets) * 2.6 / 5).rounded()) * 5
        if s.maxSessionSets > 32 {
            rec -= 2.5
            s.add(-1, tr("Самая длинная тренировка — \(s.maxSessionSets) подходов (≈\(minutes) мин). После 25–30 подходов качество падает — раздели её на два дня.","Longest workout: \(s.maxSessionSets) sets (≈\(minutes) min). Consider splitting it into two days to maintain quality beyond 25–30 sets."))
        } else if s.maxSessionSets > 26 {
            rec -= 1
            s.add(0, tr("Самая длинная тренировка — \(s.maxSessionSets) подходов (≈\(minutes) мин): это на грани.","Longest workout: \(s.maxSessionSets) sets (≈\(minutes) min). Close to the upper limit."))
        }
        let avg = Double(s.totalSets) / Double(s.days)
        if avg < 8 && goal != "fat" && s.days >= 2 {
            rec -= 1
            s.add(0, tr("Тренировки короткие — в среднем \(Int(avg.rounded())) подходов. Можно добавить 1–2 упражнения.","Short workouts average \(Int(avg.rounded())) sets. Consider adding 1–2 exercises."))
        }
        if maxEx > 10 {
            rec -= 1
            s.add(0, tr("В одной тренировке больше 10 упражнений — лучше меньше упражнений, но больше подходов в главных.", "In one exercise, more than 10 exercises are better than exercises, but more sets are in the main."))
        }
        var overlaps = 0
        var overlapText: [String] = []
        for di in 0..<7 {
            let next = (di + 1) % 7
            if p.days[di].isRest || p.days[next].isRest { continue }
            for g in 0..<groupCount where major[g] && day[di][g] >= 5 && day[next][g] >= 5 {
                overlaps += 1
                if overlapText.count < 2 {
                    overlapText.append(groups[g].lowercased() + " — " + Days.short[di].lowercased() + " и " + Days.short[next].lowercased())
                }
            }
        }
        if overlaps > 0 {
            rec -= Double(min(3, overlaps))
            s.add(overlaps >= 3 ? -1 : 0, tr("Одни и те же мышцы два дня подряд: ", "Same muscles two days in a row: ") + overlapText.joined(separator: "; ") + tr(". Мышце нужно около 48 часов на восстановление.", "The muscle needs about 48 hours to recover."))
        }
        if rec >= 9.5 {
            s.add(1, tr("Нагрузка и отдых в балансе: \(s.days) ","Balanced training and rest: \(s.days) ") + Fmt.plural(s.days, tr("тренировка", "workout"), tr("тренировки", "workouts"), tr("тренировок", "workouts")) + tr(" в неделю, до \(s.maxSessionSets) подходов за раз."," per week, up to \(s.maxSessionSets) sets per workout."))
        }
        rec = clamp(rec)

        // 6. под цель
        var fit = 10.0
        switch goal {
        case "strength":
            if heavy == 0 {
                fit -= 6
                s.add(-1, tr("Для силы нужны тяжёлые подходы на 3–6 повторений в базовых упражнениях — сейчас их нет.", "The power needs heavy sets to 3–6 repeats in basic exercises, but they are not now."))
            } else if heavy < 9 {
                fit -= 2
                s.add(0, tr("Тяжёлых подходов (3–6 повторений) всего \(heavy) — для силы лучше от 9 в неделю.","Only \(heavy) heavy sets (3–6 reps). Aim for at least 9 per week for strength."))
            } else {
                s.add(1, tr("\(heavy) тяжёлых подходов на 3–6 повторений в базе — то, что нужно для силы.","\(heavy) heavy compound sets of 3–6 reps support strength gains."))
            }
        case "fat":
            if cardioDays == 0 {
                fit -= 3
                s.add(0, tr("Для похудения добавь кардио 2–3 раза в неделю по 20–30 минут или быструю ходьбу.", "For weight loss, add cardio 2 - 3 times a week for 20 - 30 minutes or walk fast."))
            } else {
                s.add(1, tr("Кардио \(cardioDays) ","Cardio \(cardioDays) ") + Fmt.plural(cardioDays, tr("раз", "times"), tr("раза", "times"), tr("раз", "times")) + tr(" в неделю — помогает тратить калории.", " The week helps to spend calories."))
            }
            if counted < 20 {
                fit -= 2
                s.add(0, tr("На похудении важно сохранить силовые — иначе вместе с жиром уходят мышцы.", "It is important to keep the power in the skin, or the muscle leaves with the fat."))
            }
        case "mass":
            let share = counted > 0 ? Double(hyper) / Double(counted) : 0
            let pct = Int((share * 100).rounded())
            if counted == 0 {
                fit -= 4
            } else if share < 0.5 {
                fit -= 3
                s.add(0, tr("Для роста мышц лучше, чтобы большинство подходов было на 6–15 повторений (сейчас \(pct)%).","For muscle growth, aim for most sets in the 6–15 rep range (currently \(pct)%)."))
            } else {
                s.add(1, tr("\(pct)% подходов — на 6–15 повторений: оптимально для роста мышц.","\(pct)% of sets are in the 6–15 rep range for muscle growth."))
            }
        default:
            if counted == 0 { fit -= 4 } else { s.add(1, tr("Повторения и объём подходят для формы и тонуса.", "Repeats and volumes are appropriate for shape and tone.")) }
        }
        fit = clamp(fit)

        // итог
        s.parts = [
            ScorePart(name: tr("Объём", "Volume"), value: volume, weight: 0.25),
            ScorePart(name: tr("Частота", "Frequency"), value: freq, weight: 0.18),
            ScorePart(name: tr("Баланс", "Balance"), value: bal, weight: 0.2),
            ScorePart(name: tr("База", "Base"), value: cov, weight: 0.15),
            ScorePart(name: tr("Отдых", "Rest"), value: rec, weight: 0.10),
            ScorePart(name: tr("Под цель", "Goal"), value: fit, weight: 0.12)
        ]
        var sum = 0.0, wsum = 0.0
        for part in s.parts {
            sum += part.value * part.weight
            wsum += part.weight
        }
        let bad = s.items.filter { $0.level < 0 }.count
        let warn = s.items.filter { $0.level == 0 }.count
        s.penalty = 0.7 * Double(bad) + 0.2 * Double(warn)
        var total = sum / wsum - s.penalty
        if s.totalSets < 12 { total = min(total, 4) }
        s.total = (clamp(total) * 10).rounded() / 10
        if s.total >= 9 { s.verdict = tr("Отличная программа", "Great program.") }
        else if s.total >= 7.5 { s.verdict = tr("Хорошая программа", "Good program.") }
        else if s.total >= 6 { s.verdict = tr("Неплохо, но есть что улучшить", "Not bad, but there's something to improve.") }
        else if s.total >= 4 { s.verdict = tr("Есть заметные слабые места", "There are notable weaknesses.") }
        else { s.verdict = tr("Слабая программа", "Weak programme") }

        // сначала проблемы, потом советы, потом плюсы
        var sorted: [ScoreItem] = []
        for lv in -1...1 { sorted.append(contentsOf: s.items.filter { $0.level == lv }) }
        s.items = sorted
        return s
    }
}
