import Foundation
import SwiftUI

// MARK: - Что можно считать (как Nutrients на компьютере)

enum Nutr {
    static let count = 7
    static let protein = 0, kcal = 1, carbs = 2, fat = 3, fiber = 4, sugar = 5, water = 6

    static let keys = ["protein", "kcal", "carbs", "fat", "fiber", "sugar", "water"]
    static var titles: [String] { [tr("Белки", "Protein"), tr("Калории", "Calories"), tr("Углеводы", "Carbs"), tr("Жиры", "Fat"), tr("Клетчатка", "Fiber"), tr("Сахар", "Sugar"), tr("Вода", "Water")] }
    static var units: [String] { [tr("г", "g"), tr("ккал", "kcal"), tr("г", "g"), tr("г", "g"), tr("г", "g"), tr("г", "g"), tr("мл", "ml")] }
    static let colors: [UInt32] = [0x30D158, 0xFF9F0A, 0x0A84FF, 0xFFD60A, 0xC49A6C, 0xFF375F, 0x64D2FF]
    static let icons = ["fork.knife", "flame.fill", "leaf.fill", "drop.fill", "circle.grid.cross.fill", "cube.fill", "waterbottle.fill"]
    static let isLimit = [false, false, false, false, false, true, false]
    static let maxValue: [Double] = [1000, 10000, 1500, 1000, 500, 1000, 10000]
    static let quick: [[Double]] = [[10, 20, 30], [100, 250, 500], [20, 40, 60], [5, 10, 20], [3, 5, 10], [5, 10, 20], [250, 330, 500]]

    static func index(_ key: String) -> Int? { keys.firstIndex(of: key.trimmingCharacters(in: .whitespaces)) }

    static func color(_ n: Int) -> Color { Color(hex: colors[n]) }

    static func amount(_ n: Int, _ v: Double) -> String {
        let s = (n == kcal || n == water) ? Fmt.whole(v) : Fmt.show(v)
        return s + " " + units[n]
    }

    static func short(_ n: Int, _ v: Double) -> String {
        if n == kcal { return Fmt.whole(v) + tr(" ккал", " kcal") }
        if n == water { return Fmt.whole(v) + tr(" мл воды"," ml water") }
        return Fmt.show(v) + tr(" г "," g ") + [tr("белка", "protein"), "", tr("углеводов", "carbohydrates"), tr("жиров", "fat"), tr("клетчатки","fiber"), tr("сахара", "sugar"), ""][n]
    }
}

struct FoodEntry: Identifiable {
    var id: String
    var time: String
    var name: String
    var values: [Double] = Array(repeating: 0, count: Nutr.count)
}

// MARK: - Добавки (формат supplements.txt)

struct Supplement: Identifiable {
    var id = ""
    var name = ""
    var icon = "capsule"
    var color = "#0A84FF"
    var dose: Double = 1
    var unit = "г"
    var times: [String] = ["09:00"]
    var days = "all"           // all, training, rest, custom
    var weekMask = 127         // бит 0 — понедельник
    var start = Days.key(Days.today)
    var courseWeeks = 0        // 0 — постоянно
    var breakWeeks = 0
    var loadDays = 0
    var loadDose: Double = 0
    var loadTimes = 0
    var remind = true
    var active = true
    var note = ""
    var mode = "time"          // time — в определённое время, day — в любое время за день
    var remindAt = "20:00"
    var nutr: [Double] = Array(repeating: 0, count: Nutr.count)

    var hasNutrition: Bool { nutr.contains { $0 > 0 } }

    static let units = ["г", "мг", "мкг", "МЕ", "капс.", "таб.", "мл", "порц."]
    static let iconKeys = ["capsule", "pill", "jar", "shaker", "drop", "fish", "sun", "bolt", "leaf", "heart",
                           "moon", "shield", "bone", "citrus", "flask", "star", "dumbbell", "glass"]
    static let colorChoices = ["#0A84FF", "#5E5CE6", "#BF5AF2", "#FF2D55", "#FF453A", "#FF9F0A", "#FFD60A",
                               "#30D158", "#32ADE6", "#64D2FF", "#C49A6C", "#8E8E93"]

