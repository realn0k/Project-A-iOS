import Foundation

struct PlanExercise: Hashable, Identifiable {
    var key = UUID()
    var exId: String
    var sets: Int
    var reps: String
    var note: String = ""

    var id: UUID { key }

    static func == (a: PlanExercise, b: PlanExercise) -> Bool {
        a.exId == b.exId && a.sets == b.sets && a.reps == b.reps && a.note == b.note
    }
    func hash(into h: inout Hasher) { h.combine(exId); h.combine(sets); h.combine(reps); h.combine(note) }
}

struct PlanDay: Hashable, Identifiable {
    var index: Int
    var short: String
    var focus: String
    var muscles: [String] = []
    var notes: [String] = []
    var exercises: [PlanExercise] = []

    var id: Int { index }
    var isRest: Bool { exercises.isEmpty }
    var sets: Int { exercises.reduce(0) { $0 + $1.sets } }

    static func rest(_ index: Int) -> PlanDay {
        PlanDay(index: index, short: "Отдых", focus: "Отдых")
    }
}

struct TrainingProgram: Hashable, Identifiable {
    var id: String = Ids.new()
    var name: String
    var about: String = ""
    var goal: String = "mass"
    var level: String = "beginner"
    var place: String = "gym"
    /// Always seven days, Monday first.
    var days: [PlanDay] = (0..<7).map(PlanDay.rest)

    var trainingDays: [PlanDay] { days.filter { !$0.isRest } }
    var daysPerWeek: Int { trainingDays.count }
    var weeklySets: Int { days.reduce(0) { $0 + $1.sets } }

    static let goals = ["mass", "strength", "fat", "tone"]
    static let levels = ["beginner", "intermediate", "advanced"]

    static func goalTitle(_ g: String) -> String {
        switch g {
        case "": return "—"
        case "mass": return L("Масса", "Muscle")
        case "strength": return L("Сила", "Strength")
        case "fat": return L("Похудение", "Fat loss")
        default: return L("Форма", "Fitness")
        }
    }

    static func levelTitle(_ l: String) -> String {
        switch l {
        case "": return "—"
        case "beginner": return L("Новичок", "Beginner")
        case "advanced": return L("Опытный", "Advanced")
        default: return L("Средний", "Intermediate")
        }
    }

    static func placeTitle(_ p: String) -> String { p == "home" ? L("Дома", "Home") : L("Зал", "Gym") }

    /// Goal, level and place; what the program does not name is left out.
    var facts: String {
        var out: [String] = []
        if !goal.isEmpty { out.append(TrainingProgram.goalTitle(goal)) }
        if !level.isEmpty { out.append(TrainingProgram.levelTitle(level)) }
        return (out + [TrainingProgram.placeTitle(place)]).joined(separator: " · ")
    }

    static func parse(_ lines: [String]) -> [TrainingProgram] {
        var out: [TrainingProgram] = []
        for line in lines {
            let p = line.components(separatedBy: "\t")
            switch p[0] {
            case "P" where p.count >= 3:
                var program = TrainingProgram(name: p[2])
                program.id = p[1]
                if p.count > 3 { program.about = p[3] }
                program.goal = p.count > 4 ? p[4] : ""
                program.level = p.count > 5 ? p[5] : ""
                if p.count > 6, !p[6].isEmpty { program.place = p[6] }
                out.append(program)
            case "D" where p.count >= 4:
                guard !out.isEmpty, let i = Int(p[1]), (0..<7).contains(i) else { continue }
                var day = PlanDay(index: i, short: p[2], focus: p[3])
                if p.count > 4 { day.muscles = Lines.parts(p[4]) }
                if p.count > 5 { day.notes = Lines.parts(p[5]) }
                out[out.count - 1].days[i] = day
            case "E" where p.count >= 5:
                guard !out.isEmpty, let i = Int(p[1]), (0..<7).contains(i), !p[2].isEmpty else { continue }
                let e = PlanExercise(exId: p[2], sets: (Int(p[3]) ?? 3).within(1...100), reps: p[4], note: p.count > 5 ? p[5] : "")
                out[out.count - 1].days[i].exercises.append(e)
            default: continue
            }
        }
        return out
    }

