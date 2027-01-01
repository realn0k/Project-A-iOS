import Foundation

/// English texts for the built-in exercises and programs. Data files stay in Russian, because
/// they are shared with the Windows program; only what is shown changes.
enum English {
    static let exercises: [String: String] = [
        "bench": "Barbell bench press", "incline_press": "Incline press", "db_press": "Dumbbell bench press", "cable_fly": "Cable crossover",
        "pec_deck": "Pec deck", "dips": "Parallel bar dips", "pushup": "Push-ups", "deadlift": "Deadlift", "barbell_row": "Bent-over barbell row",
        "db_row": "One-arm dumbbell row", "pullup": "Pull-ups", "lat_pulldown": "Lat pulldown", "close_pulldown": "Close-grip pulldown",
        "seated_row": "Seated cable row", "hyperext": "Back extension", "superman": "Superman", "shrug": "Shrugs", "ohp": "Overhead press",
        "db_ohp": "Dumbbell shoulder press", "lateral_raise": "Lateral raises", "rear_delt_fly": "Rear delt machine", "face_pull": "Face pulls",
        "pike_pushup": "Pike push-ups", "ez_curl": "EZ-bar curl", "db_curl": "Dumbbell curl", "hammer_curl": "Hammer curl",
        "preacher_curl": "Preacher or cable curl", "french_press": "Skull crushers", "pushdown": "Triceps pushdown", "close_bench": "Close-grip bench press",
        "bench_dips": "Bench dips", "wrist_curl": "Wrist curl", "reverse_wrist": "Reverse wrist curl", "forearms": "Forearms, any exercise",
        "squat": "Barbell squat", "hack_squat": "Hack squat", "leg_press": "Leg press", "goblet_squat": "Goblet squat", "bw_squat": "Bodyweight squat",
        "romanian_dl": "Romanian deadlift", "lunges": "Dumbbell lunges", "bw_lunges": "Bodyweight lunges", "bulgarian": "Bulgarian split squat",
        "leg_curl": "Lying leg curl", "seated_leg_curl": "Seated leg curl", "leg_ext": "Leg extension", "hip_thrust": "Barbell hip thrust",
        "glute_bridge": "Glute bridge", "calf_raise": "Standing calf raise", "seated_calf": "Seated calf raise", "crunch": "Crunches",
        "leg_raise": "Hanging leg raise", "plank": "Plank", "russian_twist": "Russian twist", "neck": "Neck training",
        "cardio": "Cardio: treadmill, bike or elliptical", "burpees": "Burpees", "jump_rope": "Jump rope", "db_fly": "Dumbbell fly",
        "chest_press_machine": "Machine chest press", "knee_pushup": "Knee push-ups", "chinup": "Chin-ups", "inverted_row": "Inverted row",
        "tbar_row": "T-bar row", "straight_pulldown": "Straight-arm pulldown", "arnold_press": "Arnold press", "upright_row": "Wide-grip upright row",
        "front_raise": "Front raises", "band_pull_apart": "Band pull-apart", "concentration_curl": "Concentration curl", "cable_curl": "Cable curl",
        "overhead_ext": "Overhead dumbbell extension", "diamond_pushup": "Diamond push-ups", "farmer_walk": "Farmer's walk", "front_squat": "Front squat",
        "sumo_dl": "Sumo deadlift", "step_up": "Dumbbell step-ups", "kb_swing": "Kettlebell swing", "adductor": "Hip adduction machine",
        "abductor": "Hip abduction machine", "glute_kickback": "Cable glute kickback", "wall_sit": "Wall sit", "nordic_curl": "Nordic curl",
        "jump_squat": "Jump squat", "ab_wheel": "Ab wheel rollout", "side_plank": "Side plank", "dead_bug": "Dead bug", "bicycle_crunch": "Bicycle crunch",
        "cable_crunch": "Cable crunch", "hanging_knee": "Hanging knee raise", "mountain_climber": "Mountain climbers", "rowing": "Rowing machine",
        "hiit": "HIIT on a bike or treadmill", "jumping_jacks": "Jumping jacks", "walk": "Brisk or uphill walk", "decline_press": "Decline bench press",
        "incline_db_fly": "Incline dumbbell fly", "smith_incline": "Smith incline press", "low_cable_fly": "Low-to-high cable fly",
        "svend_press": "Svend press", "pendlay_row": "Pendlay row", "machine_row": "Machine row", "single_arm_pulldown": "One-arm pulldown",
        "rack_pull": "Rack pull", "good_morning": "Good morning", "neutral_pullup": "Neutral-grip pull-ups", "machine_shoulder_press": "Machine shoulder press",
        "cable_lateral": "Cable lateral raise", "reverse_pec_deck": "Reverse pec deck", "landmine_press": "Landmine press",
        "handstand_pushup": "Wall handstand push-up", "incline_db_curl": "Incline dumbbell curl", "spider_curl": "Spider curl", "reverse_curl": "Reverse curl",
        "zottman_curl": "Zottman curl", "rope_pushdown": "Rope pushdown", "kickback": "Triceps kickback", "cable_overhead_ext": "Overhead cable extension",
        "smith_squat": "Smith squat", "sissy_squat": "Sissy squat", "walking_lunge": "Walking lunges", "reverse_lunge": "Reverse lunges",
        "db_rdl": "Dumbbell Romanian deadlift", "single_leg_rdl": "Single-leg Romanian deadlift", "cable_pull_through": "Cable pull-through",
        "frog_pump": "Frog pumps", "leg_press_calf": "Leg press calf raise", "hollow_hold": "Hollow hold", "pallof_press": "Pallof press", "v_up": "V-ups",
        "reverse_crunch": "Reverse crunch", "woodchop": "Cable woodchop", "bike": "Stationary bike", "stairmaster": "Stair climber",
        "elliptical": "Elliptical", "sled_push": "Sled push", "battle_ropes": "Battle ropes",
    ]

