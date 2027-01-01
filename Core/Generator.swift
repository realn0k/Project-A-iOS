import Foundation

/// Answers from the program wizard.
struct Questionnaire {
    var name = ""
    var sex = ""
    var age = 25
    var weight = 70.0
    var height = 175.0
    var goal = "mass"
    var level = "beginner"
    var place = "gym"
    /// Weekdays, 0 is Monday.
    var weekdays: [Int] = [0, 2, 4]
}

/// Builds programs from movement slots. For a gym the rules are the ones of the Windows program,
/// so the same answers give the same program there.
enum Generator {
    /// A day is a list of slots; `:1` starts from the next exercise of the slot, so days differ.
    private static let templates: [String: [String]] = [
        "FB_A": ["squat", "hpush", "vpull", "side", "ham", "core"],
        "FB_B": ["hinge", "vpush", "hpull", "lunge", "triceps", "core:1"],
        "FB_C": ["squat:1", "incline", "hpull:1", "rear", "biceps", "calf"],
        "UP_1": ["hpush", "hpull", "vpush", "vpull:1", "biceps", "triceps"],
        "UP_2": ["incline", "vpull", "hpull:1", "side", "rear", "biceps:2", "triceps:1"],
        "LO_1": ["squat", "hinge", "squat:2", "ham", "calf", "core"],
        "LO_2": ["hinge:1", "squat:1", "lunge", "ham:1", "calf:1", "core:1"],
        "PUSH": ["hpush", "incline", "vpush", "side", "chest", "triceps", "triceps:1"],
        "PULL": ["vpull", "hpull", "hpull:1", "rear", "traps", "biceps", "biceps:2"],
        "LEGS": ["squat", "hinge", "squat:2", "quad", "ham", "calf", "core"],
        "PUSH2": ["vpush:1", "hpush:1", "hpush:3", "side", "chest:1", "triceps:1"],
        "PULL2": ["vpull:1", "hpull:2", "hinge:1", "rear:1", "biceps:1", "forearm"],
        "LEGS2": ["squat:1", "lunge", "glute", "ham:1", "quad", "calf:1", "core:1"],
        "CHEST": ["hpush", "incline", "hpush:1", "chest", "hpush:3"],
        "BACK": ["hinge:1", "vpull", "hpull", "hpull:1", "traps"],
        "SHOULD": ["vpush:1", "vpush", "side", "rear:1", "rear"],
        "ARMS": ["biceps", "triceps:2", "biceps:2", "triceps:1", "biceps:3", "triceps", "forearm"],
        "ARMS_SH": ["side", "rear", "biceps", "triceps", "biceps:2", "triceps:1"],
        "GLUTE": ["glute", "hinge", "lunge", "ham:1", "glute:1", "calf"],
        "LEGQ": ["squat", "squat:2", "lunge:1", "quad", "calf", "core"],
        "HOME_A": ["h_squat", "h_push", "h_pull", "h_glute", "core", "h_cardio"],
        "HOME_B": ["h_lunge", "h_push:1", "h_pull:1", "h_back", "core:2", "h_cardio:1"],
        "HOME_C": ["h_squat:1", "h_push:2", "h_pull", "h_glute:1", "core:1", "h_cardio:2"],
    ]