    static func lines(_ programs: [TrainingProgram]) -> [String] {
        var out: [String] = []
        for p in programs {
            out.append(["P", p.id, Lines.clean(p.name), Lines.clean(p.about), p.goal, p.level, p.place].joined(separator: "\t"))
            for d in p.days {
                out.append(["D", "\(d.index)", Lines.clean(d.short), Lines.clean(d.focus), Lines.join(parts: d.muscles), Lines.join(parts: d.notes)].joined(separator: "\t"))
                for e in d.exercises {
                    out.append(["E", "\(d.index)", e.exId, "\(e.sets)", Lines.clean(e.reps), Lines.clean(e.note)].joined(separator: "\t"))
                }
            }
        }
        return out
    }
}

struct LibraryExercise: Hashable, Identifiable {
    var id: String
    var name: String
    var group: String
    var primary: [String] = []
    var secondary: [String] = []
    var bodyweight = false
    /// base, iso, core or cardio
    var kind = "iso"
    var equipment = ""
    var pattern = "iso"
    var level = 1
    var purpose = ""
    var tips: [String] = []
    /// `sym:<name>:<#colour>` or `img:<PNG in base64>` for the user's own exercises.
    var icon = ""

    var isCustom: Bool { id.hasPrefix("my_") }

    static func parse(_ lines: [String], custom: Bool = false) -> [LibraryExercise] {
        lines.compactMap { line in
            let p = line.components(separatedBy: "\t")
            guard p.count >= 6, !p[0].isEmpty, custom == p[0].hasPrefix("my_") else { return nil }
            var e = LibraryExercise(id: p[0], name: p[1].trimmingCharacters(in: .whitespaces), group: p[2])
            guard !e.name.isEmpty else { return nil }
            e.primary = Lines.parts(p[3])
            e.secondary = Lines.parts(p[4])
            e.bodyweight = p[5] == "1"
            if p.count > 6, !p[6].isEmpty { e.kind = p[6] }
            if p.count > 7 { e.equipment = p[7] }
            if custom {
                if p.count > 8 { e.purpose = p[8] }
                if p.count > 9 { e.tips = Lines.parts(p[9]) }
                if p.count > 10 { e.icon = p[10] }
                if p.count > 11 { e.level = min(3, max(1, Int(p[11]) ?? 1)) }
                if e.group.isEmpty { e.group = "Руки" }
                if p.count < 7 || p[6].isEmpty { e.kind = "base" }
                e.pattern = "custom"
            } else {
                if p.count > 8, !p[8].isEmpty { e.pattern = p[8] }
                if p.count > 9 { e.level = min(3, max(1, Int(p[9]) ?? 1)) }
                if p.count > 10 { e.purpose = p[10] }
                if p.count > 11 { e.tips = Lines.parts(p[11]) }
            }
            return e
        }
    }

    /// Row of `custom_exercises.txt`. Its columns differ from the built-in library.
    var customLine: String {
        [id, Lines.clean(name), Lines.clean(group), Lines.join(parts: primary), Lines.join(parts: secondary), bodyweight ? "1" : "0",
         kind, Lines.clean(equipment), Lines.clean(purpose), Lines.join(parts: tips), Lines.clean(icon), "\(level)"].joined(separator: "\t")
    }

    static let kinds = ["base", "iso", "core", "cardio"]
    static func kindTitle(_ k: String) -> String {
        switch k {
        case "base": return L("Базовое", "Compound")
        case "iso": return L("Изолирующее", "Isolation")
        case "core": return L("Кор и пресс", "Core")
        default: return L("Кардио", "Cardio")
        }
    }
}

/// One day in the training log, shared with the computer.
struct WorkoutLog: Hashable {
    /// Which day of the program was trained: -1 is the day of the week itself, -2 is rest.
    var day: Int = -1
    static let rest = -2
    /// Exercise id to number of sets done.
    var done: [String: Int] = [:]
    var extra: [String] = []
    var removed: [String] = []

    var isEmpty: Bool { day == -1 && done.isEmpty && extra.isEmpty && removed.isEmpty }

    static func parse(_ lines: [String]) -> [Day: WorkoutLog] {
        var out: [Day: WorkoutLog] = [:]
        for line in lines {
            let p = line.components(separatedBy: "\t")
            guard p.count >= 4, let day = Day(key: p[0]) else { continue }
            var log = WorkoutLog()
            if let n = Int(p[1]), (-2...6).contains(n) { log.day = n }
            for pair in p[2].components(separatedBy: ",") {
                let parts = pair.components(separatedBy: ":")
                if !parts[0].isEmpty { log.done[parts[0]] = (parts.count > 1 ? Int(parts[1]) ?? 3 : 3).within(1...100) }
            }
            log.extra = unique(p[3])
            if p.count > 4 { log.removed = unique(p[4]) }
            out[day] = log
        }
        return out
    }