    static let equipment: [String: String] = [
        "Штанга": "Barbell", "Штанга / гантели": "Barbell / dumbbells", "Гантели": "Dumbbells", "Блок": "Cable", "Тренажёр": "Machine", "Брусья": "Parallel bars",
        "Свой вес": "Bodyweight", "Турник": "Pull-up bar", "Гантели / блок": "Dumbbells / cable", "Скамья Скотта / блок": "Preacher bench / cable",
        "Штанга / блок": "Barbell / cable", "Любой": "Any", "Гантель / гиря": "Dumbbell / kettlebell", "Тренажёр / свой вес": "Machine / bodyweight",
        "Тренажёр / блин": "Machine / plate", "Кардиотренажёр": "Cardio machine", "Скакалка": "Jump rope", "Резинка": "Band",
        "Гантели / гири": "Dumbbells / kettlebells", "Гиря": "Kettlebell", "Ролик": "Ab wheel", "Блин": "Plate", "Сани": "Sled", "Канаты": "Ropes",
    ]

    /// Where the translated lines of the library and the catalog come from: `Russian<tab>English`.
    /// Read when the first text is needed.
    static var source: () -> [String] = { [] } { didSet { loaded = nil } }
    private static var loaded: [String: String]?

    private static func exact(_ text: String) -> String? {
        if loaded == nil {
            var table: [String: String] = [:]
            for line in source() {
                let p = line.components(separatedBy: "\t")
                if p.count == 2 { table[p[0]] = p[1] }
            }
            loaded = table
        }
        return loaded?[text]
    }

    /// A text of the library, the catalog or the generator; the user's own stays as it is.
    static func text(_ ru: String) -> String { Lang.english ? exact(ru.trimmingCharacters(in: .whitespaces)) ?? ru : ru }
    /// Pieces of day titles, longest first when applied.
    private static let words: [(String, String)] = [
        ("Верх тела", "Upper body"), ("верх тела", "upper body"), ("Низ тела", "Lower body"), ("низ тела", "lower body"), ("Всё тело", "Full body"), ("всё тело", "full body"), ("бицепс бедра", "hamstrings"),
        ("Бицепс бедра", "Hamstrings"), ("Длинное кардио", "Long cardio"), ("Жим лёжа", "Bench press"), ("Жим стоя", "Overhead press"), ("жим стоя", "overhead press"),
        ("акцент на квадрицепсы", "quad focus"), ("Тренировка", "Workout"), ("Квадрицепсы", "Quads"), ("Ягодицы", "Glutes"), ("ягодицы", "glutes"),
        ("Силовая", "Strength"), ("Становая", "Deadlift"), ("Интервалы", "Intervals"), ("интервалы", "intervals"), ("Круговая", "Circuit"),
        ("Экспресс", "Express"), ("кондиции", "conditioning"), ("Трицепс", "Triceps"), ("трицепс", "triceps"), ("Бицепс", "Biceps"), ("бицепс", "biceps"),
        ("Грудь", "Chest"), ("грудь", "chest"), ("Спина", "Back"), ("спина", "back"), ("Плечи", "Shoulders"), ("плечи", "shoulders"), ("Руки", "Arms"), ("руки", "arms"),
        ("Кардио", "Cardio"), ("кардио", "cardio"), ("Ходьба", "Walk"), ("ходьба", "walk"), ("гребля", "rowing"), ("тяжело", "heavy"), ("Присед", "Squat"),
        ("Взрыв", "Power"), ("Мощь", "Power"), ("Объём", "Volume"), ("объём", "volume"), ("масса", "size"), ("Отдых", "Rest"), ("отдых", "rest"), ("Верх", "Upper"), ("верх", "upper"), ("Ноги", "Legs"),
        ("ноги", "legs"), ("Жимы", "Push"), ("жимы", "push"), ("Тяги", "Pull"), ("Сила", "Strength"), ("сила", "strength"), ("Пресс", "Abs"), ("пресс", "abs"),
        ("Тяга", "Pull"), ("тяга", "pull"), ("Тяни", "Pull"), ("Гиря", "Kettlebell"), ("День", "Day"), ("Круг", "Circuit"), ("Тело", "Body"), ("Ягод", "Glutes"),
        ("Жим", "Press"), ("жим", "press"), ("Жми", "Push"), ("Низ", "Lower"), ("низ", "lower"), ("Тяж", "Heavy"), ("Пик", "Peak"), ("Гр+Сп", "Ch+Bk"), ("+Сп", "+Bk"),
        ("Пл+", "Sh+"), ("Шея", "Neck"), (" М", " M"), (" С", " S"),
    ]