    private static let slots: [String: [String]] = [
        "squat": ["squat", "hack_squat", "leg_press", "goblet_squat"], "hinge": ["romanian_dl", "deadlift", "hyperext"], "lunge": ["bulgarian", "lunges"],
        "hpush": ["bench", "db_press", "incline_press", "dips"], "incline": ["incline_press", "db_press"], "vpush": ["db_ohp", "ohp"],
        "hpull": ["barbell_row", "seated_row", "db_row"], "vpull": ["pullup", "lat_pulldown", "close_pulldown"], "ham": ["leg_curl", "seated_leg_curl"],
        "calf": ["calf_raise", "seated_calf"], "glute": ["hip_thrust", "glute_bridge"], "biceps": ["ez_curl", "db_curl", "hammer_curl", "preacher_curl"],
        "triceps": ["pushdown", "french_press", "close_bench"], "rear": ["face_pull", "rear_delt_fly"], "chest": ["cable_fly", "pec_deck"],
        "side": ["lateral_raise"], "quad": ["leg_ext"], "traps": ["shrug"], "core": ["crunch", "leg_raise", "plank", "russian_twist"],
        "forearm": ["wrist_curl", "reverse_wrist", "forearms"],
        "h_squat": ["bw_squat", "jump_squat", "wall_sit"], "h_lunge": ["bw_lunges", "reverse_lunge"], "h_push": ["pushup", "pike_pushup", "diamond_pushup"],
        "h_pull": ["inverted_row", "superman"], "h_glute": ["glute_bridge", "frog_pump"], "h_back": ["superman", "dead_bug"],
        "h_cardio": ["jumping_jacks", "mountain_climber", "burpees"],
    ]

    /// What a beginner gets first.
    private static let easy: [String: String] = [
        "squat": "leg_press", "hinge": "romanian_dl", "hpush": "db_press", "vpush": "db_ohp", "hpull": "seated_row", "vpull": "lat_pulldown",
    ]
    private static let gentle: [String: String] = ["burpees": "jumping_jacks", "jump_squat": "bw_squat", "diamond_pushup": "knee_pushup", "pushup": "knee_pushup", "leg_raise": "crunch"]
    private static let compound: Set<String> = ["squat", "hinge", "lunge", "hpush", "incline", "vpush", "hpull", "vpull", "glute"]

    private struct Split {
        var name: String
        var days: [String]
        init(_ ru: String, _ en: String, _ days: String...) { name = L(ru, en); self.days = days }
    }

    /// The first one is the best for that many days.
    private static func splits(_ n: Int, female: Bool) -> [Split] {
        switch n {
        case 2:
            return [Split("Всё тело A/B", "Full body A/B", "FB_A", "FB_B"), Split("Верх / Низ", "Upper / Lower", "UP_1", "LO_1"),
                    female ? Split("Ягодицы + всё тело", "Glutes + full body", "GLUTE", "FB_A") : Split("Всё тело: база", "Full body: basics", "FB_C", "FB_B")]
        case 3:
            return [Split("Всё тело A/B/C", "Full body A/B/C", "FB_A", "FB_B", "FB_C"), Split("Push / Pull / Legs", "Push / Pull / Legs", "PUSH", "PULL", "LEGS"),
                    female ? Split("Ноги ×2 + верх", "Legs ×2 + upper", "GLUTE", "UP_1", "LEGQ") : Split("Верх / Низ / Всё тело", "Upper / Lower / Full body", "UP_1", "LO_1", "FB_C")]
        case 4:
            return [Split("Верх / Низ", "Upper / Lower", "UP_1", "LO_1", "UP_2", "LO_2"), Split("Push / Pull / Legs + Верх", "Push / Pull / Legs + Upper", "PUSH", "PULL", "LEGS", "UP_2"),
                    female ? Split("Акцент на ягодицы", "Glute focus", "GLUTE", "UP_1", "LEGQ", "UP_2") : Split("Push / Pull / Legs + Руки", "Push / Pull / Legs + Arms", "PUSH", "PULL", "LEGS", "ARMS_SH")]
        case 5:
            return [Split("Верх / Низ + Push / Pull / Legs", "Upper / Lower + Push / Pull / Legs", "UP_1", "LO_1", "PULL", "LEGS", "PUSH"),
                    Split("Сплит по группам мышц", "Body part split", "CHEST", "BACK", "LEGS", "SHOULD", "ARMS"),
                    female ? Split("Ягодицы ×2 + верх ×3", "Glutes ×2 + upper ×3", "GLUTE", "UP_1", "LEGQ", "UP_2", "FB_C") : Split("Верх / Низ ×2 + руки", "Upper / Lower ×2 + arms", "UP_1", "LO_1", "UP_2", "LO_2", "ARMS_SH")]
        default:
            return [Split("Push / Pull / Legs ×2", "Push / Pull / Legs ×2", "PUSH", "PULL", "LEGS", "PUSH2", "PULL2", "LEGS2"), Split("Верх / Низ ×3", "Upper / Lower ×3", "UP_1", "LO_1", "UP_2", "LO_2", "PUSH2", "LEGS2"),
                    female ? Split("Ягодицы + верх ×2", "Glutes + upper ×2", "GLUTE", "UP_1", "LEGQ", "UP_2", "GLUTE", "FB_C") : Split("Сплит по группам + всё тело", "Body part split + full body", "CHEST", "BACK", "LEGS", "SHOULD", "ARMS", "FB_C")]
        }
    }

