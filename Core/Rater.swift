import Foundation

/// Scores a training program from 0 to 100 and explains what to improve.
struct ProgramScore {
    enum Mark: Int { case good, note, warn, bad }

    struct Part: Identifiable {
        var title: String
        var points: Int
        var max: Int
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
        var times: Int
        var low: Double
        var high: Double
        var id: String { muscle }
    }

    var score = 0
    var parts: [Part] = []
    var tips: [Tip] = []
    var muscles: [MuscleLoad] = []

    var title: String {
        switch score {
        case 85...: return L("Отличная программа", "Excellent program")
        case 70..<85: return L("Хорошая программа", "Good program")
        case 55..<70: return L("Неплохо, но есть что улучшить", "Decent, with room to improve")
        case 40..<55: return L("Есть заметные слабые места", "Has clear weak spots")
        default: return L("Слабая программа", "Weak program")
        }
    }
}

enum Rater {
    /// Muscle groups that a program is checked for.
    private struct Target {
        var key: String
        var title: String
        var titleOf: String
        var muscles: Set<String>
        var big: Bool
        var fix: String
    }

    private static var targets: [Target] {
        [
            Target(key: "chest", title: L("Грудь", "Chest"), titleOf: L("грудь", "chest"), muscles: ["Грудные", "Верх груди"], big: true,
                   fix: L("жим лёжа, жим гантелей на наклонной или отжимания на брусьях", "bench press, incline dumbbell press or dips")),
            Target(key: "back", title: L("Спина", "Back"), titleOf: L("спину", "back"), muscles: ["Широчайшие", "Середина спины", "Ромбовидные"], big: true,
                   fix: L("подтягивания или тягу верхнего блока и тягу в наклоне", "pull-ups or pulldowns and a row")),
            Target(key: "shoulders", title: L("Плечи", "Shoulders"), titleOf: L("плечи", "shoulders"), muscles: ["Средние дельты", "Передние дельты", "Задние дельты"], big: false,
                   fix: L("жим стоя и махи гантелями в стороны", "overhead press and lateral raises")),
            Target(key: "biceps", title: L("Бицепс", "Biceps"), titleOf: L("бицепс", "biceps"), muscles: ["Бицепс", "Плечевая"], big: false,
                   fix: L("сгибания рук со штангой или гантелями", "barbell or dumbbell curls")),
            Target(key: "triceps", title: L("Трицепс", "Triceps"), titleOf: L("трицепс", "triceps"), muscles: ["Трицепс"], big: false,
                   fix: L("разгибания рук на блоке или французский жим", "pushdowns or skull crushers")),
            Target(key: "quads", title: L("Квадрицепсы", "Quads"), titleOf: L("квадрицепсы", "quads"), muscles: ["Квадрицепсы"], big: true,
                   fix: L("присед, жим ногами или выпады", "squats, leg press or lunges")),
            Target(key: "hams", title: L("Ягодицы и бицепс бедра", "Glutes and hamstrings"), titleOf: L("ягодицы и бицепс бедра", "glutes and hamstrings"), muscles: ["Ягодицы", "Бицепс бедра"], big: true,
                   fix: L("румынскую тягу, ягодичный мост или сгибания ног", "Romanian deadlifts, hip thrusts or leg curls")),
            Target(key: "calves", title: L("Икры", "Calves"), titleOf: L("икры", "calves"), muscles: ["Икры", "Камбаловидная"], big: false,
                   fix: L("подъёмы на носки стоя и сидя", "standing and seated calf raises")),
            Target(key: "core", title: L("Пресс и корпус", "Core"), titleOf: L("пресс и корпус", "core"), muscles: ["Пресс", "Косые мышцы живота", "Кор"], big: false,
                   fix: L("подъём ног в висе, скручивания или планку", "hanging leg raises, crunches or planks")),
        ]
    }

