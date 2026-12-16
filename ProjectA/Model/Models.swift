import Foundation

// MARK: - Данные (тот же формат, что у Windows-версии)

struct LibraryExercise {
    var id: String
    var name: String
    var group: String
    var primary: [String]
    var secondary: [String]
    var bodyweight: Bool
    var kind: String
    var equip: String
    var pattern: String
    var level: Int
    var purpose: String
    var tips: [String] = []
    var icon: String = ""          // своё упражнение: "sym:ключ:#цвет" или "img:base64"

    var isCustom: Bool { id.hasPrefix("my_") }
}

struct PlanExercise: Hashable {
    var id: String
    var sets: Int
    var reps: String
    var note: String
}

struct PlanDay: Hashable, Identifiable {
    var index: Int
    var short: String = "Отдых"
    var focus: String = "Отдых"
    var muscles: [String] = []
    var notes: [String] = []
    var exercises: [PlanExercise] = []

    var id: Int { index }
    var isRest: Bool { exercises.isEmpty }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }
}

struct TrainingProgram: Identifiable, Hashable {
    var id: String
    var name: String
    var description: String
    var goal: String = ""       // mass, strength, fat, tone
    var level: String = ""      // beginner, intermediate, advanced
    var place: String = "gym"   // gym, home
    var recommended = false
    var days: [PlanDay]

    var daysPerWeek: Int { days.filter { !$0.isRest }.count }
    var exerciseCount: Int { days.reduce(0) { $0 + $1.exercises.count } }
    var setsPerWeek: Int { days.reduce(0) { $0 + $1.totalSets } }

    var subtitle: String {
        if !description.trimmingCharacters(in: .whitespaces).isEmpty { return description }
        let n = daysPerWeek
        return "\(n) " + Fmt.plural(n, "тренировка", "тренировки", "тренировок") + " в неделю"
    }

    static func empty(id: String, name: String) -> TrainingProgram {
        TrainingProgram(id: id, name: name, description: "", days: (0..<7).map { PlanDay(index: $0) })
    }
}

struct StrengthRecord: Identifiable {
    var id: String
    var exId: String
    var date: String      // yyyy-MM-dd
    var isMax: Bool
    var weight: Double
    var reps: Int
    var seq: Int
}

struct WeightPoint: Identifiable {
    var date: String
    var value: Double
    var id: String { date }
}

struct WorkoutLog {
    var day: Int = -1                 // −1 — по плану, 0…6 — день программы, −2 — отдых
    var done: [String: Int] = [:]     // упражнение → подходов
    var extra: [String] = []
    var removed: [String] = []

    var isEmpty: Bool { day == -1 && done.isEmpty && extra.isEmpty && removed.isEmpty }
}

struct ProgressTarget {
    var has = false
    var weightUp = false
    var weight: Double = 0
    var reps = 0
    var text = ""
    var hint = ""
}

// MARK: - Названия, как на компьютере

enum Names {
    static let goalKeys = ["mass", "strength", "fat", "tone"]
    static let levelKeys = ["beginner", "intermediate", "advanced"]
    static let placeKeys = ["gym", "home"]

    static func goal(_ g: String) -> String {
        switch g {
        case "mass": return "Масса"
        case "strength": return "Сила"
        case "fat": return "Похудение"
        case "tone": return "Форма"
        default: return "—"
        }
    }

    static func goalPhrase(_ g: String) -> String {
        switch g {
        case "mass": return "набор мышечной массы"
        case "strength": return "рост силы"
        case "fat": return "похудение"
        case "tone": return "форма и здоровье"
        default: return "тренировки"
        }
    }

    static func level(_ l: String) -> String {
        switch l {
        case "beginner": return "Новичок"
        case "intermediate": return "Средний"
        case "advanced": return "Опытный"
        default: return "—"
        }
    }

    static func place(_ p: String) -> String { p == "home" ? "Дома" : "Зал" }

    static func sex(_ s: String) -> String {
        switch s {
        case "m": return "Мужской"
        case "f": return "Женский"
        default: return "—"
        }
    }

    static func kind(_ k: String) -> String {
        switch k {
        case "base": return "Базовое"
        case "iso": return "Изолирующее"
        case "core": return "На кор"
        case "cardio": return "Кардио"
        default: return ""
        }
    }

    static func kindHint(_ k: String) -> String {
        switch k {
        case "base": return "Многосуставное: работает сразу несколько мышц, можно брать большие веса"
        case "iso": return "Односуставное: нагружает одну мышцу — для формы и «добивки»"
        case "core": return "Пресс и мышцы-стабилизаторы корпуса"
        case "cardio": return "Выносливость, сердце и расход калорий"
        default: return ""
        }
    }

    static func exLevel(_ level: Int) -> String {
        level >= 3 ? "Для опытных" : (level == 2 ? "Средний уровень" : "Подходит новичку")
    }