    /// Day names stay in Russian in the file, as on the computer.
    private static let names: [String: (short: String, focus: String)] = [
        "FB_A": ("Тело A", "Всё тело · A"), "FB_B": ("Тело B", "Всё тело · B"), "FB_C": ("Тело C", "Всё тело · C"),
        "HOME_A": ("Тело A", "Всё тело · A"), "HOME_B": ("Тело B", "Всё тело · B"), "HOME_C": ("Тело C", "Всё тело · C"),
        "UP_1": ("Верх", "Верх · 1"), "UP_2": ("Верх", "Верх · 2"), "LO_1": ("Низ", "Низ · 1"), "LO_2": ("Низ", "Низ · 2"),
        "PUSH": ("Push", "Грудь + плечи + трицепс"), "PULL": ("Pull", "Спина + бицепс"), "LEGS": ("Ноги", "Ноги + пресс"),
        "PUSH2": ("Push", "Плечи + грудь + трицепс"), "PULL2": ("Pull", "Спина + бицепс · 2"), "LEGS2": ("Ноги", "Ноги + ягодицы"),
        "CHEST": ("Грудь", "Грудь"), "BACK": ("Спина", "Спина"), "SHOULD": ("Плечи", "Плечи"), "ARMS": ("Руки", "Руки"), "ARMS_SH": ("Руки", "Плечи + руки"),
        "GLUTE": ("Ягодицы", "Ягодицы + бицепс бедра"), "LEGQ": ("Ноги", "Квадрицепсы + ягодицы"),
    ]

    static func make(_ q: Questionnaire, library: [String: LibraryExercise]) -> [TrainingProgram] {
        let weekdays = Array(Set(q.weekdays.filter((0..<7).contains))).sorted()
        let n = min(6, max(2, weekdays.count)), home = ["HOME_A", "HOME_B", "HOME_C"]
        var list = splits(n, female: q.sex == "f")
        if q.place == "home" {
            list = [Split("Всё тело дома", "Full body at home")]
            list[0].days = (0..<n).map { home[$0 % 3] }
        }
        let who = q.name.trimmingCharacters(in: .whitespaces)
        return list.map { split in
            var p = TrainingProgram(name: who.isEmpty ? split.name : "\(who) · \(split.name)")
            p.goal = q.goal
            p.level = q.level
            p.place = q.place
            p.about = [countText(n, "тренировка", "тренировки", "тренировок", "workout", "workouts") + L(" в неделю", " a week"), TrainingProgram.goalTitle(q.goal), TrainingProgram.levelTitle(q.level)].joined(separator: " · ")
            for (i, code) in zip(weekdays, split.days) { p.days[i] = day(i, code, q, library) }
            return p
        }
    }

