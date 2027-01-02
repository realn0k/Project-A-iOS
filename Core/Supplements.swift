import Foundation

struct Supplement: Hashable, Identifiable {
    var id: String = Ids.new()
    var name: String = ""
    /// One of the shared names below or `sf:<symbol>` / an emoji.
    var icon: String = "capsule"
    var color: String = "#0A84FF"
    var dose: Double = 1
    var unit: String = "г"
    var times: [String] = ["09:00"]
    /// all, training, rest or custom (the weekdays of `mask`)
    var days: String = "all"
    var mask: Int = 127
    var start: Day = .today
    /// Weeks on and off; 0 is without end.
    var courseWeeks: Int = 0
    var breakWeeks: Int = 0
    var loadDays: Int = 0
    var loadDose: Double = 0
    var loadTimes: Int = 0
    var remind: Bool = true
    var active: Bool = true
    var note: String = ""
    /// time: at each time; day: the same number of intakes at any time of the day.
    var mode: String = "time"
    var remindAt: String = "20:00"
    /// What one intake adds to nutrition, in `Metric` order.
    var nutr: [Double] = Array(repeating: 0, count: 7)

    var anyTime: Bool { mode == "day" }
    var hasNutrition: Bool { nutr.contains { $0 > 0 } }

    /// The first eight are known to the computer.
    static let units = ["г", "мг", "мкг", "МЕ", "капс.", "таб.", "мл", "порц.", "мерн. л.", "кап."]

    /// `n` only matters in English: 1 serving, 2 servings.
    static func unitTitle(_ u: String, _ n: Double = 0) -> String {
        guard Lang.english else { return u }
        let one = n == 1
        switch u {
        case "г": return "g"
        case "мг": return "mg"
        case "мкг": return "mcg"
        case "МЕ": return "IU"
        case "мл": return "ml"
        case "капс.": return one ? "cap" : "caps"
        case "таб.": return one ? "tab" : "tabs"
        case "порц.": return one ? "serving" : "servings"
        case "мерн. л.": return one ? "scoop" : "scoops"
        case "кап.": return one ? "drop" : "drops"
        default: return u
        }
    }

    static func parse(_ line: String) -> Supplement? {
        var map: [String: String] = [:]
        for part in line.components(separatedBy: "\t") {
            guard let i = part.firstIndex(of: "=") else { continue }
            map[String(part[..<i])] = String(part[part.index(after: i)...])
        }
        guard let id = map["id"], !id.isEmpty, let name = map["name"]?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        var s = Supplement()
        s.id = id
        s.name = name
        if let v = map["icon"], !v.isEmpty { s.icon = v }
        if let v = map["color"], TaskPalette.rgb(v) != nil { s.color = v }
        if let v = map["dose"].flatMap(Fmt.double), v > 0 { s.dose = v }
        if let v = map["unit"], !v.isEmpty { s.unit = v }
        if let v = map["times"] {
            let list = v.components(separatedBy: ",").compactMap(Clock.parse).map(Clock.text)
            if !list.isEmpty { s.times = list }
        }
        if let v = map["days"], ["all", "training", "rest", "custom"].contains(v) { s.days = v }
        if let v = map["mask"].flatMap({ Int($0) }), v & 127 != 0 { s.mask = v & 127 }
        if let v = map["start"].flatMap(Day.init(key:)) { s.start = v }
        s.courseWeeks = (map["course"].flatMap { Int($0) } ?? 0).within(0...5000)
        s.breakWeeks = (map["break"].flatMap { Int($0) } ?? 0).within(0...5000)
        s.loadDays = (map["loadDays"].flatMap { Int($0) } ?? 0).within(0...5000)
        s.loadDose = max(0, map["loadDose"].flatMap(Fmt.double) ?? 0)
        s.loadTimes = min(6, max(0, map["loadTimes"].flatMap { Int($0) } ?? 0))
        s.remind = map["remind"] != "0"
        s.active = map["active"] != "0"
        s.note = map["note"] ?? ""
        s.mode = map["mode"] == "day" ? "day" : "time"
        if let v = map["remindAt"].flatMap(Clock.parse) { s.remindAt = Clock.text(v) }
        for (i, v) in (map["nutr"] ?? "").components(separatedBy: ",").prefix(7).enumerated() { s.nutr[i] = max(0, Fmt.double(v) ?? 0) }
        return s
    }

