import Foundation

struct Supplement: Hashable, Identifiable {
    var id: String = Ids.new()
    var name: String = ""
    /// One of the shared names below or `sf:<symbol>` / an emoji.
    var icon: String = "capsule"
    var color: String = "#0A84FF"
    var dose: Double = 1
    var unit: String = "капс"
    var times: [String] = ["09:00"]
    /// daily, training, rest or week
    var days: String = "daily"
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
    /// time: at each time; day: any time of the day.
    var mode: String = "time"
    var remindAt: String = "20:00"
    /// What one intake adds to nutrition, in `Metric` order.
    var nutr: [Double] = Array(repeating: 0, count: 7)

    var anyTime: Bool { mode == "day" }
    var hasNutrition: Bool { nutr.contains { $0 > 0 } }

    static let units = ["г", "мг", "мкг", "МЕ", "мл", "капс", "табл", "порц", "мерн. л.", "кап"]

    static func unitTitle(_ u: String) -> String {
        guard Lang.english else { return u }
        switch u {
        case "г": return "g"
        case "мг": return "mg"
        case "мкг": return "mcg"
        case "МЕ": return "IU"
        case "мл": return "ml"
        case "капс": return "caps"
        case "табл": return "tabs"
        case "порц": return "servings"
        case "мерн. л.": return "scoops"
        case "кап": return "drops"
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
        if let v = map["days"], ["daily", "training", "rest", "week"].contains(v) { s.days = v }
        if let v = map["mask"].flatMap({ Int($0) }) { s.mask = v & 127 }
        if let v = map["start"].flatMap(Day.init(key:)) { s.start = v }
        s.courseWeeks = max(0, map["course"].flatMap { Int($0) } ?? 0)
        s.breakWeeks = max(0, map["break"].flatMap { Int($0) } ?? 0)
        s.loadDays = max(0, map["loadDays"].flatMap { Int($0) } ?? 0)
        s.loadDose = max(0, map["loadDose"].flatMap(Fmt.double) ?? 0)
        s.loadTimes = min(6, max(0, map["loadTimes"].flatMap { Int($0) } ?? 0))
        s.remind = map["remind"] != "0"
        s.active = map["active"] != "0"
        s.note = map["note"] ?? ""
        s.mode = map["mode"] == "day" ? "day" : "time"
        if let v = map["remindAt"].flatMap(Clock.parse) { s.remindAt = Clock.text(v) }
        if let v = map["nutr"]?.components(separatedBy: ","), v.count == 7 { s.nutr = v.map { max(0, Fmt.double($0) ?? 0) } }
        return s
    }

    var line: String {
        let pairs: [(String, String)] = [
            ("id", id), ("name", Lines.clean(name)), ("icon", icon), ("color", color), ("dose", Fmt.file(dose)), ("unit", Lines.clean(unit)),
            ("times", times.joined(separator: ",")), ("days", days), ("mask", "\(mask)"), ("start", start.key), ("course", "\(courseWeeks)"),
            ("break", "\(breakWeeks)"), ("loadDays", "\(loadDays)"), ("loadDose", Fmt.file(loadDose)), ("loadTimes", "\(loadTimes)"),
            ("remind", remind ? "1" : "0"), ("active", active ? "1" : "0"), ("note", Lines.clean(note)), ("mode", mode), ("remindAt", remindAt),
            ("nutr", nutr.map(Fmt.file).joined(separator: ",")),
        ]
        return pairs.map { "\($0.0)=\($0.1)" }.joined(separator: "\t")
    }

    /// Even spread of intakes between 8:00 and 20:00.
    static func defaultTimes(_ n: Int) -> [String] {
        n <= 1 ? ["09:00"] : (0..<n).map { Clock.text(8 * 60 + 12 * 60 * $0 / (n - 1) / 5 * 5) }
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
        p.times = s.anyTime ? [s.times.first ?? "09:00"] : s.times
        guard s.active else { p.info = L("на паузе", "paused"); return p }
        let n = day - s.start
        if n < 0 { p.info = L("начнётся \(Names.short(s.start))", "starts \(Names.short(s.start))"); return p }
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
            }
        }
        if s.loadDays > 0 && n < s.loadDays {
            p.loading = true
            p.scheduled = true
            p.dose = s.loadDose > 0 ? s.loadDose : s.dose
            if s.loadTimes > 0 && !s.anyTime { p.times = s.loadTimes == s.times.count ? s.times : Supplement.defaultTimes(s.loadTimes) }
            p.info = L("загрузка: день \(n + 1) из \(s.loadDays)", "loading: day \(n + 1) of \(s.loadDays)")
            return p
        }
        switch s.days {
        case "training": p.scheduled = isTraining; if !isTraining { p.info = L("только в дни тренировок", "training days only") }
        case "rest": p.scheduled = !isTraining; if isTraining { p.info = L("только в дни отдыха", "rest days only") }
        case "week":
            p.scheduled = s.mask >> day.weekday & 1 == 1
            if !p.scheduled { p.info = L("не в этот день недели", "not on this weekday") }
        default: p.scheduled = true
        }
        return p
    }
}