    static func symbol(_ key: String) -> String {
        switch key {
        case "capsule": return "capsule.fill"
        case "pill": return "pills.fill"
        case "jar": return "cylinder.fill"
        case "shaker": return "waterbottle.fill"
        case "drop": return "drop.fill"
        case "fish": return "fish.fill"
        case "sun": return "sun.max.fill"
        case "bolt": return "bolt.fill"
        case "leaf": return "leaf.fill"
        case "heart": return "heart.fill"
        case "moon": return "moon.fill"
        case "shield": return "shield.fill"
        case "bone": return "staroflife.fill"
        case "citrus": return "circle.circle.fill"
        case "flask": return "flask.fill"
        case "dumbbell": return "dumbbell.fill"
        case "glass": return "mug.fill"
        default: return "star.fill"
        }
    }

    var tint: Color { Color(hexString: color) }

    static func parse(_ line: String) -> Supplement? {
        var s = Supplement()
        s.times = []
        for part in line.components(separatedBy: "\t") {
            guard let eq = part.firstIndex(of: "="), eq != part.startIndex else { continue }
            let k = String(part[..<eq])
            let v = String(part[part.index(after: eq)...])
            switch k {
            case "id": s.id = v
            case "name": s.name = v
            case "icon": s.icon = v
            case "color": s.color = v
            case "dose": if let d = Double(v) { s.dose = d }
            case "unit": s.unit = v
            case "times":
                for t in v.components(separatedBy: ",") {
                    let n = DataStore.normalizeTime(t)
                    if !n.isEmpty { s.times.append(n) }
                }
            case "days": s.days = v
            case "mask": if let i = Int(v) { s.weekMask = i & 127 }
            case "start": if Days.date(v) != nil { s.start = v }
            case "course": if let i = Int(v) { s.courseWeeks = max(0, i) }
            case "break": if let i = Int(v) { s.breakWeeks = max(0, i) }
            case "loadDays": if let i = Int(v) { s.loadDays = max(0, i) }
            case "loadDose": if let d = Double(v) { s.loadDose = d }
            case "loadTimes": if let i = Int(v) { s.loadTimes = max(0, min(6, i)) }
            case "remind": s.remind = v != "0"
            case "active": s.active = v != "0"
            case "note": s.note = v
            case "mode": s.mode = v == "day" ? "day" : "time"
            case "remindAt":
                let ra = DataStore.normalizeTime(v)
                if !ra.isEmpty { s.remindAt = ra }
            case "nutr":
                let nv = v.components(separatedBy: ",")
                for n in 0..<min(Nutr.count, nv.count) {
                    if let d = Double(nv[n]), d > 0 { s.nutr[n] = d }
                }
            default: break
            }
        }
        if s.id.isEmpty || s.name.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        if s.times.isEmpty { s.times = ["09:00"] }
        if s.weekMask == 0 { s.weekMask = 127 }
        return s
    }

    var line: String {
        let parts = [
            "id=" + Fmt.part(id),
            "name=" + Fmt.part(name),
            "icon=" + Fmt.part(icon),
            "color=" + Fmt.part(color),
            "dose=" + Fmt.file(dose),
            "unit=" + Fmt.part(unit),
            "times=" + Fmt.part(times.joined(separator: ",")),
            "days=" + Fmt.part(days),
            "mask=" + String(weekMask),
            "start=" + start,
            "course=" + String(courseWeeks),
            "break=" + String(breakWeeks),
            "loadDays=" + String(loadDays),
            "loadDose=" + Fmt.file(loadDose),
            "loadTimes=" + String(loadTimes),
            "remind=" + (remind ? "1" : "0"),
            "active=" + (active ? "1" : "0"),
            "note=" + Fmt.part(note),
            "mode=" + Fmt.part(mode),
            "remindAt=" + Fmt.part(remindAt),
            "nutr=" + nutr.map { Fmt.file($0) }.joined(separator: ",")
        ]
        return parts.joined(separator: "\t")
    }

    // MARK: тексты

    static func doseText(_ dose: Double, _ unit: String) -> String { Fmt.show2(dose) + " " + localizedContent(unit) }

    static func timesPerDay(_ n: Int) -> String {
        if n <= 1 { return tr("1 раз в день", "Once daily") }
        return "\(n) " + Fmt.plural(n, tr("раз", "times"), tr("раза", "times"), tr("раз","times")) + tr(" в день", " per day")
    }

