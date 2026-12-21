import Foundation

// Профиль и общие настройки — те же ключи profile.txt, что у компьютера
extension DataStore {

    func pString(_ key: String, _ def: String = "") -> String { profile[key] ?? def }

    func pBool(_ key: String, _ def: Bool) -> Bool {
        guard let v = profile[key] else { return def }
        return v != "0"
    }

    func pDouble(_ key: String) -> Double { Double(profile[key] ?? "") ?? 0 }

    func pInt(_ key: String, _ def: Int = 0) -> Int { Int(profile[key] ?? "") ?? def }

    // MARK: человек

    var sex: String { pString("sex") }
    var age: Int { pInt("age") }
    var bodyWeight: Double { pDouble("weight") }
    var height: Double { pDouble("height") }
    var goal: String { pString("goal") }
    var level: String { pString("level") }
    var customPerKg: Bool { pString("customPerKg") == "1" }
    var proteinPerKg: Double {
        let v = pDouble("proteinPerKg")
        return v > 0 ? v : 1.8
    }

    var effectivePerKg: Double {
        customPerKg ? proteinPerKg : DataStore.recommendPerKg(sex: sex, age: age, goal: goal)
    }

    var proteinGoal: Double { bodyWeight > 0 ? (bodyWeight * effectivePerKg).rounded() : 0 }

    var bmi: Double {
        guard bodyWeight > 0, height > 0 else { return 0 }
        let m = height / 100
        return bodyWeight / (m * m)
    }

    var bmiText: String {
        let b = bmi
        if b <= 0 { return tr("Введи вес и рост — посчитаю индекс массы тела.", "Enter your weight and height to calculate BMI.") }
        let label: String
        switch b {
        case ..<18.5: label = tr("ниже нормы", "Underweight")
        case ..<25: label = tr("норма", "target")
        case ..<30: label = tr("выше нормы", "Overweight")
        default: label = tr("ожирение", "Obesity")
        }
        return tr("ИМТ ", "BMI ") + Fmt.show(b) + " — " + label
    }

    // Сколько белка на 1 кг веса — ориентир по цели, полу и возрасту (как Generator.RecommendPerKg)
    nonisolated static func recommendPerKg(sex: String, age: Int, goal: String) -> Double {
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
        v = max(1.2, min(2.2, v))
        return (v * 10).rounded() / 10
    }

    // MARK: вес тела

    // меняет вес в профиле и пишет точку в журнал веса (как LogWeight на компьютере)
    func setBodyWeight(_ w: Double, date: Date = Days.today) {
        guard w > 0 else { return }
        let key = Days.key(date)
        weightLog.removeAll { $0.date == key }
        weightLog.append(WeightPoint(date: key, value: w))
        weightLog.sort { $0.date < $1.date }
        saveWeightLog()
        if weightLog.last?.date == key {
            setProfile([("weight", Fmt.file(w))])
        }
    }

    func deleteWeight(_ date: String) {
        weightLog.removeAll { $0.date == date }
        saveWeightLog()
    }

    // MARK: оформление

    var themeAccent: String { pString("themeAccent", "blue") }
    var themeBg: String { pString("themeBg", "dark") }

    // MARK: напоминания (общие с компьютером)

    var remindOn: Bool { pBool("remind", true) }
    var remindWorkout: Bool { pBool("remindWorkout", true) }
    var workoutTime: String {
        let t = DataStore.normalizeTime(pString("workoutTime", "17:00"))
        return t.isEmpty ? "17:00" : t
    }
    var remindNutr: Bool { pBool("remindNutr", true) }
    var remindNutrTimes: [String] { DataStore.parseTimes(pString("remindNutrTimes", "20:00")) }
    var remindNutrKeys: [Int] {
        pString("remindNutrKeys", "protein").components(separatedBy: ",").compactMap { Nutr.index($0) }
    }

    nonisolated static func normalizeTime(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ".", with: ":")
            .replacingOccurrences(of: "-", with: ":")
        if t.isEmpty { return "" }
        var h = 0, m = 0
        if let colon = t.firstIndex(of: ":") {
            guard let a = Int(t[..<colon]), let b = Int(t[t.index(after: colon)...]) else { return "" }
            h = a
            m = b
        } else {
            guard let a = Int(t) else { return "" }
            h = a
        }
        if h < 0 || h > 23 || m < 0 || m > 59 { return "" }
        return String(format: "%02d:%02d", h, m)
    }

    nonisolated static func parseTimes(_ s: String) -> [String] {
        var list: [String] = []
        for part in s.components(separatedBy: CharacterSet(charactersIn: ",; ")) {
            let t = normalizeTime(part)
            if !t.isEmpty && !list.contains(t) { list.append(t) }
        }
        return list.sorted()
    }

    nonisolated static func defaultTimes(_ n: Int) -> [String] {
        if n <= 1 { return ["09:00"] }
        var list: [String] = []
        for i in 0..<n {
            let h = 8 + 12.0 * Double(i) / Double(n - 1)
            var hh = Int(h)
            var mm = Int(((h - Double(hh)) * 12).rounded()) * 5
            if mm >= 60 {
                hh += 1
                mm = 0
            }
            list.append(String(format: "%02d:%02d", hh, mm))
        }
        return list
    }
}
