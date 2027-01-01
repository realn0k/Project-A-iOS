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

/// Builds programs from movement slots, the same way version 1 did.
enum Generator {
    /// A day is a list of slots; `:1` takes the next exercise of the slot, so days differ.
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

    /// Gentler exercises for beginners, teenagers and people over 50.
    private static let gentle: [String: String] = [
        "squat": "leg_press", "deadlift": "hyperext", "romanian_dl": "db_rdl", "barbell_row": "seated_row", "ohp": "machine_shoulder_press",
        "bench": "db_press", "pullup": "lat_pulldown", "dips": "chest_press_machine", "hack_squat": "goblet_squat", "bulgarian": "lunges",
        "leg_raise": "hanging_knee", "burpees": "jumping_jacks", "jump_squat": "bw_squat", "pushup": "pushup", "diamond_pushup": "knee_pushup",
    ]

    private static func splits(_ q: Questionnaire) -> [(name: String, days: [String])] {
        let n = min(6, max(2, q.weekdays.count))
        if q.place == "home" {
            let cycle = ["HOME_A", "HOME_B", "HOME_C"]
            return [(L("Всё тело дома", "Full body at home"), (0..<n).map { cycle[$0 % 3] })]
        }
        let glutes = q.sex == "f"
        var out: [(name: String, days: [String])]
        switch n {
        case 2:
            out = [(L("Всё тело ×2", "Full body ×2"), ["FB_A", "FB_B"]), (L("Верх / Низ", "Upper / Lower"), ["UP_1", "LO_1"])]
            out.append(glutes ? (L("Ягодицы + всё тело", "Glutes + full body"), ["GLUTE", "FB_A"]) : (L("Всё тело, вариант 2", "Full body, option 2"), ["FB_C", "FB_B"]))
        case 3:
            out = [(L("Всё тело ×3", "Full body ×3"), ["FB_A", "FB_B", "FB_C"]), (L("Жимы / Тяги / Ноги", "Push / Pull / Legs"), ["PUSH", "PULL", "LEGS"])]
            out.append(glutes ? (L("Акцент на ягодицы", "Glute focus"), ["GLUTE", "UP_1", "LEGQ"]) : (L("Верх / Низ / Всё тело", "Upper / Lower / Full"), ["UP_1", "LO_1", "FB_C"]))
        case 4:
            out = [(L("Верх / Низ ×2", "Upper / Lower ×2"), ["UP_1", "LO_1", "UP_2", "LO_2"]), (L("Жимы / Тяги / Ноги + Верх", "Push / Pull / Legs + Upper"), ["PUSH", "PULL", "LEGS", "UP_2"])]
            out.append(glutes ? (L("Акцент на ягодицы", "Glute focus"), ["GLUTE", "UP_1", "LEGQ", "UP_2"]) : (L("Акцент на руки и плечи", "Arms and shoulders focus"), ["PUSH", "PULL", "LEGS", "ARMS_SH"]))
        case 5:
            out = [(L("Верх / Низ + Тяги / Ноги / Жимы", "Upper / Lower + Pull / Legs / Push"), ["UP_1", "LO_1", "PULL", "LEGS", "PUSH"]), (L("Сплит по группам мышц", "Body part split"), ["CHEST", "BACK", "LEGS", "SHOULD", "ARMS"])]
            out.append(glutes ? (L("Акцент на ягодицы", "Glute focus"), ["GLUTE", "UP_1", "LEGQ", "UP_2", "FB_C"]) : (L("Верх / Низ ×2 + руки", "Upper / Lower ×2 + arms"), ["UP_1", "LO_1", "UP_2", "LO_2", "ARMS_SH"]))
        default:
            out = [(L("Жимы / Тяги / Ноги ×2", "Push / Pull / Legs ×2"), ["PUSH", "PULL", "LEGS", "PUSH2", "PULL2", "LEGS2"]), (L("Верх / Низ ×3", "Upper / Lower ×3"), ["UP_1", "LO_1", "UP_2", "LO_2", "PUSH2", "LEGS2"])]
            out.append(glutes ? (L("Акцент на ягодицы", "Glute focus"), ["GLUTE", "UP_1", "LEGQ", "UP_2", "GLUTE", "FB_C"]) : (L("Сплит + всё тело", "Split + full body"), ["CHEST", "BACK", "LEGS", "SHOULD", "ARMS", "FB_C"]))
        }
        return out
    }