    var line: String {
        let pairs: [(String, String)] = [
            ("id", Lines.clean(id)), ("name", Lines.clean(name)), ("icon", Lines.clean(icon)), ("color", color), ("dose", Fmt.file(dose)), ("unit", Lines.clean(unit)),
            ("times", times.joined(separator: ",")), ("days", days), ("mask", "\(mask)"), ("start", start.key), ("course", "\(courseWeeks)"),
            ("break", "\(breakWeeks)"), ("loadDays", "\(loadDays)"), ("loadDose", Fmt.file(loadDose)), ("loadTimes", "\(loadTimes)"),
            ("remind", remind ? "1" : "0"), ("active", active ? "1" : "0"), ("note", Lines.clean(note)), ("mode", mode), ("remindAt", remindAt),
            ("nutr", nutr.map(Fmt.file).joined(separator: ",")),
        ]
        return pairs.map { "\($0.0)=\($0.1)" }.joined(separator: "\t")
    }

    /// Even spread of intakes between 8:00 and 20:00, rounded to 5 minutes.
    static func defaultTimes(_ n: Int) -> [String] {
        guard n > 1 else { return ["09:00"] }
        return (0..<n).map { i in
            let m = 480 + 720 * Double(i) / Double(n - 1)
            return Clock.text(Int((m / 5).rounded()) * 5)
        }
    }
}

/// What a supplement asks for on a given day.
struct SuppPlan: Hashable {
    var scheduled = false
    var loading = false
    var dose: Double = 0
    var times: [String] = []
    /// Why it is not taken today, or the state of the course.
    var info = ""

    static func make(_ s: Supplement, on day: Day, isTraining: Bool) -> SuppPlan {
        var p = SuppPlan()
        p.dose = s.dose
        p.times = s.times
        guard s.active else { p.info = L("на паузе", "paused"); return p }
        let n = day - s.start
        if n < 0 { p.info = L("начнётся \(Names.short(s.start))", "starts \(Names.short(s.start))"); return p }
        var inCourse = n
        if s.courseWeeks > 0 {
            let on = s.courseWeeks * 7, off = s.breakWeeks * 7
            if off == 0 {
                if n >= on { p.info = L("курс закончился", "course finished"); return p }
                p.info = L("неделя \(n / 7 + 1) из \(s.courseWeeks)", "week \(n / 7 + 1) of \(s.courseWeeks)")
            } else {
                let inCycle = n % (on + off)
                if inCycle >= on {
                    let back = day + (on + off - inCycle)
                    p.info = L("перерыв до \(Names.short(back))", "break until \(Names.short(back))")
                    return p
                }
                p.info = L("неделя \(inCycle / 7 + 1) из \(s.courseWeeks)", "week \(inCycle / 7 + 1) of \(s.courseWeeks)")
                inCourse = inCycle
            }
        }
        switch s.days {
        case "training": p.scheduled = isTraining; if !isTraining { p.info = L("только в дни тренировок", "training days only") }
        case "rest": p.scheduled = !isTraining; if isTraining { p.info = L("только в дни отдыха", "rest days only") }
        case "custom":
            p.scheduled = s.mask >> day.weekday & 1 == 1
            if !p.scheduled { p.info = L("не в этот день недели", "not on this weekday") }
        default: p.scheduled = true
        }
        // Loading starts again with every course.
        if p.scheduled && s.loadDays > 0 && s.loadDose > 0 && s.loadTimes > 0 && inCourse < s.loadDays {
            p.loading = true
            p.dose = s.loadDose
            p.times = s.loadTimes == s.times.count ? s.times : Supplement.defaultTimes(s.loadTimes)
            p.info = L("загрузка: день \(inCourse + 1) из \(s.loadDays)", "loading: day \(inCourse + 1) of \(s.loadDays)")
        }
        return p
    }
}

/// Ready-made supplements with typical doses. The first ones are the same as on the computer.
struct SuppPreset: Identifiable {
    var item: Supplement
    var hint: String
    var id: String { item.name }

