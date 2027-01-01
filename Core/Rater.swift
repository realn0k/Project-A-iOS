import Foundation

/// Score of a training program from 0 to 10 with the reasons behind it.
struct ProgramScore {
    enum Mark: Int { case bad, note, good }

    struct Part: Identifiable {
        var title: String
        var value: Double
        var weight: Double
        var id: String { title }
    }

    struct Tip: Identifiable {
        var mark: Mark
        var text: String
        var id: String { text }
    }

    struct MuscleLoad: Identifiable {
        var muscle: String
        var sets: Double
        /// Days a week with at least two sets.
        var times: Int
        var low: Double
        var high: Double
        var id: String { muscle }
    }

    var score = 0.0
    var goal = ""
    var level = ""
    var parts: [Part] = []
    /// What the problems and notes cost.
    var penalty = 0.0
    var tips: [Tip] = []
    var muscles: [MuscleLoad] = []

    var title: String {
        if muscles.isEmpty { return L("Нет тренировок", "No workouts") }
        switch score {
        case 9...: return L("Отличная программа", "Excellent program")
        case 7.5..<9: return L("Хорошая программа", "Good program")
        case 6..<7.5: return L("Неплохо, но есть что улучшить", "Decent, with room to improve")
        case 4..<6: return L("Есть заметные слабые места", "Has clear weak spots")
        default: return L("Слабая программа", "Weak program")
        }
    }
}

/// The rules are the ones of the Windows program, so both show the same number.
enum Rater {
    private static let count = 9
    private static let major = [true, true, true, false, false, true, true, false, false]

    private static var groups: [String] {
        [L("Грудь", "Chest"), L("Спина", "Back"), L("Плечи", "Shoulders"), L("Бицепс", "Biceps"), L("Трицепс", "Triceps"), L("Квадрицепсы", "Quads"),
         L("Ягодицы и бицепс бедра", "Glutes and hamstrings"), L("Икры", "Calves"), L("Пресс", "Abs")]
    }

    /// The same names after «на …».
    private static var objects: [String] {
        [L("грудь", "chest"), L("спину", "back"), L("плечи", "shoulders"), L("бицепс", "biceps"), L("трицепс", "triceps"), L("квадрицепсы", "quads"),
         L("ягодицы и бицепс бедра", "glutes and hamstrings"), L("икры", "calves"), L("пресс", "abs")]
    }

    private static var advice: [String] {
        [L("жим лёжа, жим гантелей на наклонной или отжимания на брусьях", "bench press, incline dumbbell press or dips"),
         L("подтягивания или тягу верхнего блока и тягу в наклоне", "pull-ups or pulldowns and a bent-over row"),
         L("жим стоя и махи гантелями в стороны", "overhead presses and lateral raises"),
         L("сгибания рук со штангой или гантелями", "barbell or dumbbell curls"),
         L("разгибания рук на блоке или французский жим", "triceps pushdowns or skull crushers"),
         L("присед, жим ногами или выпады", "squats, leg presses or lunges"),
         L("румынскую тягу, ягодичный мост или сгибания ног", "Romanian deadlifts, glute bridges or leg curls"),
         L("подъёмы на носки стоя и сидя", "standing and seated calf raises"),
         L("подъём ног в висе, скручивания или планку", "hanging leg raises, crunches or planks")]
    }

    static func group(of muscle: String) -> Int? {
        let m = muscle.lowercased().trimmingCharacters(in: .whitespaces)
        func has(_ list: String...) -> Bool { list.contains(where: m.contains) }
        if has("бицепс бедра", "ягод") { return 6 }
        if has("груд") { return 0 }
        if has("широч", "середина спины", "ромб", "кругл") || m == "спина" { return 1 }
        if has("дельт") || m == "плечи" { return 2 }
        if has("бицепс", "плечевая", "плечелуч") { return 3 }
        if has("трицепс") { return 4 }
        if has("квадр") { return 5 }
        if has("икр", "камбал") { return 7 }
        if has("пресс", "косые", "живот") || m == "кор" { return 8 }
        return nil
    }