    static func repsAdvice(_ kind: String) -> String {
        switch kind {
        case "cardio": return "20–40 минут в ровном темпе или 10–20 минут интервалами"
        case "core": return "12–20 повторений или 30–60 секунд в статике, 2–4 подхода"
        case "iso": return "Масса: 8–15 повторений · Рельеф и выносливость: 15–20 · 2–4 подхода"
        default: return "Сила: 3–6 повторений · Масса: 6–12 · Выносливость: 12–20 · 3–5 подходов"
        }
    }
}

// MARK: - Даты (понедельник — 0, как на компьютере)

enum Days {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.locale = Locale(identifier: "ru_RU")
        c.timeZone = TimeZone.current
        return c
    }()

    static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let short = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
    static let full = ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
    static let monthsGen = ["января", "февраля", "марта", "апреля", "мая", "июня",
                            "июля", "августа", "сентября", "октября", "ноября", "декабря"]
    static let months = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
                         "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]

    // «Пн, Ср, Пт»
    static func list(_ days: [Int]) -> String {
        let d = days.filter { $0 >= 0 && $0 < 7 }.sorted()
        if d.isEmpty { return "дни не выбраны" }
        return d.map { short[$0] }.joined(separator: ", ")
    }

    static func key(_ d: Date) -> String { keyFormatter.string(from: d) }
    static func date(_ key: String) -> Date? { keyFormatter.date(from: key) }
    static var today: Date { cal.startOfDay(for: Date()) }

    static func dow(_ d: Date) -> Int {
        (cal.component(.weekday, from: d) + 5) % 7
    }

    static func add(_ d: Date, _ days: Int) -> Date {
        cal.date(byAdding: .day, value: days, to: d) ?? d
    }

    static func weekStart(_ d: Date) -> Date {
        add(cal.startOfDay(for: d), -dow(d))
    }

    static func dateShort(_ d: Date) -> String {
        "\(cal.component(.day, from: d)) \(monthsGen[cal.component(.month, from: d) - 1])"
    }

    static func between(_ a: Date, _ b: Date) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    static func title(_ d: Date) -> String {
        let t = Days.today
        if d == t { return "Сегодня" }
        if d == add(t, -1) { return "Вчера" }
        if d == add(t, 1) { return "Завтра" }
        return full[dow(d)] + ", " + dateShort(d)
    }

    // «ЧЧ:ММ» → минуты от начала дня
    static func minutes(_ time: String) -> Int? {
        let p = time.split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]), h >= 0, h < 24, m >= 0, m < 60 else { return nil }
        return h * 60 + m
    }

    static func at(_ d: Date, _ time: String) -> Date? {
        guard let m = minutes(time) else { return nil }
        return cal.date(byAdding: .minute, value: m, to: cal.startOfDay(for: d))
    }

    static func timeString(_ d: Date) -> String {
        let c = cal.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func timeDate(_ time: String) -> Date {
        at(today, time) ?? today
    }
}

// MARK: - Числа и слова

enum Fmt {
    // в файл: «62.5», «60» — как на компьютере
    static func file(_ v: Double) -> String {
        var s = String(format: "%.3f", v)
        while s.contains(".") && (s.hasSuffix("0") || s.hasSuffix(".")) { s.removeLast() }
        return s
    }

    // на экран: «62,5»
    static func show(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        var s = String(format: "%.1f", r)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    // на экран с точностью до 0,01: «1,25»
    static func show2(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        var s = String(format: "%.2f", r)
        while s.contains(".") && (s.hasSuffix("0") || s.hasSuffix(".")) { s.removeLast() }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    static func whole(_ v: Double) -> String {
        let n = Int(v.rounded())
        if abs(n) < 10000 { return String(n) }
        let s = String(abs(n))
        var out = ""
        for (i, ch) in s.reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out.append("\u{00A0}") }
            out.append(ch)
        }
        return (n < 0 ? "−" : "") + String(out.reversed())
    }

    static func parse(_ s: String) -> Double? {
        Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let a = abs(n) % 10, b = abs(n) % 100
        if a == 1 && b != 11 { return one }
        if a >= 2 && a <= 4 && (b < 12 || b > 14) { return few }
        return many
    }

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    // часть списка через «|» или «,»
    static func part(_ s: String) -> String {
        clean(s).replacingOccurrences(of: "|", with: "/")
    }

    static func newId() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
    }

    static func cap(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + s.dropFirst()
    }
}

// MARK: - Версия приложения

enum AppInfo {
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.2"
    }

    static var build: Int {
        Int((Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1") ?? 1
    }

    static var label: String { "\(version) (сборка \(build))" }

    // новее ли версия v/b, чем текущая
    static func isNewer(_ v: String, _ b: Int, than cv: String, _ cb: Int) -> Bool {
        let a = v.split(separator: ".").map { Int($0) ?? 0 }
        let c = cv.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, c.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < c.count ? c[i] : 0
            if x != y { return x > y }
        }
        return b > cb
    }
}