    private static func day(_ index: Int, _ code: String, _ q: Questionnaire, _ library: [String: LibraryExercise]) -> PlanDay {
        let name = names[code] ?? ("День", "Тренировка")
        var d = PlanDay(index: index, short: name.short, focus: name.focus)
        let slots = templates[code] ?? [], heavy = slots.filter { compound.contains($0.components(separatedBy: ":")[0]) }.count
        let limit = q.level == "beginner" ? 5 : q.level == "advanced" ? 7 : 6
        // Strength days leave the work to the big lifts. A day of arms has none, so it keeps the rest.
        let isolation = q.goal == "strength" && heavy > 1 ? 2 : 99
        var first = true, small = 0
        for token in slots where d.exercises.count < (q.place == "home" ? 6 : limit) {
            let parts = token.components(separatedBy: ":"), slot = parts[0]
            let big = compound.contains(slot)
            if !big && slot != "core" && !slot.hasPrefix("h_") && small >= isolation { continue }
            guard let id = pick(slot, parts.count > 1 ? Int(parts[1]) ?? 0 : 0, q, d, library) else { continue }
            let s = slot.hasPrefix("h_") ? homeScheme(slot, id, q) : scheme(slot, big, first, q, id)
            if big { first = false } else if slot != "core" { small += 1 }
            d.exercises.append(PlanExercise(exId: id, sets: s.0, reps: s.1))
        }
        if q.goal == "fat" && q.place != "home" { d.exercises.append(PlanExercise(exId: "cardio", sets: 1, reps: "20–30 мин")) }
        switch q.goal {
        case "strength": d.notes = ["Отдых между тяжёлыми подходами 2–4 минуты."]
        case "fat": d.notes = ["Отдых 45–60 секунд, в конце — кардио."]
        case "tone": d.notes = ["Отдых между подходами 60–90 секунд."]
        default: d.notes = ["Отдых между подходами 1,5–2 минуты."]
        }
        if q.age >= 45 { d.notes.append("Начинай с 10 минут разминки и лёгких подходов.") }
        if q.age > 0 && q.age < 18 { d.notes.append("Сначала техника, потом рабочие веса — лучше под присмотром тренера.") }
        return d
    }

    private static func pick(_ slot: String, _ variant: Int, _ q: Questionnaire, _ d: PlanDay, _ library: [String: LibraryExercise]) -> String? {
        guard let list = slots[slot], !list.isEmpty else { return nil }
        var order = list.indices.map { list[(variant + $0) % list.count] }
        if q.level == "beginner" {
            if variant == 0, let e = easy[slot] { order.insert(e, at: 0) }
            if q.place == "home" { order = order.map { gentle[$0] ?? $0 } }
        }
        return order.map { $0 == "deadlift" && (q.age >= 45 || q.level == "beginner") ? "romanian_dl" : $0 }
            .first { id in library[id] != nil && !d.exercises.contains { $0.exId == id } }
    }

    private static func scheme(_ slot: String, _ big: Bool, _ first: Bool, _ q: Questionnaire, _ id: String) -> (Int, String) {
        if slot == "core" { return (3, id == "plank" ? "30–60 с" : q.goal == "fat" ? "15–20" : "12–15") }
        var sets = 3, reps: String
        switch q.goal {
        case "strength":
            reps = "8–10"
            if big {
                sets = first ? 5 : 4
                reps = q.level == "beginner" ? "5" : first ? "3–5" : "5–6"
                if q.age >= 45 || q.age > 0 && q.age < 18 { reps = "6–8" }
            }
        case "fat", "tone": reps = big ? "10–12" : "12–15"
        default:
            if big { sets = 4 }
            reps = !big ? "10–12" : first ? "6–8" : "8–10"
        }
        if q.level == "beginner" { sets = min(sets, 3) }
        if q.level == "advanced" && big { sets = min(5, sets + 1) }
        return (sets, reps)
    }

    private static func homeScheme(_ slot: String, _ id: String, _ q: Questionnaire) -> (Int, String) {
        let sets = q.level == "advanced" ? 4 : 3
        if slot == "h_cardio" || id == "wall_sit" { return (sets, "30–45 с") }
        if slot == "h_push" || slot == "h_pull" && id == "inverted_row" { return (sets, q.level == "beginner" ? "8–12" : "10–15") }
        return (sets, q.goal == "strength" ? "10–12" : "15–20")
    }

    /// Main muscles of a day in the order of its exercises.
    static func muscles(_ day: PlanDay, _ library: [String: LibraryExercise]) -> [String] {
        var out: [String] = []
        for e in day.exercises { for m in library[e.exId]?.primary ?? [] where m != "Выносливость" && !out.contains(m) { out.append(m) } }
        return out
    }
}