    /// The middle of a rep range, 0 for sets on time.
    static func reps(_ text: String) -> Double {
        let t = text.lowercased().trimmingCharacters(in: .whitespaces)
        if t.contains("мин") || t.contains("сек") || t.hasSuffix(" с") || t.hasSuffix(" с.") { return 0 }
        if t.contains("отказ") { return 12 }
        let n = t.components(separatedBy: CharacterSet(charactersIn: "0123456789").inverted).compactMap { Int($0.prefix(5)) }
        guard let first = n.first else { return 0 }
        return n.count == 1 ? Double(first) : Double(first + n[1]) / 2
    }

    private static func half(_ v: Double) -> Double { (v * 2).rounded() / 2 }
    private static func number(_ v: Double) -> String { Fmt.num(half(v)) }

    private static func sets(_ v: Double) -> String {
        let n = half(v), whole = n == n.rounded()
        return "\(Fmt.num(n)) \(L(whole ? plural(Int(n), "подход", "подхода", "подходов") : "подхода", n == 1 ? "set" : "sets"))"
    }

    /// What a program adds up to in a week.
    private struct Week {
        var days = 0, sets = 0, longest = 0, most = 0
        var push = 0, pull = 0, cardio = 0, heavy = 0, growth = 0, counted = 0
        /// Sets for every muscle group by day: main muscles count in full, helping ones as half.
        var load = Array(repeating: Array(repeating: 0.0, count: Rater.count), count: 7)
        var total = Array(repeating: 0.0, count: Rater.count)
        var times = Array(repeating: 0, count: Rater.count)
        var patterns: [String: Int] = [:]
        var rear = false

        init(_ p: TrainingProgram, _ library: [String: LibraryExercise]) {
            for (i, d) in p.days.prefix(7).enumerated() where !d.isRest {
                days += 1
                most = max(most, d.exercises.count)
                var session = 0, cardioToday = false
                for plan in d.exercises {
                    let n = max(1, plan.sets), e = library[plan.exId]
                    session += n
                    if ["face_pull", "rear_delt_fly", "band_pull_apart"].contains(plan.exId) { rear = true }
                    if let pattern = e?.pattern, !pattern.isEmpty { patterns[pattern, default: 0] += n }
                    if e?.pattern == "hpush" || e?.pattern == "vpush" { push += n }
                    if e?.pattern == "hpull" || e?.pattern == "vpull" { pull += n }
                    if e?.group == "Кардио" || e?.kind == "cardio" { cardioToday = true; continue }
                    let main = Set((e?.primary ?? []).compactMap(Rater.group)), help = Set((e?.secondary ?? []).compactMap(Rater.group)).subtracting(main)
                    for g in main { load[i][g] += Double(n) }
                    for g in help { load[i][g] += Double(n) * 0.5 }
                    let r = Rater.reps(plan.reps)
                    if r > 0 {
                        counted += n
                        if e?.kind == "base" && r <= 6 { heavy += n }
                        if r >= 6 && r <= 15 { growth += n }
                    }
                }
                sets += session
                longest = max(longest, session)
                if cardioToday { cardio += 1 }
            }
            for g in 0..<Rater.count {
                total[g] = load.reduce(0) { $0 + $1[g] }
                times[g] = load.filter { $0[g] >= 2 }.count
            }
        }
    }

    /// Weekly sets that suit the goal and level, for every group.
    private static func ranges(_ goal: String, _ level: String) -> [(low: Double, high: Double)] {
        var big = (low: 10.0, high: 20.0), small = (low: 6.0, high: 16.0)
        switch goal {
        case "strength", "fat": big = (6, 16); small = (3, 12)
        case "tone": big = (8, 18); small = (4, 14)
        default: break
        }
        if level == "beginner" { big = (big.low - 2, big.high - 2); small = (small.low - 2, small.high - 2) }
        if level == "advanced" { big.high += 4; small.high += 2 }
        var out = major.map { $0 ? big : small }
        out[7].low = max(2, small.low - 2)
        out[8] = (3, 16)
        return out
    }

    private typealias Say = (ProgramScore.Mark, String, String) -> Void