    /// Weekly sets that suit the goal and level.
    static func range(goal: String, level: String, big: Bool) -> (Double, Double) {
        var r: (Double, Double)
        switch goal {
        case "mass": r = (10, 20)
        case "strength": r = (8, 16)
        case "fat": r = (6, 14)
        default: r = (6, 14)
        }
        if level == "beginner" { r = (r.0 * 0.6, r.1 * 0.75) }
        if level == "advanced" { r = (r.0 * 1.1, r.1 * 1.15) }
        if !big { r = (r.0 * 0.6, r.1 * 0.9) }
        return (r.0.rounded(), r.1.rounded())
    }

    static func rate(_ program: TrainingProgram, library: [String: LibraryExercise]) -> ProgramScore {
        var out = ProgramScore()
        let days = program.trainingDays
        guard !days.isEmpty else {
            out.tips = [.init(mark: .bad, text: L("В программе нет ни одного тренировочного дня — включи хотя бы 2–3 дня.", "There are no training days. Add at least 2–3."))]
            return out
        }

        // Weekly sets per muscle: primary counts in full, secondary as half.
        var weekly: [String: Double] = [:]
        var hitDays: [String: Set<Int>] = [:]
        var patterns = Set<String>()
        var push = 0, pull = 0, upper = 0, lower = 0, heavy = 0, growth = 0, counted = 0, cardioDays = 0
        for day in days {
            var hasCardio = false
            for plan in day.exercises {
                guard let e = library[plan.exId] else { continue }
                if e.kind == "cardio" { hasCardio = true; continue }
                for target in targets {
                    let share: Double = e.primary.contains(where: target.muscles.contains) ? 1 : e.secondary.contains(where: target.muscles.contains) ? 0.5 : 0
                    if share > 0 { weekly[target.key, default: 0] += share * Double(plan.sets) }
                    if share == 1 { hitDays[target.key, default: []].insert(day.index) }
                }
                patterns.insert(e.pattern)
                if e.pattern == "hpush" || e.pattern == "vpush" { push += plan.sets }
                if e.pattern == "hpull" || e.pattern == "vpull" { pull += plan.sets }
                if ["squat", "hinge", "lunge"].contains(e.pattern) || Muscles.group(of: e.primary.first ?? "") == "Ноги" { lower += plan.sets } else if e.kind != "core" { upper += plan.sets }
                if let r = Strength.repRange(plan.reps) {
                    counted += plan.sets
                    if r.lo <= 5 && e.kind == "base" { heavy += plan.sets }
                    if r.hi >= 6 && r.lo <= 15 { growth += plan.sets }
                }
            }
            if hasCardio { cardioDays += 1 }
        }

        func tip(_ m: ProgramScore.Mark, _ ru: String, _ en: String) { out.tips.append(.init(mark: m, text: L(ru, en))) }

        // 1. Volume, 35 points.
        var volume = 0.0
        for target in targets {
            let sets = weekly[target.key] ?? 0
            let r = range(goal: program.goal, level: program.level, big: target.big)
            let times = hitDays[target.key]?.count ?? 0
            out.muscles.append(.init(muscle: target.title, sets: sets, times: times, low: r.0, high: r.1))
            let n = Fmt.num(sets, 1), norm = "\(Int(r.0))–\(Int(r.1))"
            if sets == 0 {
                tip(target.big ? .bad : .note, "\(target.title): отдельно не тренируется. Добавь \(target.fix).", "\(target.title): not trained. Add \(target.fix).")
            } else if sets < r.0 {
                volume += sets / r.0 * 0.8
                tip(sets < r.0 * 0.6 && target.big ? .warn : .note, "Мало нагрузки на \(target.titleOf): \(n) подх. в неделю, а нужно \(norm). Добавь \(target.fix).",
                    "Too little work for \(target.titleOf): \(n) sets a week, \(norm) needed. Add \(target.fix).")
            } else if sets <= r.1 {
                volume += 1
            } else if sets <= r.1 * 1.3 {
                volume += 0.85
                tip(.note, "\(target.title): \(n) подх. в неделю — выше обычной нормы \(norm), следи за восстановлением.", "\(target.title): \(n) sets a week, above the usual \(norm). Watch your recovery.")
            } else {
                volume += 0.4
                tip(.warn, "Слишком много на \(target.titleOf): \(n) подх. в неделю (норма \(norm)) — мышцы не успеют восстановиться.", "Too much for \(target.titleOf): \(n) sets a week (norm \(norm)). Muscles will not recover.")
            }
        }
        let volumeShare = volume / Double(targets.count)
        out.parts.append(.init(title: L("Объём на мышцы", "Weekly volume"), points: Int((volumeShare * 35).rounded()), max: 35))
        if volumeShare > 0.92 { tip(.good, "Объём на все мышцы в норме.", "Weekly volume is on target for every muscle.") }

        // 2. Frequency, 15 points.
        let big = targets.filter(\.big)
        let twice = big.filter { (hitDays[$0.key]?.count ?? 0) >= 2 }.count
        let freq = Double(twice) / Double(big.count)
        out.parts.append(.init(title: L("Частота", "Frequency"), points: Int((6 + freq * 9).rounded()), max: 15))
        if freq == 1 { tip(.good, "Крупные мышцы работают два и больше раз в неделю — лучше всего для роста.", "Big muscles train twice a week or more, best for growth.") }
        else if days.count >= 3 && freq < 0.5 && program.goal != "strength" {
            tip(.note, "Большинство крупных мышц тренируется раз в неделю. Для роста лучше разделить те же подходы на два дня.", "Most big muscles train once a week. Splitting the same sets over two days works better.")
        }

        // 3. Movements, 15 points.
        let basics: [(keys: Set<String>, ru: String, en: String)] = [
            (["squat", "lunge"], "присед или жим ногами", "a squat or leg press"),
            (["hinge"], "наклон с прямой спиной (румынская тяга, ягодичный мост)", "a hip hinge (Romanian deadlift, hip thrust)"),
            (["hpush"], "горизонтальный жим", "a horizontal press"),
            (["vpush"], "жим вверх", "an overhead press"),
            (["hpull"], "горизонтальная тяга", "a row"),
            (["vpull"], "вертикальная тяга", "a pull-up or pulldown"),
        ]
        let missing = basics.filter { $0.keys.isDisjoint(with: patterns) }
        out.parts.append(.init(title: L("Базовые движения", "Main movements"), points: Int((Double(basics.count - missing.count) / Double(basics.count) * 15).rounded()), max: 15))
        if missing.isEmpty { tip(.good, "Есть все базовые движения: присед, наклон, жимы и тяги.", "All main movements are there: squat, hinge, presses and pulls.") }
        else { tip(missing.count > 2 ? .warn : .note, "Не хватает движений: \(missing.map(\.ru).joined(separator: ", ")).", "Missing movements: \(missing.map(\.en).joined(separator: ", ")).") }

        // 4. Balance, 15 points.
        var balance = 15.0
        if push + pull > 0 {
            let ratio = Double(pull) / Double(max(1, push))
            if ratio < 0.65 {
                balance -= 7
                tip(.warn, "Жимов \(push) подходов, а тяг только \(pull). Такой перекос перегружает плечи — добавь тяги для спины.", "\(push) pressing sets but only \(pull) pulling sets. Add rows or pulldowns to protect your shoulders.")
            } else if ratio < 0.9 {
                balance -= 2
                tip(.note, "Жимов немного больше, чем тяг (\(push) и \(pull)). Лучше поровну или с перевесом тяг.", "Slightly more pressing than pulling (\(push) and \(pull)). Equal or more pulling is better.")
            } else if ratio > 2 {
                balance -= 3
                tip(.note, "Тяг заметно больше, чем жимов: грудь и трицепс отстают.", "Much more pulling than pressing: chest and triceps lag behind.")
            } else {
                tip(.good, "Жимы и тяги сбалансированы: \(push) и \(pull) подходов.", "Pressing and pulling are balanced: \(push) and \(pull) sets.")
            }
        }
        if upper > 0 && Double(lower) / Double(upper) < 0.25 {
            balance -= 5
            tip(.warn, "Ноги почти не тренируются: \(lower) подх. против \(upper) на верх тела.", "Legs are barely trained: \(lower) sets against \(upper) for the upper body.")
        }
        out.parts.append(.init(title: L("Баланс", "Balance"), points: Int(max(0, balance)), max: 15))

        // 5. Recovery, 10 points.
        var recovery = 10.0
        if days.count == 7 { recovery -= 6; tip(.bad, "Нет ни одного дня отдыха — мышцы растут, пока отдыхают.", "There is no rest day. Muscles grow while they rest.") }
        if days.count == 1 { recovery -= 4; tip(.warn, "Одна тренировка в неделю — слишком редко. Лучше 2–4.", "One session a week is too rare. 2–4 is better.") }
        if days.count >= 6 && program.level == "beginner" { recovery -= 3; tip(.warn, "\(days.count) тренировок в неделю — много для новичка: 3–4 дня дадут тот же рост.", "\(days.count) sessions a week is a lot for a beginner. 3–4 give the same growth.") }
        let longest = days.map(\.sets).max() ?? 0
        if longest > 30 {
            recovery -= 3
            tip(.warn, "Самая длинная тренировка — \(longest) подходов (≈\(longest * 3) мин). После 25–30 качество падает — раздели её.", "The longest session has \(longest) sets (≈\(longest * 3) min). Quality drops after 25–30, so split it.")
        }
        var clash: [String] = []
        for target in big {
            let hits = hitDays[target.key] ?? []
            if hits.contains(where: { hits.contains(($0 + 1) % 7) }) && (weekly[target.key] ?? 0) >= 8 { clash.append(target.title.lowercased()) }
        }
        if !clash.isEmpty {
            recovery -= 2
            tip(.note, "Одни и те же мышцы два дня подряд: \(clash.joined(separator: ", ")). Мышце нужно около 48 часов отдыха.", "Same muscles two days in a row: \(clash.joined(separator: ", ")). They need about 48 hours.")
        }
        out.parts.append(.init(title: L("Восстановление", "Recovery"), points: Int(max(0, recovery)), max: 10))

        // 6. Fit for the goal, 10 points.
        var fit = 10.0
        switch program.goal {
        case "strength":
            if heavy == 0 { fit = 2; tip(.warn, "Для силы нужны подходы на 3–6 повторений в базовых упражнениях — сейчас их нет.", "Strength needs sets of 3–6 reps in main lifts. There are none.") }
            else if heavy < 9 { fit = 6; tip(.note, "Тяжёлых подходов (3–6 повторений) всего \(heavy) — для силы лучше от 9 в неделю.", "Only \(heavy) heavy sets (3–6 reps). Aim for 9 or more a week.") }
            else { tip(.good, "\(heavy) тяжёлых подходов на 3–6 повторений — то, что нужно для силы.", "\(heavy) heavy sets of 3–6 reps, right for strength.") }
        case "mass":
            let share = counted > 0 ? Double(growth) / Double(counted) : 0
            fit = 3 + share * 7
            if share < 0.6 { tip(.note, "Для роста лучше, чтобы большинство подходов было на 6–15 повторений (сейчас \(Int(share * 100))%).", "For growth most sets should be 6–15 reps (now \(Int(share * 100))%).") }
        case "fat":
            if cardioDays == 0 { fit = 6; tip(.note, "Для похудения добавь кардио 2–3 раза в неделю по 20–30 минут или быструю ходьбу.", "Add cardio 2–3 times a week for 20–30 minutes, or brisk walks.") }
            else { tip(.good, "Кардио \(cardioDays) \(plural(cardioDays, "раз", "раза", "раз")) в неделю — помогает тратить калории.", "Cardio \(cardioDays) times a week helps burn calories.") }
        default: break
        }
        out.parts.append(.init(title: L("Под цель", "Fits the goal"), points: Int(fit.rounded()), max: 10))

        out.score = min(100, max(0, out.parts.reduce(0) { $0 + $1.points }))
        out.tips.sort { $0.mark.rawValue > $1.mark.rawValue }
        return out
    }
}