    private static func make(_ ru: String, _ en: String, _ icon: String, _ color: String, _ dose: Double, _ unit: String, _ times: [String],
                             days: String = "all", nutr: [Double] = [], _ hintRu: String, _ hintEn: String) -> SuppPreset {
        var s = Supplement()
        s.name = L(ru, en)
        s.icon = icon
        s.color = color
        s.dose = dose
        s.unit = unit
        s.times = times
        s.days = days
        for (i, v) in nutr.enumerated() { s.nutr[i] = v }
        return SuppPreset(item: s, hint: L(hintRu, hintEn))
    }

    static var all: [SuppPreset] {
        var creatine = make("Креатин", "Creatine", "jar", "#0A84FF", 5, "г", ["09:00"],
                            "3–5 г каждый день, в том числе в дни отдыха. Время не важно. Загрузка по желанию: 5–7 дней по 5 г 4 раза в день.",
                            "3–5 g every day, rest days too. Timing does not matter. Optional loading: 5 g four times a day for 5–7 days.")
        creatine.item.mode = "day"
        creatine.item.loadDose = 5
        creatine.item.loadTimes = 4
        var beta = make("Бета-аланин", "Beta-alanine", "capsule", "#BF5AF2", 1.6, "г", ["08:00", "14:00", "20:00"],
                        "4–6 г в день, эффект через 2–4 недели. Дели на приёмы по 1,6 г: меньше покалывание кожи, оно безвредно.",
                        "4–6 g a day, works after 2–4 weeks. Split into 1.6 g portions to reduce the harmless tingling.")
        beta.item.courseWeeks = 12
        beta.item.breakWeeks = 4
        return [creatine] + protein + [beta] + training + vitamins + other
    }

    private static var protein: [SuppPreset] {
        [
            make("Протеин", "Whey protein", "shaker", "#30D158", 1, "порц.", ["11:00"], nutr: [24, 120, 3, 2],
                 "Порция — примерно 30 г порошка и 24 г белка, засчитывается в питание. Поправь цифры по этикетке.",
                 "A serving is about 30 g of powder with 24 g of protein and counts in nutrition. Adjust it to your label."),
            make("Казеин", "Casein", "shaker", "#5E5CE6", 1, "порц.", ["22:30"], nutr: [24, 115, 3, 1],
                 "Медленный белок, часто пьют перед сном. Засчитывается в питание.", "Slow protein, often taken before bed. Counts in nutrition."),
            make("Гейнер", "Mass gainer", "shaker", "#D99A0B", 1, "порц.", ["16:00"], nutr: [20, 380, 70, 4],
                 "Состав сильно отличается у разных марок — поправь цифры по этикетке.", "Brands differ a lot, so adjust the numbers to your label."),
        ]
    }

    private static var training: [SuppPreset] {
        [
            make("Цитруллин малат", "Citrulline malate", "flask", "#FF375F", 6, "г", ["17:00"], days: "training",
                 "6–8 г за 40–60 минут до тренировки. Поставь время за час до своей.", "6–8 g 40–60 minutes before training. Set the time an hour before yours."),
            make("Кофеин", "Caffeine", "bolt", "#FF9F0A", 200, "мг", ["17:00"], days: "training",
                 "3–6 мг на кг веса за час до тренировки, не позже чем за 6 часов до сна. Учитывай кофе и энергетики.",
                 "3–6 mg per kg about an hour before training and at least 6 hours before sleep. Count coffee and energy drinks."),
            make("Предтрен", "Pre-workout", "bolt", "#FF453A", 1, "порц.", ["17:00"], days: "training",
                 "Почти всегда содержит кофеин — не сочетай с кофе и отдельным кофеином.", "Almost always has caffeine, so do not add coffee or caffeine pills."),
            make("EAA / BCAA", "EAA / BCAA", "leaf", "#34C759", 10, "г", ["18:00"], days: "training",
                 "Смысл есть, если в рационе мало белка; при норме белка эффект небольшой.", "Useful only when you eat little protein; otherwise the effect is small."),
            make("Электролиты", "Electrolytes", "drop", "#64D2FF", 1, "порц.", ["17:30"], days: "training",
                 "Во время долгой или жаркой тренировки.", "During long or hot sessions."),
            make("L-карнитин", "L-carnitine", "flask", "#FF6482", 2, "г", ["17:00"], days: "training",
                 "Эффект небольшой и заметен только через недели. Сам по себе жир не сжигает.", "A small effect that shows only after weeks. It does not burn fat by itself."),
        ]
    }