    /// `goal` and `level` of the user stand in for the ones a program does not name.
    static func rate(_ p: TrainingProgram, library: [String: LibraryExercise], goal userGoal: String = "", level userLevel: String = "") -> ProgramScore {
        var s = ProgramScore()
        s.goal = [p.goal, userGoal].first { !$0.isEmpty } ?? "mass"
        s.level = [p.level, userLevel].first { !$0.isEmpty } ?? "intermediate"
        let w = Week(p, library)
        var tips: [ProgramScore.Tip] = []
        func say(_ m: ProgramScore.Mark, _ ru: String, _ en: String) { tips.append(.init(mark: m, text: L(ru, en))) }
        guard w.days > 0 else {
            say(.bad, "В программе нет ни одного тренировочного дня — включи хотя бы 2–3 дня.", "This program has no workout days. Add at least two or three.")
            s.tips = tips
            return s
        }
        let range = ranges(s.goal, s.level)
        s.muscles = groups.enumerated().map { g, title in .init(muscle: title, sets: w.total[g], times: w.times[g], low: range[g].low, high: range[g].high) }
        s.parts = [
            .init(title: L("Объём", "Volume"), value: volume(w, range, say), weight: 0.25),
            .init(title: L("Частота", "Frequency"), value: frequency(w, s.goal, say), weight: 0.18),
            .init(title: L("Баланс", "Balance"), value: balance(w, s.goal, say), weight: 0.2),
            .init(title: L("База", "Main movements"), value: movements(w, say), weight: 0.15),
            .init(title: L("Отдых", "Recovery"), value: recovery(w, p, s.goal, s.level, say), weight: 0.1),
            .init(title: L("Под цель", "Fits the goal"), value: fit(w, s.goal, say), weight: 0.12),
        ]
        s.penalty = 0.7 * Double(tips.filter { $0.mark == .bad }.count) + 0.2 * Double(tips.filter { $0.mark == .note }.count)
        let sum = s.parts.reduce(0) { $0 + $1.value * $1.weight }, weight = s.parts.reduce(0) { $0 + $1.weight }
        var total = sum / weight - s.penalty
        if w.sets < 12 { total = min(total, 4) }
        s.score = (clamp(total) * 10).rounded() / 10
        // Problems first, then advice, then what is good.
        s.tips = [ProgramScore.Mark.bad, .note, .good].flatMap { m in tips.filter { $0.mark == m } }
        return s
    }

    private static func clamp(_ v: Double) -> Double { max(0, min(10, v)) }

    private static func volume(_ w: Week, _ range: [(low: Double, high: Double)], _ say: Say) -> Double {
        var sum = 0.0, weight = 0.0, fine = true
        for g in 0..<count {
            let v = w.total[g], lo = range[g].low, hi = range[g].high, big = major[g]
            let score = v >= lo && v <= hi ? 1 : v < lo ? v / lo : max(0.3, 1 - (v - hi) / hi)
            sum += score * (big ? 2 : 1)
            weight += big ? 2 : 1
            if big && (v < lo || v > hi * 1.4) { fine = false }
            let norm = number(lo) + "–" + number(hi), name = groups[g], object = objects[g]
            if v < lo * 0.5 {
                if big {
                    say(.bad, "Мало нагрузки на \(object): \(sets(v)) в неделю, а нужно \(norm). Добавь \(advice[g]).", "Too little work for \(object): \(sets(v)) a week. Aim for \(norm). Add \(advice[g]).")
                } else if v < 0.5 {
                    say(.note, "\(name) отдельно не тренируется. Если хочешь развить — добавь \(advice[g]).", "\(name): no direct work. To develop it, add \(advice[g]).")
                }
            } else if v < lo {
                say(.note, "\(name): \(sets(v)) в неделю — чуть меньше оптимума (\(norm)).", "\(name): \(sets(v)) a week, just under the target (\(norm)).")
            } else if v > hi * (big ? 1.4 : 1.6) {
                say(.bad, "Слишком много на \(object): \(sets(v)) в неделю (норма \(norm)) — мышцы не успеют восстановиться.", "Too much work for \(object): \(sets(v)) a week (target \(norm)). Muscles will not recover in time.")
            } else if v > hi {
                say(.note, "\(name): \(sets(v)) — у верхней границы (\(norm)), следи за восстановлением.", "\(name): \(sets(v)), at the upper limit (\(norm)). Watch your recovery.")
            }
        }
        if fine {
            let norm = number(range[0].low) + "–" + number(range[0].high)
            say(.good, "Объём на крупные мышцы в оптимуме: \(norm) подходов в неделю.", "Major muscles get the right volume: \(norm) sets a week.")
        }
        return 10 * sum / weight
    }