    var daysText: String {
        switch days {
        case "training": return tr("в дни тренировок", "on workout days")
        case "rest": return tr("в дни отдыха", "on rest days")
        case "custom":
            let names = (0..<7).filter { weekMask & (1 << $0) != 0 }.map { Days.short[$0] }
            return names.count == 7 ? tr("каждый день", "every day") : names.joined(separator: ", ")
        default: return tr("каждый день", "every day")
        }
    }

    var courseText: String {
        if courseWeeks <= 0 { return tr("постоянно", "ongoing") }
        let on = "\(courseWeeks) " + Fmt.plural(courseWeeks, tr("неделя", "week"), tr("недели", "weeks"), tr("недель", "weeks"))
        if breakWeeks <= 0 { return tr("курс ", "course ") + on }
        return tr("курс ", "course ") + on + tr(", перерыв \(breakWeeks) ",", break \(breakWeeks) ") + Fmt.plural(breakWeeks, tr("неделя", "week"), tr("недели", "weeks"), tr("недель", "weeks"))
    }
}

// что и когда принимать в конкретный день
struct SuppPlan {
    var scheduled = false
    var anyTime = false
    var loading = false
    var dose: Double = 0
    var times: [String] = []
    var info = ""
    var reason = ""

    var scheduleText: String {
        let n = times.count
        if !anyTime { return Supplement.timesPerDay(n) }
        if n <= 1 { return tr("раз в день, в любое время", "times a day, anytime") }
        return "\(n) " + Fmt.plural(n, tr("раз", "times"), tr("раза", "times"), "раз") + tr(" за день, в любое время", " per day, anytime")
    }
}

// нормы КБЖУ и как они посчитаны
struct MacroPlan {
    var ready = false
    var diet = "maintain"
    var bmr: Double = 0, factor: Double = 0, tdee: Double = 0, adjust: Double = 0
    var kcal: Double = 0, protein: Double = 0, fat: Double = 0, carbs: Double = 0
    var fiber: Double = 0, sugar: Double = 0, water: Double = 0
}

// MARK: - Каталог добавок с типичными дозами (как SuppCatalog)

enum SuppCatalog {
    private static func make(_ name: String, _ icon: String, _ color: String, _ dose: Double, _ unit: String,
                             _ times: String, _ days: String, _ note: String) -> Supplement {
        var s = Supplement()
        s.name = name
        s.icon = icon
        s.color = color
        s.dose = dose
        s.unit = unit
        s.days = days
        s.note = note
        s.times = times.components(separatedBy: ",")
        return s
    }