    private static func unique(_ text: String) -> [String] {
        var out: [String] = []
        for id in text.components(separatedBy: ",") where !id.isEmpty && !out.contains(id) { out.append(id) }
        return out
    }

    static func lines(_ logs: [Day: WorkoutLog]) -> [String] {
        logs.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }.map { day, log in
            let done = log.done.keys.sorted().map { "\($0):\(log.done[$0]!)" }.joined(separator: ",")
            return "\(day.key)\t\(log.day)\t\(done)\t\(log.extra.joined(separator: ","))\t\(log.removed.joined(separator: ","))"
        }
    }
}

/// A best working set or a one-rep max, shared with the computer.
struct StrengthRecord: Hashable, Identifiable {
    var id: String = Ids.new()
    var exId: String
    var day: Day
    var isMax: Bool
    var weight: Double
    var reps: Int

    /// Estimated one-rep max.
    var oneRepMax: Double { Strength.oneRepMax(weight: weight, reps: reps) }

    static func parse(_ lines: [String]) -> [StrengthRecord] {
        lines.compactMap { line in
            let p = line.components(separatedBy: "\t")
            guard p.count >= 5, let day = Day(key: p[2]), let w = Fmt.double(p[4]) else { return nil }
            return StrengthRecord(id: p[0], exId: p[1], day: day, isMax: p[3] == "M", weight: w, reps: p.count > 5 ? (Int(p[5]) ?? 1).within(1...10_000) : 1)
        }
    }

    var line: String { [id, exId, day.key, isMax ? "M" : "W", Fmt.file(weight), "\(reps)"].joined(separator: "\t") }
}

enum SetKind: String, Codable, CaseIterable {
    case work = "w", warm = "u", drop = "d", fail = "f"

    var title: String {
        switch self {
        case .work: return L("Рабочий", "Working")
        case .warm: return L("Разминка", "Warm-up")
        case .drop: return L("Дроп-сет", "Drop set")
        case .fail: return L("До отказа", "To failure")
        }
    }

    var badge: String {
        switch self {
        case .work: return ""
        case .warm: return L("Р", "W")
        case .drop: return L("Д", "D")
        case .fail: return L("О", "F")
        }
    }
}

/// One set of an exercise. New in version 2, kept on the phone.
struct SetEntry: Codable, Hashable, Identifiable {
    var id: String = Ids.new()
    var kind: SetKind = .work
    var weight: Double = 0
    var reps: Int = 0
    /// Effort 1–10, 0 is not set.
    var rpe: Double = 0
    var done: Bool = false
    /// When it was done, seconds since 1970.
    var at: Double?

    var volume: Double { kind == .warm || !done ? 0 : weight * Double(reps) }

    enum CodingKeys: String, CodingKey { case id = "i", kind = "k", weight = "w", reps = "r", rpe = "e", done = "d", at = "t" }
}

extension SetEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? Ids.new()
        kind = (try? c.decodeIfPresent(SetKind.self, forKey: .kind)) ?? .work
        weight = (try c.decodeIfPresent(Double.self, forKey: .weight) ?? 0).within(0...100_000)
        reps = (try c.decodeIfPresent(Int.self, forKey: .reps) ?? 0).within(0...100_000)
        rpe = (try c.decodeIfPresent(Double.self, forKey: .rpe) ?? 0).within(0...10)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        at = try c.decodeIfPresent(Double.self, forKey: .at).map { $0.within(0...1e11) }
    }
}

/// Details of a training session. New in version 2.
struct SessionInfo: Codable, Hashable {
    var start: Double?
    var end: Double?
    var note: String = ""
    /// How it felt, 1–5.
    var feel: Int = 0
    /// Groups of exercises done back to back.
    var supersets: [[String]] = []
    /// Exercise order chosen for the day.
    var order: [String] = []
    var notes: [String: String] = [:]
    /// Exercises closed with fewer sets than planned.
    var finished: [String] = []

    var minutes: Int? {
        guard let start, let end, end > start else { return nil }
        return Int((end - start) / 60)
    }

    enum CodingKeys: String, CodingKey { case start = "s", end = "e", note = "n", feel = "f", supersets = "g", order = "o", notes = "x", finished = "q" }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decodeIfPresent(Double.self, forKey: .start).map { $0.within(0...1e11) }
        end = try c.decodeIfPresent(Double.self, forKey: .end).map { $0.within(0...1e11) }
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        feel = (try c.decodeIfPresent(Int.self, forKey: .feel) ?? 0).within(0...5)
        supersets = try c.decodeIfPresent([[String]].self, forKey: .supersets) ?? []
        order = try c.decodeIfPresent([String].self, forKey: .order) ?? []
        notes = try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
        finished = try c.decodeIfPresent([String].self, forKey: .finished) ?? []
    }
}