    private static func frequency(_ w: Week, _ goal: String, _ say: Say) -> Double {
        let trained = (0..<count).filter { major[$0] && w.total[$0] >= 1 }
        guard !trained.isEmpty else { return 0 }
        let once = trained.filter { w.times[$0] < 2 }
        if once.isEmpty {
            say(.good, "Крупные мышцы нагружаются 2 и больше раз в неделю — оптимально для роста.", "Major muscles are trained at least twice a week, best for growth.")
        } else {
            let list = once.map { groups[$0].lowercased() }.joined(separator: ", "), name = list.prefix(1).uppercased() + list.dropFirst()
            say(.note, "\(name) — \(once.count == 1 ? "тренируется" : "тренируются") 1 раз в неделю. Для роста лучше 2 раза: раздели подходы на два дня.",
                "\(name): trained once a week. For growth, spread the sets over two days.")
        }
        let share = goal == "fat" || goal == "tone" ? 0.7 : 0.45
        return 10 * (Double(trained.count - once.count) + Double(once.count) * share) / Double(trained.count)
    }

    private static func balance(_ w: Week, _ goal: String, _ say: Say) -> Double {
        var out = 10.0
        if w.push + w.pull > 0 {
            let ratio = w.push == 0 ? 3 : Double(w.pull) / Double(w.push)
            if ratio < 0.6 {
                out -= 3.5
                say(.bad, "Жимов \(sets(Double(w.push))), а тяг только \(w.pull). Такой перекос сутулит и перегружает плечи — добавь тяги для спины.",
                    "\(sets(Double(w.push))) of presses but only \(w.pull) of pulls. Add rows or pulldowns to protect your shoulders.")
            } else if ratio < 0.85 {
                out -= 1.5
                say(.note, "Жимов немного больше, чем тяг (\(w.push) против \(w.pull)). Лучше поровну или с перевесом тяг.", "Slightly more pressing than pulling (\(w.push) vs \(w.pull)). Equal or more pulling is better.")
            } else if ratio > 2.2 && w.push < 6 {
                out -= 1.5
                say(.note, "Тяг заметно больше, чем жимов — грудь и трицепс отстают. Добавь жим лёжа или отжимания.", "Far more pulling than pressing. Add bench presses or push-ups for the chest and triceps.")
            } else {
                say(.good, "Жимы и тяги сбалансированы: \(w.push) и \(w.pull) подходов.", "Pressing and pulling are balanced: \(w.push) and \(w.pull) sets.")
            }
        }
        let quads = w.total[5], back = w.total[6], upper = w.total[0] + w.total[1] + w.total[2], legs = quads + back
        if upper > 0 && legs < upper * 0.3 {
            out -= 3
            say(.bad, "Ноги почти не тренируются: \(sets(legs)) против \(number(upper)) на верх тела. Ноги — самые большие мышцы, их нельзя пропускать.",
                "Legs are barely trained: \(sets(legs)) against \(number(upper)) for the upper body. They are your biggest muscles.")
        } else if quads >= 2 && back >= 2 {
            if back / quads < 0.5 {
                out -= 1.5
                say(.note, "Задняя поверхность бедра отстаёт от квадрицепсов — добавь румынскую тягу или сгибания ног.", "Hamstrings get less work than quads. Add Romanian deadlifts or leg curls.")
            } else if back / quads > 3 && goal != "tone" {
                out -= 1
                say(.note, "Квадрицепсам мало работы по сравнению с ягодицами — добавь присед или жим ногами.", "Quads get less work than glutes. Add squats or leg presses.")
            }
        }
        if w.push >= 14 && !w.rear {
            out -= 0.7
            say(.note, "Много жимов — добавь лицевую тягу или разведения на задние дельты: это бережёт плечевые суставы.", "A lot of pressing. Add face pulls or rear delt flyes to protect your shoulder joints.")
        }
        return clamp(out)
    }