    static var all: [Supplement] {
        var list: [Supplement] = []
        var creatine = make(tr("Креатин", "Creatine"), "jar", "#0A84FF", 5, "г", "09:00", "all",
                            tr("Моногидрат: 3–5 г в день. Время приёма не важно — главное каждый день, в том числе в дни отдыха. Загрузка по желанию: 5–7 дней по 5 г 4 раза в день — мышцы насытятся быстрее.", "The time of reception is not important, but it is important every day, including rest days. The load is as good as possible: 5-7 days, 5 g, 4 times a day, the muscles will be more satisfied."))
        creatine.loadDose = 5
        creatine.loadTimes = 4
        creatine.mode = "day"
        list.append(creatine)

        var beta = make(tr("Бета-аланин", "Beta-alanine"), "capsule", "#BF5AF2", 1.6, "г", "08:00,14:00,20:00", "all",
                        tr("Обычно 4–6 г в день, эффект — после 2–4 недель приёма. Дели на приёмы по 1,6 г: так меньше покалывание кожи (оно безвредно).", "Usually 4–6 g daily, with effects after 2–4 weeks. Divide into 1.6 g doses to reduce tingling."))
        beta.courseWeeks = 12
        beta.breakWeeks = 4
        list.append(beta)

        list.append(make(tr("Цитруллин малат", "Citrulline malate"), "flask", "#FF375F", 6, "г", "17:00", "training",
                         tr("6–8 г за 40–60 минут до тренировки (или 3–4 г чистого L-цитруллина). Поставь время за час до своей тренировки.", "6–8 g 40–60 minutes before training (or 3–4 g of pure L-citrulline). Set the reminder an hour before your workout.")))
        list.append(make(tr("Кофеин", "Caffeine"), "bolt", "#FF9F0A", 200, "мг", "17:00", "training",
                         tr("3–6 мг на 1 кг веса примерно за час до тренировки. Не позже чем за 6 часов до сна; учитывай кофе и энергетики.", "3–6 mg per kg about an hour before exercise. Avoid within 6 hours of bedtime. Count coffee and energy drinks.")))
        list.append(make(tr("Предтрен", "Pre-workout"), "bolt", "#FF453A", 1, "порц.", "17:00", "training",
                         tr("Почти всегда содержит кофеин — не сочетай с кофе и отдельным кофеином.", "Usually contains caffeine. Avoid combining with coffee or additional caffeine.")))

        var whey = make(tr("Протеин", "Protein"), "shaker", "#30D158", 1, "порц.", "11:00", "all",
                        tr("1 порция ≈ 30 г порошка ≈ 24 г белка — засчитывается во вкладке «Питание». Поправь цифры по этикетке своей банки.", "One serving ≈ 30 g powder ≈ 24 g protein. Counted in Nutrition. Adjust to match the product label."))
        whey.nutr[Nutr.protein] = 24
        whey.nutr[Nutr.kcal] = 120
        whey.nutr[Nutr.carbs] = 3
        whey.nutr[Nutr.fat] = 2
        list.append(whey)

        var casein = make(tr("Казеин", "Casein"), "shaker", "#5E5CE6", 1, "порц.", "22:30", "all",
                          tr("Медленный белок, часто пьют перед сном. Засчитывается во вкладке «Питание».", "Slow-digesting protein often taken before bed. Counted in Nutrition."))
        casein.nutr[Nutr.protein] = 24
        casein.nutr[Nutr.kcal] = 115
        casein.nutr[Nutr.carbs] = 3
        casein.nutr[Nutr.fat] = 1
        list.append(casein)

        var gainer = make(tr("Гейнер", "Mass gainer"), "shaker", "#D99A0B", 1, "порц.", "16:00", "all",
                          tr("Состав сильно отличается у разных марок — поправь цифры по этикетке.", "Contents vary by brand. Adjust the values to match the label."))
        gainer.nutr[Nutr.protein] = 20
        gainer.nutr[Nutr.kcal] = 380
        gainer.nutr[Nutr.carbs] = 70
        gainer.nutr[Nutr.fat] = 4
        list.append(gainer)

        list.append(make(tr("Витамин D3", "Vitamin D3"), "sun", "#E5A50A", 2000, "МЕ", "09:00", "all",
                         tr("С едой, где есть жиры. Без назначения врача — не больше 4000 МЕ в день; лучше сдать анализ на 25(OH)D.", "Take with a meal containing fat. Avoid exceeding 4,000 IU per day without medical advice. Consider a 25(OH)D test.")))
        list.append(make(tr("Омега-3", "Omega-3"), "fish", "#32ADE6", 1, "капс.", "09:00,20:00", "all",
                         tr("С едой. Смотри на этикетке, сколько EPA + DHA в одной капсуле.", "Take with food. Check the label for EPA + DHA per capsule.")))
        list.append(make(tr("Магний", "Magnesium"), "moon", "#5E5CE6", 200, "мг", "22:00", "all",
                         tr("Часто пьют вечером. Из добавок — не больше 350 мг в день, иначе может расстроиться желудок.", "Often taken in the evening. Over 350 mg daily from supplements can upset the stomach.")))
        list.append(make(tr("Цинк", "Zinc"), "shield", "#30B0C7", 15, "мг", "13:00", "all",
                         tr("Не больше 40 мг в день. Лучше не пить одновременно с магнием и кальцием.", "No more than 40 mg daily. Take separately from magnesium and calcium.")))
        list.append(make(tr("Мультивитамины", "Multivitamins"), "pill", "#FF2D55", 1, "таб.", "09:00", "all", tr("Утром во время еды.", "With breakfast.")))
        list.append(make(tr("Витамин C", "Vitamin C"), "citrus", "#FF9F0A", 500, "мг", "09:00", "all", ""))
        list.append(make(tr("Коллаген", "Collagen"), "bone", "#C49A6C", 10, "г", "17:00", "all",
                         tr("Часто принимают вместе с витамином C за 30–60 минут до тренировки.", "Often taken with vitamin C 30–60 minutes before exercise.")))
        list.append(make(tr("Электролиты", "Electrolytes"), "drop", "#64D2FF", 1, "порц.", "17:30", "training",
                         tr("Во время долгой или жаркой тренировки.", "During long workouts or exercise in hot weather.")))
        list.append(make("EAA / BCAA", "leaf", "#34C759", 10, "г", "18:00", "training",
                         tr("Смысл есть, если в рационе мало белка; при норме белка эффект небольшой.", "May help if dietary protein is low. Little benefit when protein intake is adequate.")))
        return list
    }
}