enum Strength {
    /// Mean of the Epley and Brzycki formulas, exact for one rep.
    static func oneRepMax(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return weight }
        let r = Double(min(reps, 30))
        let epley = weight * (1 + r / 30)
        let brzycki = weight * 36 / (37 - r)
        return reps > 12 ? epley : (epley + brzycki) / 2
    }

    /// Weight for a number of reps from a one-rep max.
    static func weight(max: Double, reps: Int) -> Double { max / (1 + Double(reps) / 30) }

    private static func isTime(_ t: String) -> Bool {
        t.contains("сек") || t.contains("мин") || t.hasSuffix(" с") || t.hasSuffix(" с.") || t.contains("sec") || t.contains("min")
    }

    /// "30–45 с" → 30 seconds, "15–20 мин" → 15 minutes. nil when the plan counts reps.
    static func time(_ text: String) -> (value: Int, minutes: Bool)? {
        let t = text.lowercased()
        guard isTime(t), let n = t.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap({ Int($0) }).first else { return nil }
        return (min(n, 100_000), t.contains("мин") || t.contains("min"))
    }

    /// "8–10" → (8, 10), "до отказа" → (0, 0). Times such as "30–45 с" have no rep range.
    static func repRange(_ text: String) -> (lo: Int, hi: Int)? {
        let t = text.lowercased()
        if isTime(t) { return nil }
        if t.contains("отказ") || t.contains("failure") { return (0, 0) }
        let nums = t.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        guard let first = nums.first, first > 0, first <= 1000 else { return nil }
        let second = nums.count > 1 && nums[1] > 0 ? min(nums[1], 1000) : first
        return (min(first, second), max(first, second))
    }

    /// How much weight to add at once, the same rule as on the computer.
    static func step(_ e: LibraryExercise?) -> Double {
        guard let e else { return 2.5 }
        let gear = e.equipment.lowercased(), machine = gear.contains("тренажёр")
        guard e.kind == "base" else { return machine || gear.contains("блок") ? 2.5 : 1 }
        if e.pattern == "squat" || e.pattern == "hinge", machine || gear.contains("штанга") { return 5 }
        return gear.hasPrefix("гантел") ? 2 : 2.5
    }

    struct Target: Hashable {
        enum Mood { case start, up, reps, down }
        var mood: Mood
        var text: String
        var hint = ""
        var weight: Double?
        var reps: Int?
    }

    /// What to aim for next time, from the last working set and the planned rep range. The rules
    /// are the ones of the Windows program, so both show the same target.
    static func target(last: StrengthRecord?, plan: PlanExercise, exercise: LibraryExercise?) -> Target? {
        guard let (lo, hi) = repRange(plan.reps), exercise?.kind != "cardio", exercise?.group != "Кардио" else { return nil }
        guard let last else {
            return Target(mood: .start, text: L("запиши первый подход — дальше подскажу", "log the first set, then I will suggest the next one"))
        }
        let w = last.weight, r = last.reps, hung = exercise?.bodyweight ?? false
        if hi > 0 && r >= hi {
            guard w > 0 else {
                return Target(mood: .reps, text: "\(load(0)) × \(r + 1)–\(r + 2)", hint: L("+1–2 повтора или повесь 2,5 кг", "+1–2 reps or add 2.5 kg"), weight: 0, reps: r + 1)
            }
            let step = Strength.step(exercise), next = ((w + step) * 2).rounded() / 2
            return Target(mood: .up, text: "\(load(next, hung: hung)) × \(lo)", hint: L("+\(Fmt.num(step)) кг", "+\(Fmt.num(step)) kg"), weight: next, reps: lo)
        }
        if r < lo - 2 && w > 0 {
            let next = (w * 0.9 / 2.5).rounded() * 2.5
            return Target(mood: .down, text: "\(load(next, hung: hung)) × \(lo)", hint: L("вес тяжеловат, сними около 10 %", "too heavy, take off about 10%"), weight: next, reps: lo)
        }
        let from = max(r + 1, lo), to = max(from, hi > 0 ? min(hi, r + 2) : r + 2)
        return Target(mood: .reps, text: "\(load(w, hung: hung)) × \(from == to ? "\(from)" : "\(from)–\(to)")", hint: to - r >= 2 ? L("+1–2 повтора", "+1–2 reps") : L("+1 повтор", "+1 rep"), weight: w, reps: from)
    }

    /// "60 кг", "+10 кг" on top of body weight, or "свой вес".
    static func load(_ weight: Double, hung: Bool = false) -> String {
        weight > 0 ? "\(hung ? "+" : "")\(Fmt.num(weight)) \(L("кг", "kg"))" : L("свой вес", "body weight")
    }

    /// Warm-up sets before a working weight.
    static func warmup(to weight: Double, bar: Double = 20) -> [(weight: Double, reps: Int)] {
        guard weight > bar else { return [] }
        var out: [(weight: Double, reps: Int)] = [(bar, 10)]
        for (share, reps) in [(0.5, 8), (0.7, 5), (0.85, 3)] {
            let w = (weight * share / 2.5).rounded() * 2.5
            if w > (out.last?.weight ?? 0) && w < weight { out.append((w, reps)) }
        }
        return out
    }

    /// Plates for one side of the bar, and what cannot be loaded with the plates given.
    static func plates(total: Double, bar: Double, available: [Double]) -> (plates: [Double], missing: Double) {
        var left = (min(total, 2000) - bar) / 2, out: [Double] = []
        guard left > 0 else { return ([], 0) }
        for p in available.sorted(by: >) where p >= 0.1 {
            while left >= p - 0.0001 { out.append(p); left -= p }
        }
        return (out, max(0, (left * 2 * 1000).rounded() / 1000))
    }
}

