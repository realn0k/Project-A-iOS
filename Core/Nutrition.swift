import Foundation

/// The seven tracked nutrition values, in the order used by `food.txt`.
enum Metric: Int, CaseIterable, Identifiable, Codable {
    case protein = 0, kcal, carbs, fat, fiber, sugar, water

    var id: Int { rawValue }

    /// Name used in the profile: `goal.<key>`, `track` and `remindNutrKeys`.
    var key: String {
        switch self {
        case .protein: return "protein"
        case .kcal: return "kcal"
        case .carbs: return "carbs"
        case .fat: return "fat"
        case .fiber: return "fiber"
        case .sugar: return "sugar"
        case .water: return "water"
        }
    }

    init?(key: String) {
        let k = key.trimmingCharacters(in: .whitespaces)
        guard let m = Metric.allCases.first(where: { $0.key == k }) else { return nil }
        self = m
    }

    /// Comma-separated keys, as the profile keeps them.
    static func list(_ text: String) -> [Metric] {
        var out: [Metric] = []
        for part in text.components(separatedBy: ",") { if let m = Metric(key: part), !out.contains(m) { out.append(m) } }
        return out
    }

    var title: String {
        switch self {
        case .protein: return L("Белок", "Protein")
        case .kcal: return L("Калории", "Calories")
        case .carbs: return L("Углеводы", "Carbs")
        case .fat: return L("Жиры", "Fat")
        case .fiber: return L("Клетчатка", "Fiber")
        case .sugar: return L("Сахар", "Sugar")
        case .water: return L("Вода", "Water")
        }
    }

    var unit: String {
        switch self {
        case .kcal: return L("ккал", "kcal")
        case .water: return L("мл", "ml")
        default: return L("г", "g")
        }
    }

    var icon: String {
        switch self {
        case .protein: return "fork.knife"
        case .kcal: return "flame.fill"
        case .carbs: return "leaf.fill"
        case .fat: return "drop.fill"
        case .fiber: return "circle.grid.cross.fill"
        case .sugar: return "cube.fill"
        case .water: return "waterbottle.fill"
        }
    }

    var color: String {
        switch self {
        case .protein: return "#30D158"
        case .kcal: return "#FF9F0A"
        case .carbs: return "#0A84FF"
        case .fat: return "#FFD60A"
        case .fiber: return "#C49A6C"
        case .sugar: return "#FF375F"
        case .water: return "#64D2FF"
        }
    }

    /// For sugar the goal is a ceiling, not something to reach.
    var isLimit: Bool { self == .sugar }

    var quick: [Double] {
        switch self {
        case .protein: return [10, 20, 30]
        case .kcal: return [100, 250, 500]
        case .carbs: return [20, 40, 60]
        case .fat: return [5, 10, 20]
        case .fiber: return [3, 5, 10]
        case .sugar: return [5, 10, 20]
        case .water: return [250, 330, 500]
        }
    }
}

struct FoodEntry: Hashable, Identifiable {
    var id: String = Ids.new()
    var time: String
    var name: String
    var values: [Double]

    func value(_ m: Metric) -> Double { values.indices.contains(m.rawValue) ? values[m.rawValue] : 0 }

    /// Calories of the protein, fat and carbs, for entries without their own number.
    var energy: Double { (value(.protein) * 4 + value(.carbs) * 4 + value(.fat) * 9).rounded() }

    static func parse(_ lines: [String]) -> [Day: [FoodEntry]] {
        var out: [Day: [FoodEntry]] = [:]
        for line in lines {
            let p = line.components(separatedBy: "\t")
            guard p.count >= 11, let day = Day(key: p[0]) else { continue }
            let values = (0..<7).map { max(0, Fmt.double(p[4 + $0]) ?? 0) }
            out[day, default: []].append(FoodEntry(id: p[1], time: p[2], name: p[3], values: values))
        }
        return out
    }

    static func lines(_ food: [Day: [FoodEntry]]) -> [String] {
        food.keys.sorted().flatMap { day in
            food[day]!.map { e in
                ([day.key, e.id, Lines.clean(e.time), Lines.clean(e.name)] + e.values.map(Fmt.file)).joined(separator: "\t")
            }
        }
    }
}

/// Daily norms. The formulas repeat version 1, so the numbers match the computer.
struct Norms {
    var profile: [String: String]
    var trainingDays: Int?

    func number(_ key: String) -> Double { profile[key].flatMap(Fmt.double) ?? 0 }
    func int(_ key: String, _ fallback: Int = 0) -> Int { Int(number(key).rounded()) == 0 ? fallback : Int(number(key).rounded()) }

    var weight: Double { number("weight") }
    var sex: String { profile["sex"] ?? "" }
    /// Training goal: mass, strength, fat or tone.
    var aim: String { profile["goal"] ?? "" }
    var autoMacros: Bool { profile["autoMacros"] != "0" }
    var customPerKg: Bool { profile["customPerKg"] == "1" }

    static func recommendPerKg(sex: String, age: Int, goal: String) -> Double {
        var v: Double
        switch goal {
        case "strength": v = 1.7
        case "fat": v = 2.0
        case "tone": v = 1.4
        default: v = 1.8
        }
        if sex == "f" { v -= 0.1 }
        if age > 0 && age < 18 { v = min(v, 1.6) }
        if age >= 50 { v += 0.1 }
        if age >= 65 { v += 0.1 }
        return min(2.2, max(1.2, (v * 10).rounded() / 10))
    }

    var perKg: Double {
        if customPerKg {
            let v = number("proteinPerKg")
            return v > 0 ? v : 1.8
        }
        return Norms.recommendPerKg(sex: sex, age: int("age"), goal: aim)
    }

