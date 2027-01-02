import Foundation

/// Numbers about gym visits.
enum VisitStats {
    static func count(_ visits: Set<Day>, from: Day, to: Day) -> Int {
        visits.reduce(0) { $0 + ($1 >= from && $1 <= to ? 1 : 0) }
    }

    /// Visits for each of the last `weeks` weeks, oldest first.
    static func byWeek(_ visits: Set<Day>, weeks: Int, today: Day) -> [(start: Day, count: Int)] {
        (0..<weeks).reversed().map { back in
            let start = today.weekStart - back * 7
            return (start, count(visits, from: start, to: start + 6))
        }
    }

    static func byMonth(_ visits: Set<Day>, year: Int) -> [Int] {
        var out = Array(repeating: 0, count: 12)
        for d in visits {
            let p = d.parts
            if p.year == year { out[p.month - 1] += 1 }
        }
        return out
    }

    /// Weeks in a row with at least `perWeek` visits. The current week counts only when it is done.
    static func weekStreak(_ visits: Set<Day>, perWeek: Int, today: Day) -> (current: Int, best: Int) {
        guard let first = visits.min().map({ max($0, today - 7320) }), perWeek > 0 else { return (0, 0) }
        var week = first.weekStart, run = 0, best = 0
        while week <= today {
            let n = count(visits, from: week, to: week + 6)
            if n >= perWeek { run += 1; best = max(best, run) } else if week + 6 < today { run = 0 }
            week = week + 7
        }
        return (run, best)
    }
}

/// Tonnage and sets from the detailed set log.
enum VolumeStats {
    static func volume(_ sets: [String: [SetEntry]]) -> Double {
        sets.values.reduce(0) { $0 + $1.reduce(0) { $0 + $1.volume } }
    }

    static func setCount(_ sets: [String: [SetEntry]]) -> Int {
        sets.values.reduce(0) { $0 + $1.filter { $0.done && $0.kind != .warm }.count }
    }
}

struct Award: Identifiable {
    var id: String
    var icon: String
    var color: String
    var title: String
    var about: String
    var value: Int
    var goal: Int

    var got: Bool { value >= goal }
    var share: Double { min(1, Double(max(0, value)) / Double(max(1, goal))) }
}

enum Awards {
    struct Facts {
        var visits = 0
        var bestWeekStreak = 0
        var bestMonth = 0
        var bestYear = 0
        var proteinDays = 0
        var strengthRecords = 0
        var strengthExercises = 0
        var weights = 0
        var suppDays = 0
        var customExercises = 0
        var tasksDone = 0
        var perfectDays = 0
        var bestHabitStreak = 0
        var journalDays = 0
        var meditationMinutes = 0
        var focusMinutes = 0
        var tonnage = 0.0
        var measures = 0
    }