/// The big muscle groups used in summaries and colours.
enum Muscles {
    static let groups = ["Грудь", "Спина", "Плечи", "Руки", "Ноги", "Пресс", "Шея", "Кардио"]

    static func group(of muscle: String) -> String {
        let m = muscle.lowercased()
        if m.contains("груд") { return "Грудь" }
        if m.contains("дельт") || m.contains("плеч") && !m.contains("плечевая") && !m.contains("плечелуч") || m.contains("ротатор") { return "Плечи" }
        if m.contains("бицепс бедра") || m.contains("квадр") || m.contains("ягод") || m.contains("икр") || m.contains("камбал") || m.contains("приводящ") { return "Ноги" }
        if m.contains("бицепс") || m.contains("трицепс") || m.contains("предплеч") || m.contains("плечевая") || m.contains("плечелуч") || m.contains("кист") { return "Руки" }
        if m.contains("широч") || m.contains("спин") || m.contains("трапец") || m.contains("ромб") || m.contains("кругл") || m.contains("разгибатели") { return "Спина" }
        if m.contains("пресс") || m.contains("кос") || m.contains("кор") { return "Пресс" }
        if m.contains("ше") { return "Шея" }
        return "Кардио"
    }

    static func groupTitle(_ g: String) -> String {
        guard Lang.english else { return g }
        switch g {
        case "Грудь": return "Chest"
        case "Спина": return "Back"
        case "Плечи": return "Shoulders"
        case "Руки": return "Arms"
        case "Ноги": return "Legs"
        case "Пресс": return "Core"
        case "Шея": return "Neck"
        case "Кардио": return "Cardio"
        default: return g
        }
    }

    static let english: [String: String] = [
        "Грудные": "Chest", "Верх груди": "Upper chest", "Передние дельты": "Front delts", "Средние дельты": "Side delts",
        "Задние дельты": "Rear delts", "Трицепс": "Triceps", "Бицепс": "Biceps", "Плечевая": "Brachialis", "Плечелучевая": "Brachioradialis",
        "Предплечья": "Forearms", "Сгибатели предплечья": "Wrist flexors", "Разгибатели предплечья": "Wrist extensors", "Широчайшие": "Lats",
        "Середина спины": "Mid back", "Ромбовидные": "Rhomboids", "Большая круглая": "Teres major", "Малая круглая": "Teres minor",
        "Трапеции": "Traps", "Разгибатели спины": "Lower back", "Ротаторная манжета": "Rotator cuff", "Квадрицепсы": "Quads",
        "Бицепс бедра": "Hamstrings", "Ягодицы": "Glutes", "Средняя ягодичная": "Glute medius", "Приводящие": "Adductors", "Икры": "Calves",
        "Камбаловидная": "Soleus", "Пресс": "Abs", "Косые мышцы живота": "Obliques", "Кор": "Core", "Мышцы шеи": "Neck", "Выносливость": "Endurance",
    ]

    static func title(_ m: String) -> String { Lang.english ? english[m] ?? m : m }
}