    private static func title(_ code: String) -> (short: String, focus: String) {
        switch code {
        case "UP_1", "UP_2": return ("Верх", "Верх тела")
        case "LO_1", "LO_2": return ("Низ", "Низ тела")
        case "PUSH", "PUSH2": return ("Жимы", "Грудь + плечи + трицепс")
        case "PULL", "PULL2": return ("Тяги", "Спина + бицепс")
        case "LEGS", "LEGS2": return ("Ноги", "Ноги")
        case "CHEST": return ("Грудь", "Грудь")
        case "BACK": return ("Спина", "Спина")
        case "SHOULD": return ("Плечи", "Плечи")
        case "ARMS": return ("Руки", "Руки")
        case "ARMS_SH": return ("Руки", "Руки + плечи")
        case "GLUTE": return ("Ягодицы", "Ягодицы + бицепс бедра")
        case "LEGQ": return ("Ноги", "Ноги, акцент на квадрицепсы")
        default: return ("Всё тело", "Всё тело")
        }
    }

    private static func scheme(_ e: LibraryExercise, first: Bool, _ q: Questionnaire) -> (Int, String) {
        if e.kind == "cardio" { return q.place == "home" ? (3, "30–45 с") : (1, "15–20 мин") }
        if e.id == "plank" || e.id == "side_plank" || e.id == "wall_sit" || e.id == "hollow_hold" { return (3, "30–45 с") }
        if e.kind == "core" { return (3, "12–15") }
        let extra = q.level == "beginner" ? 0 : 1
        switch (q.goal, e.kind) {
        case ("strength", "base"): return first ? (4 + extra, q.level == "beginner" ? "5–6" : "3–5") : (3, "6–8")
        case ("strength", _): return (3, "8–12")
        case ("fat", "base"): return (3, "10–12")
        case ("fat", _): return (3, "12–15")
        case ("tone", "base"): return (3, "10–12")
        case ("tone", _): return (2 + extra, "12–15")
        case (_, "base"): return first ? (3 + extra, "6–8") : (3, "8–12")
        default: return (q.level == "advanced" ? 4 : 3, "10–12")
        }
    }

    static func make(_ q: Questionnaire, library: [String: LibraryExercise]) -> [TrainingProgram] {
        let weekdays = q.weekdays.sorted()
        let careful = q.level == "beginner" || q.age < 17 || q.age >= 50
        return splits(q).map { split in
            let who = q.name.trimmingCharacters(in: .whitespaces)
            var p = TrainingProgram(name: who.isEmpty ? split.name : "\(split.name) · \(who)")
            p.about = L("Собрана под тебя: \(TrainingProgram.goalTitle(q.goal).lowercased()), \(TrainingProgram.levelTitle(q.level).lowercased())",
                        "Built for you: \(TrainingProgram.goalTitle(q.goal).lowercased()), \(TrainingProgram.levelTitle(q.level).lowercased())")
            p.goal = q.goal
            p.level = q.level
            p.place = q.place
            for (i, code) in split.days.enumerated() where i < weekdays.count {
                let t = title(code)
                var day = PlanDay(index: weekdays[i], short: t.short, focus: t.focus)
                var used = Set<String>()
                for slot in templates[code] ?? [] {
                    let parts = slot.components(separatedBy: ":")
                    let list = slots[parts[0]] ?? []
                    let start = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
                    var picked: String?
                    for k in 0..<max(1, list.count) where !list.isEmpty {
                        var id = list[(start + k) % list.count]
                        if careful, let soft = gentle[id], library[soft] != nil { id = soft }
                        if !used.contains(id), library[id] != nil { picked = id; break }
                    }
                    guard let id = picked, let e = library[id] else { continue }
                    used.insert(id)
                    let s = scheme(e, first: day.exercises.isEmpty, q)
                    day.exercises.append(PlanExercise(exId: id, sets: s.0, reps: s.1))
                }
                if q.goal == "fat" && q.place != "home" { day.exercises.append(PlanExercise(exId: "cardio", sets: 1, reps: "15–20 мин")) }
                day.muscles = muscles(day, library)
                p.days[weekdays[i]] = day
            }
            return p
        }
        .map { ($0, Rater.rate($0, library: library).score) }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    /// Main muscles of a day, the most loaded first.
    static func muscles(_ day: PlanDay, _ library: [String: LibraryExercise]) -> [String] {
        var sum: [String: Int] = [:]
        for e in day.exercises { for m in library[e.exId]?.primary ?? [] where m != "Выносливость" { sum[m, default: 0] += e.sets } }
        return Array(sum.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key).prefix(6))
    }
}