    private static func movements(_ w: Week, _ say: Say) -> Double {
        let need: [(keys: [String], ru: String, en: String)] = [
            (["squat", "lunge"], "присед или жим ногами", "squat or leg press"),
            (["hinge"], "наклон с прямой спиной (румынская или становая тяга, ягодичный мост)", "hip hinge (Romanian deadlift, deadlift or glute bridge)"),
            (["hpush"], "горизонтальный жим (жим лёжа, отжимания)", "horizontal push (bench press or push-up)"),
            (["vpush"], "жим вверх (жим стоя или сидя)", "overhead press"),
            (["hpull"], "горизонтальная тяга (тяга в наклоне, тяга блока к поясу)", "horizontal pull (bent-over or seated row)"),
            (["vpull"], "вертикальная тяга (подтягивания, тяга верхнего блока)", "vertical pull (pull-up or lat pulldown)"),
        ]
        let missing = need.filter { !$0.keys.contains { w.patterns[$0] != nil } }
        var out = 10 - 1.4 * Double(missing.count)
        if missing.isEmpty {
            say(.good, "Есть все базовые движения: присед, наклон, жимы и тяги.", "All main movements are there: squat, hinge, presses and pulls.")
        } else {
            say(missing.count >= 3 ? .bad : .note, "Не хватает \(missing.count == 1 ? "базового движения" : "базовых движений"): \(missing.map(\.ru).joined(separator: "; ")).",
                "Missing main movements: \(missing.map(\.en).joined(separator: "; ")).")
        }
        if w.total[8] < 2 {
            out -= 0.8
            say(.note, "Нет упражнений на пресс и корпус — добавь планку или подъём ног на 2–3 подхода.", "No core work. Add 2–3 sets of planks or leg raises.")
        }
        return clamp(out)
    }

    private static func recovery(_ w: Week, _ p: TrainingProgram, _ goal: String, _ level: String, _ say: Say) -> Double {
        var out = 10.0
        if w.days == 1 {
            out -= 4
            say(.bad, "Одна тренировка в неделю — слишком редко для прогресса. Лучше 2–4.", "One workout a week is too little for progress. 2–4 is better.")
        }
        if w.days == 7 {
            out -= 4
            say(.bad, "Нет ни одного дня отдыха — мышцы растут, пока отдыхают.", "There is no rest day. Muscles grow while they rest.")
        } else if w.days == 6 && level == "beginner" {
            out -= 2
            say(.note, "6 тренировок в неделю — много для новичка: 3–4 дня дадут тот же рост с меньшей усталостью.", "Six workouts a week is a lot for a beginner. Three or four give the same growth.")
        }
        let minutes = Int((Double(w.longest) * 2.6 / 5).rounded()) * 5
        if w.longest > 32 {
            out -= 2.5
            say(.bad, "Самая длинная тренировка — \(w.longest) подходов (≈\(minutes) мин). После 25–30 подходов качество падает — раздели её на два дня.", "The longest workout has \(w.longest) sets (≈\(minutes) min). Quality drops after 25–30, so split it.")
        } else if w.longest > 26 {
            out -= 1
            say(.note, "Самая длинная тренировка — \(w.longest) подходов (≈\(minutes) мин): это на грани.", "The longest workout has \(w.longest) sets (≈\(minutes) min), close to the limit.")
        }
        let average = Double(w.sets) / Double(w.days)
        if average < 8 && goal != "fat" && w.days >= 2 {
            out -= 1
            say(.note, "Тренировки короткие — в среднем \(sets(average.rounded())). Можно добавить 1–2 упражнения.", "Workouts are short, \(sets(average.rounded())) on average. You can add 1–2 exercises.")
        }
        if w.most > 10 {
            out -= 1
            say(.note, "В одной тренировке больше 10 упражнений — лучше меньше упражнений, но больше подходов в главных.", "More than 10 exercises in one workout. Try fewer, with more sets of the main ones.")
        }
        var clashes = 0, where_: [String] = []
        for i in 0..<7 {
            let next = (i + 1) % 7
            guard p.days.indices.contains(i), p.days.indices.contains(next), !p.days[i].isRest, !p.days[next].isRest else { continue }
            for g in 0..<count where major[g] && w.load[i][g] >= 5 && w.load[next][g] >= 5 {
                clashes += 1
                if where_.count < 2 { where_.append("\(groups[g].lowercased()) — \(Names.weekdaysShort[i].lowercased()) \(L("и", "and")) \(Names.weekdaysShort[next].lowercased())") }
            }
        }
        if clashes > 0 {
            out -= Double(min(3, clashes))
            let list = where_.joined(separator: "; ")
            say(clashes >= 3 ? .bad : .note, "Одни и те же мышцы два дня подряд: \(list). Мышце нужно около 48 часов на восстановление.", "Same muscles two days in a row: \(list). They need about 48 hours to recover.")
        }
        if out >= 9.5 {
            say(.good, "Нагрузка и отдых в балансе: \(w.days) \(plural(w.days, "тренировка", "тренировки", "тренировок")) в неделю, до \(w.longest) подходов за раз.",
                "Work and rest are balanced: \(w.days) workouts a week, up to \(w.longest) sets each.")
        }
        return clamp(out)
    }