    private static var vitamins: [SuppPreset] {
        [
            make("Витамин D3", "Vitamin D3", "sun", "#E5A50A", 2000, "МЕ", ["09:00"],
                 "С едой, где есть жиры. Без назначения врача — не больше 4000 МЕ в день; лучше сдать анализ на 25(OH)D.",
                 "With food that has fat. No more than 4000 IU a day without a doctor; a 25(OH)D test is the best guide."),
            make("Омега-3", "Omega-3", "fish", "#32ADE6", 1, "капс.", ["09:00", "20:00"],
                 "С едой. Смотри на этикетке, сколько EPA + DHA в капсуле.", "With food. Check how much EPA + DHA a capsule has."),
            make("Магний", "Magnesium", "moon", "#5E5CE6", 200, "мг", ["22:00"],
                 "Часто пьют вечером. Из добавок — не больше 350 мг в день, иначе может расстроиться желудок.",
                 "Often taken in the evening. No more than 350 mg a day from supplements, or it may upset the stomach."),
            make("Цинк", "Zinc", "shield", "#30B0C7", 15, "мг", ["13:00"],
                 "Не больше 40 мг в день. Лучше не пить одновременно с магнием, кальцием и железом.", "No more than 40 mg a day. Best not taken together with magnesium, calcium or iron."),
            make("Мультивитамины", "Multivitamin", "pill", "#FF2D55", 1, "таб.", ["09:00"], "Утром во время еды.", "In the morning with food."),
            make("Витамин C", "Vitamin C", "citrus", "#FF9F0A", 500, "мг", ["09:00"],
                 "Не больше 2000 мг в день.", "No more than 2000 mg a day."),
            make("Витамины группы B", "Vitamin B complex", "bolt", "#FF6482", 1, "капс.", ["09:00"], "Утром с едой.", "In the morning with food."),
            make("Железо", "Iron", "drop", "#FF453A", 18, "мг", ["10:00"],
                 "Только по анализам и назначению врача: лишнее железо вредно.", "Only after a blood test and with a doctor: excess iron is harmful."),
            make("Кальций", "Calcium", "bone", "#8E8E93", 500, "мг", ["20:00"],
                 "Не больше 500 мг за приём, отдельно от железа и цинка.", "No more than 500 mg at a time, apart from iron and zinc."),
        ]
    }

    private static var other: [SuppPreset] {
        [
            make("Коллаген", "Collagen", "bone", "#C49A6C", 10, "г", ["17:00"],
                 "Часто принимают вместе с витамином C за 30–60 минут до тренировки.", "Often taken with vitamin C 30–60 minutes before training."),
            make("Псиллиум", "Psyllium", "leaf", "#C49A6C", 5, "г", ["13:00"], nutr: [0, 10, 0, 0, 4],
                 "Клетчатка. Запивай полным стаканом воды и держи 2 часа между ним и лекарствами.", "Fiber. Drink a full glass of water and keep 2 hours between it and any medicine."),
            make("Глицин", "Glycine", "moon", "#64D2FF", 3, "г", ["22:30"],
                 "3 г за час до сна.", "3 g an hour before bed."),
            make("L-теанин", "L-theanine", "leaf", "#66D4CF", 200, "мг", ["10:00"],
                 "Часто пьют вместе с кофеином, чтобы он действовал мягче.", "Often taken with caffeine to make it gentler."),
            make("Мелатонин", "Melatonin", "moon", "#BF5AF2", 1, "мг", ["22:30"],
                 "0,5–3 мг за час до сна, короткими курсами. Посоветуйся с врачом.", "0.5–3 mg an hour before bed, for short periods. Ask a doctor first."),
            make("Пробиотик", "Probiotic", "shield", "#66D4CF", 1, "капс.", ["08:00"], "Обычно натощак, см. инструкцию.", "Usually on an empty stomach, see the label."),
            make("Ашваганда", "Ashwagandha", "leaf", "#30D158", 600, "мг", ["21:00"],
                 "Курс до 8–12 недель. Не при беременности и болезнях щитовидной железы и печени.",
                 "Up to 8–12 weeks. Not during pregnancy or with thyroid or liver disease."),
        ]
    }
}