    /// Mifflin–St Jeor.
    var bmr: Double {
        let w = weight, h = number("height"), a = number("age")
        guard w > 0, h > 0, a > 0 else { return 0 }
        let base = 10 * w + 6.25 * h - 5 * a
        switch sex {
        case "f": return base - 161
        case "m": return base + 5
        default: return base - 78
        }
    }

    var activityFactor: Double {
        let base: Double
        switch profile["activity"] ?? "" {
        case "high": base = 1.5
        case "mid": base = 1.35
        default: base = 1.2
        }
        let training = trainingDays.map { Double(max(1, $0)) * 0.06 } ?? 0.18
        return min(1.9, base + training)
    }

    /// cut, maintain or bulk; without a choice it follows the training goal.
    var diet: String {
        if let d = profile["dietGoal"], ["cut", "maintain", "bulk"].contains(d) { return d }
        switch aim {
        case "fat": return "cut"
        case "mass", "strength": return "bulk"
        default: return "maintain"
        }
    }

    var pace: Int { min(2, max(0, Int(profile["dietPace"] ?? "") ?? 1)) }

    var plannedKcal: Double {
        let total = bmr * activityFactor
        guard total > 0 else { return 0 }
        let shift: Double
        switch diet {
        case "cut": shift = -0.1 - 0.05 * Double(pace)
        case "bulk": shift = 0.05 + 0.05 * Double(pace)
        default: shift = 0
        }
        return (total * (1 + shift) / 10).rounded() * 10
    }

    /// The goal in force: the user's own number, or a calculated one. 0 means there is none.
    func goal(_ m: Metric) -> Double {
        if m != .protein {
            let own = number("goal." + m.key)
            if own > 0 { return own }
        }
        return auto(m)
    }

    /// Without automatic counting only protein has a norm, the rest are the user's own numbers.
    func auto(_ m: Metric) -> Double {
        guard autoMacros || m == .protein else { return 0 }
        switch m {
        case .protein:
            return weight > 0 ? (weight * perKg).rounded() : 0
        case .kcal:
            return plannedKcal
        case .water:
            return weight > 0 ? (weight * 33 / 50).rounded() * 50 : 0
        case .fat:
            let k = goal(.kcal)
            return k > 0 ? max(0.9 * weight, 0.22 * k / 9).rounded() : 0
        case .carbs:
            let k = goal(.kcal)
            guard k > 0 else { return 0 }
            return max(0, (k - 4 * goal(.protein) - 9 * goal(.fat)) / 4).rounded()
        case .fiber:
            let k = goal(.kcal)
            return k > 0 ? (k / 1000 * 14).rounded() : 0
        case .sugar:
            let k = goal(.kcal)
            return k > 0 ? (k * 0.1 / 4).rounded() : 0
        }
    }
}

/// A food with values per 100 g (or per piece when `piece` grams are set). New in version 2.
struct FoodItem: Hashable, Identifiable, Codable {
    var id: String = Ids.new()
    var name: String
    /// Values per 100 g in `Metric` order.
    var values: [Double]
    /// Usual serving in grams.
    var serving: Double = 100
    var servingName: String = ""
    var barcode: String?
    var favorite: Bool = false
    var used: Int = 0
    var custom: Bool = false
    /// English texts of the built-in foods, not saved.
    var english: String = ""
    var servingEnglish: String = ""

    var title: String { Lang.english && !english.isEmpty ? english : name }
    var servingTitle: String { Lang.english && !servingEnglish.isEmpty ? servingEnglish : servingName }
    /// Mostly a drink: counts as water too.
    var isDrink: Bool { values.count > 6 && values[6] >= 80 }

    enum CodingKeys: String, CodingKey {
        case id = "i", name = "n", values = "v", serving = "s", servingName = "u", barcode = "b", favorite = "f", used = "c", custom = "m"
    }

    init(id: String = Ids.new(), name: String, values: [Double], serving: Double = 100, servingName: String = "", custom: Bool = false) {
        self.id = id
        self.name = name
        self.values = values + Array(repeating: 0, count: max(0, 7 - values.count))
        self.serving = serving
        self.servingName = servingName
        self.custom = custom
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        let v = try c.decode([Double].self, forKey: .values).map { $0.within(0...1_000_000) }
        values = v + Array(repeating: 0, count: max(0, 7 - v.count))
        serving = (try c.decodeIfPresent(Double.self, forKey: .serving) ?? 100).within(0...1_000_000)
        servingName = try c.decodeIfPresent(String.self, forKey: .servingName) ?? ""
        barcode = try c.decodeIfPresent(String.self, forKey: .barcode)
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        used = (try c.decodeIfPresent(Int.self, forKey: .used) ?? 0).within(0...1_000_000)
        custom = try c.decodeIfPresent(Bool.self, forKey: .custom) ?? false
    }

    func portion(_ grams: Double) -> [Double] { values.map { ($0 * grams / 100 * 10).rounded() / 10 } }

    /// Built-in table: name, English name, seven values per 100 g, serving in grams and its names.
    static func parse(_ lines: [String]) -> [FoodItem] {
        lines.compactMap { line in
            let p = line.components(separatedBy: "|")
            guard p.count >= 12, !line.hasPrefix("#") else { return nil }
            var item = FoodItem(id: "b_" + p[0], name: p[0], values: (2...8).map { Fmt.double(p[$0]) ?? 0 }, serving: Fmt.double(p[9]) ?? 100, servingName: p[10])
            item.english = p[1]
            item.servingEnglish = p[11]
            return item
        }
    }
}