// MARK: - Хранилище: питание и добавки

extension DataStore {

    func parseNutrition() {
        var fd: [String: [FoodEntry]] = [:]
        for line in files["food.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count < 4 + Nutr.count || Days.date(p[0]) == nil { continue }
            var e = FoodEntry(id: p[1], time: p[2], name: p[3])
            for i in 0..<Nutr.count {
                if let v = Double(p[4 + i]), v > 0 { e.values[i] = v }
            }
            fd[p[0], default: []].append(e)
        }
        food = fd

        supplements = (files["supplements.txt"] ?? []).compactMap { Supplement.parse($0) }

        var taken: [String: Set<String>] = [:]
        for line in files["supp_log.txt"] ?? [] {
            let p = line.components(separatedBy: "\t")
            if p.count < 3 || Days.date(p[0]) == nil || Int(p[2]) == nil { continue }
            taken[p[0], default: []].insert(p[1] + "#" + p[2])
        }
        suppTaken = taken
    }

    // MARK: что считать и нормы

    var track: [Bool] {
        guard let v = profile["track"] else { return (0..<Nutr.count).map { $0 <= Nutr.fat } }
        var t = Array(repeating: false, count: Nutr.count)
        for part in v.components(separatedBy: ",") {
            if let n = Nutr.index(part) { t[n] = true }
        }
        return t
    }

    var trackedList: [Int] { (0..<Nutr.count).filter { track[$0] } }

    func setTrack(_ n: Int, _ on: Bool) {
        var t = track
        t[n] = on
        let keys = (0..<Nutr.count).filter { t[$0] }.map { Nutr.keys[$0] }
        setProfile([("track", keys.joined(separator: ","))])
    }

    func goalCustom(_ n: Int) -> Double { pDouble("goal." + Nutr.keys[n]) }

    func setGoalCustom(_ n: Int, _ v: Double) {
        setProfile([("goal." + Nutr.keys[n], Fmt.file(max(0, v)))])
    }

    var autoMacros: Bool { pBool("autoMacros", true) }
    var dietGoal: String { pString("dietGoal", "auto") }
    var dietPace: Int { max(0, min(2, pInt("dietPace", 1))) }
    var activity: String { pString("activity", "low") }

    var weeklyTarget: Int { max(1, activeProgram?.daysPerWeek ?? 3) }

    var bmr: Double {
        guard bodyWeight > 0, height > 0, age > 0 else { return 0 }
        let sexTerm: Double = sex == "f" ? -161 : (sex == "m" ? 5 : -78)
        return 10 * bodyWeight + 6.25 * height - 5 * Double(age) + sexTerm
    }

    func activityFactor(_ activity: String) -> Double {
        let b = activity == "high" ? 1.5 : (activity == "mid" ? 1.35 : 1.2)
        return min(1.9, b + 0.06 * Double(max(0, weeklyTarget)))
    }

    func effectiveDiet(_ diet: String) -> String {
        if diet == "cut" || diet == "maintain" || diet == "bulk" { return diet }
        switch goal {
        case "fat": return "cut"
        case "mass", "strength": return "bulk"
        default: return "maintain"
        }
    }

    static func dietAdjust(_ diet: String, _ pace: Int) -> Double {
        let p = Double(max(0, min(2, pace)))
        if diet == "cut" { return -0.10 - 0.05 * p }
        if diet == "bulk" { return 0.05 + 0.05 * p }
        return 0
    }

    private func fatFor(_ kcal: Double) -> Double {
        let byKg = bodyWeight > 0 ? bodyWeight * 0.9 : 0
        return max(byKg, kcal * 0.22 / 9).rounded()
    }