    private static func fit(_ w: Week, _ goal: String, _ say: Say) -> Double {
        var out = 10.0
        switch goal {
        case "strength":
            if w.heavy == 0 {
                out -= 6
                say(.bad, "Для силы нужны тяжёлые подходы на 3–6 повторений в базовых упражнениях — сейчас их нет.", "Strength needs heavy sets of 3–6 reps in the main lifts. There are none.")
            } else if w.heavy < 9 {
                out -= 2
                say(.note, "Тяжёлых подходов (3–6 повторений) всего \(w.heavy) — для силы лучше от 9 в неделю.", "Only \(w.heavy) heavy sets (3–6 reps). Aim for 9 or more a week.")
            } else {
                say(.good, "\(w.heavy) \(plural(w.heavy, "тяжёлый подход", "тяжёлых подхода", "тяжёлых подходов")) на 3–6 повторений в базе — то, что нужно для силы.", "\(w.heavy) heavy sets of 3–6 reps, right for strength.")
            }
        case "fat":
            if w.cardio == 0 {
                out -= 3
                say(.note, "Для похудения добавь кардио 2–3 раза в неделю по 20–30 минут или быструю ходьбу.", "For fat loss, add cardio 2–3 times a week for 20–30 minutes, or brisk walks.")
            } else {
                say(.good, "Кардио \(w.cardio) \(plural(w.cardio, "раз", "раза", "раз")) в неделю — помогает тратить калории.", "Cardio \(w.cardio) times a week helps to burn calories.")
            }
            if w.counted < 20 {
                out -= 2
                say(.note, "На похудении важно сохранить силовые — иначе вместе с жиром уходят мышцы.", "Keep lifting while you lose weight, or muscle goes together with fat.")
            }
        case "mass":
            let share = w.counted > 0 ? Double(w.growth) / Double(w.counted) : 0, percent = Int((share * 100).rounded())
            if w.counted == 0 {
                out -= 4
            } else if share < 0.5 {
                out -= 3
                say(.note, "Для роста мышц лучше, чтобы большинство подходов было на 6–15 повторений (сейчас \(percent)%).", "For growth, most sets should have 6–15 reps (now \(percent)%).")
            } else {
                say(.good, "\(percent)% подходов — на 6–15 повторений: оптимально для роста мышц.", "\(percent)% of sets have 6–15 reps, best for growth.")
            }
        default:
            if w.counted == 0 { out -= 4 } else { say(.good, "Повторения и объём подходят для формы и тонуса.", "Reps and volume suit staying in shape.") }
        }
        return clamp(out)
    }
}