/// Ready-made supplements with typical doses.
struct SuppPreset: Identifiable {
    var item: Supplement
    var hint: String
    var id: String { item.name }

    static var all: [SuppPreset] {
        func make(_ ru: String, _ en: String, _ icon: String, _ color: String, _ dose: Double, _ unit: String, _ times: [String],
                  days: String = "daily", mode: String = "time", nutr: [Double]? = nil, _ hintRu: String, _ hintEn: String) -> SuppPreset {
            var s = Supplement()
            s.name = L(ru, en)
            s.icon = icon
            s.color = color
            s.dose = dose
            s.unit = unit
            s.times = times
            s.days = days
            s.mode = mode
            if let nutr { s.nutr = nutr }
            return SuppPreset(item: s, hint: L(hintRu, hintEn))
        }
        return [
            make("Креатин", "Creatine", "jar", "#0A84FF", 5, "г", ["09:00"], mode: "day",
                 "3–5 г каждый день, в том числе в дни отдыха. Время не важно. Загрузка по желанию: 5–7 дней по 5 г 4 раза в день.",
                 "3–5 g every day, rest days too. Timing does not matter. Optional loading: 5 g four times a day for 5–7 days."),
            make("Протеин", "Whey protein", "shaker", "#BF5AF2", 30, "г", ["16:00"], nutr: [24, 120, 3, 2, 0, 2, 0],
                 "Порция 30 г даёт около 24 г белка и засчитывается в питание. Поправь цифры по этикетке.",
                 "A 30 g scoop has about 24 g of protein and counts in nutrition. Adjust it to your label."),
            make("Казеин", "Casein", "shaker", "#5E5CE6", 30, "г", ["22:00"], nutr: [24, 110, 3, 1, 0, 1, 0],
                 "Медленный белок, часто пьют перед сном. Засчитывается в питание.", "Slow protein, often taken before bed. Counts in nutrition."),
            make("Гейнер", "Mass gainer", "shaker", "#FF9F0A", 100, "г", ["17:00"], days: "training", nutr: [20, 380, 70, 3, 2, 15, 0],
                 "Состав сильно отличается у разных марок — поправь цифры по этикетке.", "Brands differ a lot, so adjust the numbers to your label."),
            make("Омега-3", "Omega-3", "fish", "#64D2FF", 2, "капс", ["13:00"],
                 "С едой. Смотри на этикетке, сколько EPA + DHA в капсуле.", "With food. Check how much EPA + DHA a capsule has."),
            make("Витамин D3", "Vitamin D3", "sun", "#FFD60A", 2000, "МЕ", ["09:00"],
                 "С едой, где есть жиры. Без назначения врача — не больше 4000 МЕ в день; лучше сдать анализ на 25(OH)D.",
                 "With food that has fat. No more than 4000 IU a day without a doctor; a 25(OH)D test is the best guide."),
            make("Магний", "Magnesium", "moon", "#BF5AF2", 300, "мг", ["21:00"],
                 "Часто пьют вечером. Из добавок — не больше 350 мг в день, иначе может расстроиться желудок.",
                 "Often taken in the evening. No more than 350 mg a day from supplements, or it may upset the stomach."),
            make("Цинк", "Zinc", "shield", "#8E8E93", 15, "мг", ["14:00"],
                 "Не больше 40 мг в день. Лучше не пить одновременно с кальцием и железом.", "No more than 40 mg a day. Best not taken together with calcium or iron."),
            make("Мультивитамины", "Multivitamin", "pill", "#30D158", 1, "табл", ["09:00"], "Утром во время еды.", "In the morning with food."),
            make("Витамин C", "Vitamin C", "citrus", "#FF9F0A", 500, "мг", ["09:00"],
                 "Не больше 2000 мг в день.", "No more than 2000 mg a day."),
            make("Витамины группы B", "Vitamin B complex", "bolt", "#FF6482", 1, "капс", ["09:00"], "Утром с едой.", "In the morning with food."),
            make("Железо", "Iron", "drop", "#FF453A", 18, "мг", ["10:00"],
                 "Только по анализам и назначению врача: лишнее железо вредно.", "Only after a blood test and with a doctor: excess iron is harmful."),
            make("Кальций", "Calcium", "bone", "#C49A6C", 500, "мг", ["20:00"],
                 "Не больше 500 мг за приём, отдельно от железа и цинка.", "No more than 500 mg at a time, apart from iron and zinc."),
            make("Кофеин", "Caffeine", "bolt", "#C49A6C", 200, "мг", ["17:00"], days: "training",
                 "3–6 мг на кг веса за час до тренировки, не позже чем за 6 часов до сна. Учитывай кофе и энергетики.",
                 "3–6 mg per kg about an hour before training and at least 6 hours before sleep. Count coffee and energy drinks."),
            make("Предтрен", "Pre-workout", "flask", "#FF375F", 1, "порц", ["17:30"], days: "training",
                 "Почти всегда содержит кофеин — не сочетай с кофе и отдельным кофеином.", "Almost always has caffeine, so do not add coffee or caffeine pills."),
            make("Бета-аланин", "Beta-alanine", "flask", "#FF2D55", 1.6, "г", ["09:00", "14:00", "20:00"],
                 "4–6 г в день, эффект через 2–4 недели. Дели на приёмы по 1,6 г: меньше покалывание кожи.",
                 "4–6 g a day, works after 2–4 weeks. Split into 1.6 g portions to reduce tingling."),
            make("Цитруллин малат", "Citrulline malate", "flask", "#32ADE6", 6, "г", ["17:00"], days: "training",
                 "6–8 г за 40–60 минут до тренировки.", "6–8 g 40–60 minutes before training."),
            make("BCAA", "BCAA", "glass", "#30D158", 5, "г", ["18:00"], days: "training",
                 "Смысл есть, если в рационе мало белка; при норме белка эффект небольшой.", "Useful only when you eat little protein; otherwise the effect is small."),
            make("Электролиты", "Electrolytes", "glass", "#64D2FF", 1, "порц", ["18:00"], days: "training",
                 "Во время долгой или жаркой тренировки.", "During long or hot sessions."),
            make("Коллаген", "Collagen", "bone", "#FF6482", 10, "г", ["09:00"],
                 "Часто принимают вместе с витамином C.", "Often taken together with vitamin C."),
            make("Мелатонин", "Melatonin", "moon", "#5E5CE6", 1, "мг", ["22:30"],
                 "0,5–3 мг за час до сна, короткими курсами. Посоветуйся с врачом.", "0.5–3 mg an hour before bed, for short periods. Ask a doctor first."),
            make("Пробиотик", "Probiotic", "shield", "#66D4CF", 1, "капс", ["08:00"], "Обычно натощак, см. инструкцию.", "Usually on an empty stomach, see the label."),
            make("Ашваганда", "Ashwagandha", "leaf", "#30D158", 600, "мг", ["21:00"],
                 "Курс до 8–12 недель. Не при беременности и болезнях щитовидной железы и печени.",
                 "Up to 8–12 weeks. Not during pregnancy or with thyroid or liver disease."),
        ]
    }
}