    func macros(diet: String, pace: Int, activity: String) -> MacroPlan {
        var m = MacroPlan()
        m.diet = effectiveDiet(diet)
        m.bmr = bmr
        m.factor = activityFactor(activity)
        m.tdee = m.bmr * m.factor
        m.adjust = DataStore.dietAdjust(m.diet, pace)
        if m.bmr <= 0 { return m }
        m.kcal = (m.tdee * (1 + m.adjust) / 10).rounded() * 10
        m.protein = proteinGoal
        m.fat = fatFor(m.kcal)
        m.carbs = max(0, ((m.kcal - 4 * m.protein - 9 * m.fat) / 4).rounded())
        m.fiber = (m.kcal / 1000 * 14).rounded()
        m.sugar = (m.kcal * 0.10 / 4).rounded()
        m.water = bodyWeight > 0 ? (bodyWeight * 33 / 50).rounded() * 50 : 0
        m.ready = true
        return m
    }

    var currentMacros: MacroPlan { macros(diet: dietGoal, pace: dietPace, activity: activity) }

    func autoGoal(_ n: Int) -> Double {
        if n == Nutr.protein { return proteinGoal }
        if !autoMacros { return 0 }
        if n == Nutr.water { return bodyWeight > 0 ? (bodyWeight * 33 / 50).rounded() * 50 : 0 }
        if n == Nutr.kcal { return currentMacros.kcal }
        let kcal = goalOf(Nutr.kcal)
        if kcal <= 0 { return 0 }
        switch n {
        case Nutr.fat: return fatFor(kcal)
        case Nutr.carbs:
            let rest = kcal - 4 * goalOf(Nutr.protein) - 9 * goalOf(Nutr.fat)
            return max(0, (rest / 4).rounded())
        case Nutr.fiber: return (kcal / 1000 * 14).rounded()
        case Nutr.sugar: return (kcal * 0.10 / 4).rounded()
        default: return 0
        }
    }

    func goalOf(_ n: Int) -> Double {
        if n == Nutr.protein { return proteinGoal }
        let c = goalCustom(n)
        return c > 0 ? c : autoGoal(n)
    }

    // MARK: еда

    func foodOf(_ d: Date) -> [FoodEntry] { food[Days.key(d)] ?? [] }

    func addFood(_ d: Date, name: String, values: [Double]) {
        var e = FoodEntry(id: Fmt.newId(), time: d == Days.today ? Days.timeString(Date()) : "—", name: name.trimmingCharacters(in: .whitespaces))
        for i in 0..<min(Nutr.count, values.count) { e.values[i] = max(0, values[i]) }
        food[Days.key(d), default: []].append(e)
        saveFood()
    }

    func removeFood(_ d: Date, _ id: String) {
        food[Days.key(d)]?.removeAll { $0.id == id }
        saveFood()
    }

    func clearFood(_ d: Date) {
        food[Days.key(d)] = nil
        saveFood()
    }

    func saveFood() {
        var lines: [String] = []
        for k in food.keys.sorted() {
            for e in food[k] ?? [] {
                var parts = [k, e.id, Fmt.clean(e.time), Fmt.clean(e.name)]
                parts.append(contentsOf: e.values.map { Fmt.file($0) })
                lines.append(parts.joined(separator: "\t"))
            }
        }
        write("food.txt", lines)
    }

    func foodTotal(_ d: Date, _ n: Int) -> Double { foodOf(d).reduce(0) { $0 + $1.values[n] } }

    // то, что пришло из спортпита (протеин, гейнер…)
    func suppNutrition(_ d: Date, _ n: Int) -> Double {
        var t: Double = 0
        for s in supplements where s.nutr[n] > 0 {
            t += Double(takenCount(d, s.id)) * s.nutr[n]
        }
        return t
    }

    func total(_ d: Date, _ n: Int) -> Double { foodTotal(d, n) + suppNutrition(d, n) }

    // MARK: добавки

    func saveSupplements() {
        write("supplements.txt", supplements.map { $0.line })
    }

    func upsertSupplement(_ s: Supplement) {
        var item = s
        if item.id.isEmpty { item.id = "s_" + Fmt.newId() }
        if let i = supplements.firstIndex(where: { $0.id == item.id }) {
            supplements[i] = item
        } else {
            supplements.append(item)
        }
        saveSupplements()
    }