    static func all(_ f: Facts) -> [Award] {
        func a(_ id: String, _ icon: String, _ color: String, _ ru: String, _ en: String, _ aboutRu: String, _ aboutEn: String, _ value: Int, _ goal: Int) -> Award {
            Award(id: id, icon: icon, color: color, title: L(ru, en), about: L(aboutRu, aboutEn), value: value, goal: goal)
        }
        return [
            a("w1", "figure.walk", "#30D158", "Первый шаг", "First step", "Первая тренировка", "Your first workout", f.visits, 1),
            a("w10", "flame.fill", "#FF9F0A", "Разогрев", "Warmed up", "10 тренировок", "10 workouts", f.visits, 10),
            a("w50", "bolt.fill", "#FFD60A", "Втянулся", "Hooked", "50 тренировок", "50 workouts", f.visits, 50),
            a("w100", "trophy.fill", "#FFD60A", "Сотня", "The hundred", "100 тренировок", "100 workouts", f.visits, 100),
            a("w250", "crown.fill", "#BF5AF2", "Легенда зала", "Gym legend", "250 тренировок", "250 workouts", f.visits, 250),
            a("s4", "calendar.badge.checkmark", "#0A84FF", "Месяц без пропусков", "A month without a miss", "4 недели подряд по плану", "4 weeks in a row on plan", f.bestWeekStreak, 4),
            a("s12", "shield.fill", "#5E5CE6", "Железная воля", "Iron will", "12 недель подряд по плану", "12 weeks in a row on plan", f.bestWeekStreak, 12),
            a("m12", "calendar", "#64D2FF", "Полный месяц", "Full month", "12 тренировок за месяц", "12 workouts in a month", f.bestMonth, 12),
            a("y100", "star.fill", "#FF9F0A", "Год силы", "Year of strength", "100 тренировок за год", "100 workouts in a year", f.bestYear, 100),
            a("p7", "fork.knife", "#0A84FF", "Белковый", "Protein week", "7 дней с нормой белка", "7 days with the protein goal", f.proteinDays, 7),
            a("p30", "fork.knife.circle.fill", "#0A84FF", "Белковый марафон", "Protein marathon", "30 дней с нормой белка", "30 days with the protein goal", f.proteinDays, 30),
            a("r20", "chart.line.uptrend.xyaxis", "#30D158", "Дневник силы", "Strength log", "20 записанных подходов", "20 logged sets", f.strengthRecords, 20),
            a("e10", "square.grid.3x3.fill", "#66D4CF", "Универсал", "All-rounder", "Записи в 10 разных упражнениях", "Records in 10 exercises", f.strengthExercises, 10),
            a("b10", "scalemass.fill", "#AC8E68", "Под контролем", "In control", "10 записей веса тела", "10 body weight entries", f.weights, 10),
            a("d14", "pills.fill", "#FF6482", "Дисциплина", "Discipline", "14 дней со всеми добавками", "14 days with every supplement", f.suppDays, 14),
            a("c1", "wand.and.stars", "#BF5AF2", "Изобретатель", "Inventor", "Своё упражнение", "Your own exercise", f.customExercises, 1),
            a("t10", "checkmark.circle.fill", "#30D158", "Дела пошли", "Getting things done", "10 выполненных задач", "10 tasks done", f.tasksDone, 10),
            a("t100", "checklist", "#0A84FF", "Продуктивный", "Productive", "100 выполненных задач", "100 tasks done", f.tasksDone, 100),
            a("t1000", "sparkles", "#FFD60A", "Тысячник", "One thousand", "1000 выполненных задач", "1000 tasks done", f.tasksDone, 1000),
            a("h7", "link", "#FF9F0A", "Привычка", "Habit", "7 дней подряд одно дело", "One habit 7 days in a row", f.bestHabitStreak, 7),
            a("h30", "infinity", "#FF375F", "Часть жизни", "Part of life", "30 дней подряд одно дело", "One habit 30 days in a row", f.bestHabitStreak, 30),
            a("f7", "checkmark.seal.fill", "#30D158", "Идеальная неделя", "Perfect week", "7 дней, когда сделано всё", "7 days with everything done", f.perfectDays, 7),
            a("j10", "book.closed.fill", "#AC8E68", "Летописец", "Chronicler", "10 записей в дневнике", "10 journal entries", f.journalDays, 10),
            a("z60", "leaf.fill", "#66D4CF", "Спокойствие", "Calm", "60 минут медитации", "60 minutes of meditation", f.meditationMinutes, 60),
            a("o600", "timer", "#5E5CE6", "Глубокая работа", "Deep work", "10 часов с таймером фокуса", "10 hours with the focus timer", f.focusMinutes, 600),
            a("k100", "dumbbell.fill", "#FF453A", "Сто тонн", "Hundred tonnes", "100 тонн поднято за всё время", "100 tonnes lifted in total", Int(f.tonnage / 1000), 100),
            a("g5", "ruler.fill", "#64D2FF", "Портной", "Tailor", "5 дней с замерами тела", "5 days with body measurements", f.measures, 5),
        ]
    }
}

/// Body measurements. New in version 2.
enum BodyPart: String, CaseIterable, Identifiable {
    case waist, chest, hips, neck, shoulders, bicepsL, bicepsR, thighL, thighR, calf, fat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .waist: return L("Талия", "Waist")
        case .chest: return L("Грудь", "Chest")
        case .hips: return L("Бёдра", "Hips")
        case .neck: return L("Шея", "Neck")
        case .shoulders: return L("Плечи", "Shoulders")
        case .bicepsL: return L("Бицепс левый", "Left biceps")
        case .bicepsR: return L("Бицепс правый", "Right biceps")
        case .thighL: return L("Бедро левое", "Left thigh")
        case .thighR: return L("Бедро правое", "Right thigh")
        case .calf: return L("Икра", "Calf")
        case .fat: return L("Процент жира", "Body fat")
        }
    }

    var unit: String { self == .fat ? "%" : L("см", "cm") }

    /// Where a smaller number is usually the goal.
    var lessIsBetter: Bool { self == .waist || self == .fat || self == .neck }
}

enum BodyStats {
    static func bmi(weight: Double, height: Double) -> Double? {
        guard weight > 0, height > 50 else { return nil }
        return weight / (height / 100 * height / 100)
    }

    static func bmiTitle(_ v: Double) -> String {
        switch v {
        case ..<18.5: return L("ниже нормы", "below normal")
        case ..<25: return L("норма", "normal")
        case ..<30: return L("выше нормы", "above normal")
        default: return L("ожирение", "obese")
        }
    }

    /// US Navy estimate from tape measurements in centimetres.
    static func fat(sex: String, height: Double, waist: Double, neck: Double, hips: Double) -> Double? {
        guard height > 0, waist > neck, neck > 0 else { return nil }
        let v: Double
        if sex == "f" {
            guard waist + hips > neck, hips > 0 else { return nil }
            v = 495 / (1.29579 - 0.35004 * log10(waist + hips - neck) + 0.22100 * log10(height)) - 450
        } else {
            v = 495 / (1.0324 - 0.19077 * log10(waist - neck) + 0.15456 * log10(height)) - 450
        }
        return v.isFinite && v > 1 && v < 70 ? (v * 10).rounded() / 10 : nil
    }

    /// Least squares change per week, from points inside the last `days`.
    static func trend(_ points: [(Day, Double)], days: Int, today: Day) -> Double? {
        let p = points.filter { today - $0.0 <= days && $0.0 <= today }
        guard p.count >= 3, let first = p.map(\.0).min() else { return nil }
        let xs = p.map { Double($0.0 - first) }, ys = p.map(\.1)
        let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
        let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return nil }
        let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        return sxy / sxx * 7
    }
}