    static func title(_ text: String) -> String {
        guard Lang.english else { return text }
        if let ready = exact(text) { return ready }
        var out = text
        for (ru, en) in words where out.contains(ru) { out = out.replacingOccurrences(of: ru, with: en) }
        return out
    }

    /// Rep ranges and notes such as "30–45 с" or "до отказа".
    static func reps(_ text: String) -> String {
        guard Lang.english else { return text }
        if let ready = exact(text) { return ready }
        return text.replacingOccurrences(of: "до отказа", with: "to failure").replacingOccurrences(of: "мин", with: "min")
            .replacingOccurrences(of: "сек", with: "s").replacingOccurrences(of: " с", with: " s").replacingOccurrences(of: "на ногу", with: "per leg")
            .replacingOccurrences(of: "на сторону", with: "per side")
    }
}

extension LibraryExercise {
    var title: String { Lang.english ? English.exercises[id] ?? name : name }
    var equipmentTitle: String { Lang.english ? English.equipment[equipment] ?? equipment : equipment }

    var levelTitle: String {
        switch level {
        case 1: return L("Подходит новичку", "Beginner friendly")
        case 2: return L("Средний уровень", "Intermediate")
        default: return L("Для опытных", "Advanced")
        }
    }

    var purposeText: String { English.text(purpose) }
    var tipList: [String] { tips.map(English.text) }

    /// Typical sets and reps for the kind of exercise.
    var repsAdvice: String {
        switch kind {
        case "base": return L("Сила: 3–6 повторений · Масса: 6–12 · Выносливость: 12–20 · 3–5 подходов", "Strength: 3–6 reps · Size: 6–12 · Endurance: 12–20 · 3–5 sets")
        case "core": return L("12–20 повторений или 30–60 секунд в статике, 2–4 подхода", "12–20 reps or 30–60 second holds, 2–4 sets")
        case "cardio": return L("20–40 минут в ровном темпе или 10–20 минут интервалами", "20–40 minutes at a steady pace or 10–20 minutes of intervals")
        default: return L("Масса: 8–15 повторений · Рельеф и выносливость: 15–20 · 2–4 подхода", "Size: 8–15 reps · Endurance: 15–20 · 2–4 sets")
        }
    }

    var kindAbout: String {
        switch kind {
        case "base": return L("Многосуставное: работает сразу несколько мышц, можно брать большие веса", "Several joints and muscles work together, so you can go heavy")
        case "core": return L("Пресс и мышцы-стабилизаторы корпуса", "Abs and the muscles that keep the body stable")
        case "cardio": return L("Выносливость, сердце и расход калорий", "Endurance, heart and calories")
        default: return L("Односуставное: нагружает одну мышцу — для формы и «добивки»", "One joint, one muscle: for shape and finishing sets")
        }
    }

    /// Colour of the main muscle group.
    var groupColor: String { Muscles.color(group == "Кардио" ? "Кардио" : Muscles.groups.contains(group) ? group : Muscles.group(of: primary.first ?? "")) }
}

extension Muscles {
    static func color(_ group: String) -> String {
        switch group {
        case "Ноги": return "#30D158"
        case "Спина": return "#0A84FF"
        case "Грудь": return "#FF375F"
        case "Плечи": return "#FF9F0A"
        case "Руки": return "#BF5AF2"
        case "Пресс": return "#FFD60A"
        case "Шея": return "#64D2FF"
        default: return "#FF6482"
        }
    }
}

extension TrainingProgram {
    var title: String { English.text(name) }
    var aboutText: String { English.text(about) }
}

extension PlanDay {
    var shortTitle: String { English.title(short) }
    var focusTitle: String { English.title(focus.isEmpty ? short : focus) }
    var noteList: [String] { notes.map(English.text) }
}

extension PlanExercise {
    var repsText: String { English.reps(reps) }
    var noteText: String { English.text(note) }
}