    func removeSupplement(_ id: String) {
        supplements.removeAll { $0.id == id }
        saveSupplements()
    }

    func isTrainingDay(_ d: Date) -> Bool { !planDay(Days.dow(d)).isRest }

    // что принимать в этот день: курс, перерыв, загрузка, дни недели
    func planFor(_ s: Supplement, _ date: Date) -> SuppPlan {
        var p = SuppPlan()
        p.anyTime = s.mode == "day"
        let d = Days.cal.startOfDay(for: date)
        if !s.active {
            p.reason = tr("на паузе", "paused")
            return p
        }
        let start = Days.date(s.start) ?? d
        if d < start {
            p.reason = tr("начнётся ", "starts ") + Days.dateShort(start)
            return p
        }
        let days = Days.between(start, d)
        var dayInCourse = days
        if s.courseWeeks > 0 {
            let on = s.courseWeeks * 7
            if s.breakWeeks > 0 {
                let cycle = on + s.breakWeeks * 7
                let inCycle = days % cycle
                if inCycle >= on {
                    p.reason = tr("перерыв до ", "break until ") + Days.dateShort(Days.add(d, cycle - inCycle))
                    return p
                }
                dayInCourse = inCycle
            } else if days >= on {
                p.reason = tr("курс закончился", "course completed")
                return p
            }
            p.info = tr("неделя \(dayInCourse / 7 + 1) из \(s.courseWeeks)","week \(dayInCourse / 7 + 1) of \(s.courseWeeks)")
        }
        if s.days == "training" && !isTrainingDay(d) {
            p.reason = tr("только в дни тренировок", "workout days only")
            return p
        }
        if s.days == "rest" && isTrainingDay(d) {
            p.reason = tr("только в дни отдыха", "rest days only")
            return p
        }
        if s.days == "custom" && (s.weekMask & (1 << Days.dow(d))) == 0 {
            p.reason = tr("не в этот день недели", "not scheduled for this weekday")
            return p
        }
        p.scheduled = true
        if s.loadDays > 0 && s.loadDose > 0 && s.loadTimes > 0 && dayInCourse < s.loadDays {
            p.loading = true
            p.dose = s.loadDose
            p.times = s.loadTimes == s.times.count ? s.times : DataStore.defaultTimes(s.loadTimes)
            p.info = tr("загрузка: день \(dayInCourse + 1) из \(s.loadDays)","loading: day \(dayInCourse + 1) of \(s.loadDays)")
        } else {
            p.dose = s.dose
            p.times = s.times
        }
        return p
    }

    func isTaken(_ d: Date, _ suppId: String, _ index: Int) -> Bool {
        suppTaken[Days.key(d)]?.contains(suppId + "#" + String(index)) ?? false
    }

    func setTaken(_ d: Date, _ suppId: String, _ index: Int, _ on: Bool) {
        let k = Days.key(d)
        var set = suppTaken[k] ?? []
        let item = suppId + "#" + String(index)
        if on { set.insert(item) } else { set.remove(item) }
        suppTaken[k] = set.isEmpty ? nil : set
        saveSuppLog()
    }

    func takenCount(_ d: Date, _ suppId: String) -> Int {
        let prefix = suppId + "#"
        return (suppTaken[Days.key(d)] ?? []).filter { $0.hasPrefix(prefix) }.count
    }

    func saveSuppLog() {
        var lines: [String] = []
        for k in suppTaken.keys.sorted() {
            for item in (suppTaken[k] ?? []).sorted() {
                guard let hash = item.lastIndex(of: "#"), hash != item.startIndex else { continue }
                lines.append(k + "\t" + String(item[..<hash]) + "\t" + String(item[item.index(after: hash)...]))
            }
        }
        write("supp_log.txt", lines)
    }

    func suppDayCounts(_ d: Date) -> (total: Int, done: Int) {
        var total = 0, done = 0
        for s in supplements {
            let plan = planFor(s, d)
            if !plan.scheduled { continue }
            for i in 0..<plan.times.count {
                total += 1
                if isTaken(d, s.id, i) { done += 1 }
            }
        }
        return (total, done)
    }
}
