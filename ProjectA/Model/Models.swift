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
        return tr("\(n) " + Fmt.plural(n, tr("тренировка", "workout"), tr("тренировки", "workouts"), tr("тренировок", "workouts")) + tr(" в неделю", " per week"),"\(n) workouts per week")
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
        case "mass": return tr("Масса", "Muscle gain")
        case "strength": return tr("Сила", "Strength")
        case "fat": return tr("Похудение", "Weight loss")
        case "tone": return tr("Форма", "Fitness")
        default: return "—"
        }
    }

    static func goalPhrase(_ g: String) -> String {
        switch g {
        case "mass": return tr("набор мышечной массы", "building muscle")
        case "strength": return tr("рост силы", "strength gains")
        case "fat": return tr("похудение", "weight loss")
        case "tone": return tr("форма и здоровье", "Form and health")
        default: return tr("тренировки", "workouts")
        }
    }

    static func level(_ l: String) -> String {
        switch l {
        case "beginner": return tr("Новичок", "Beginner")
        case "intermediate": return tr("Средний", "Intermediate")
        case "advanced": return tr("Опытный", "Advanced")
        default: return "—"
        }
    }

    static func place(_ p: String) -> String { p == "home" ? tr("Дома", "Home") : tr("Зал", "Gym") }

    static func sex(_ s: String) -> String {
        switch s {
        case "m": return tr("Мужской", "Male")
        case "f": return tr("Женский", "Female")
        default: return "—"
        }
    }

    static func kind(_ k: String) -> String {
        switch k {
        case "base": return tr("Базовое", "Compound")
        case "iso": return tr("Изолирующее", "Isolation")
        case "core": return tr("На кор", "Core")
        case "cardio": return tr("Кардио", "Cardio")
        default: return ""
        }
    }

    static func kindHint(_ k: String) -> String {
        switch k {
        case "base": return tr("Многосуставное: работает сразу несколько мышц, можно брать большие веса","Compound exercise involving several muscles, suitable for heavier weights")
        case "iso": return tr("Односуставное: нагружает одну мышцу — для формы и «добивки»","Single-joint exercise targeting one muscle")
        case "core": return tr("Пресс и мышцы-стабилизаторы корпуса","Abs and core stabilizers")
        case "cardio": return tr("Выносливость, сердце и расход калорий","Cardiovascular fitness, endurance and energy expenditure")
        default: return ""
        }
    }

    static func exLevel(_ level: Int) -> String {
        level >= 3 ? tr("Для опытных", "Advanced") : (level == 2 ? tr("Средний уровень", "Average") : tr("Подходит новичку", "Beginner-friendly"))
    }

    static func repsAdvice(_ kind: String) -> String {
        switch kind {
        case "cardio": return tr("20–40 минут в ровном темпе или 10–20 минут интервалами", "20 - 40 minutes at a steady pace or 10 - 20 minutes in intervals")
        case "core": return tr("12–20 повторений или 30–60 секунд в статике, 2–4 подхода","12–20 reps or a 30–60 second hold, 2–4 sets")
        case "iso": return tr("Масса: 8–15 повторений · Рельеф и выносливость: 15–20 · 2–4 подхода","Size: 8–15 reps · Endurance: 15–20 · 2–4 sets")
        default: return tr("Сила: 3–6 повторений · Масса: 6–12 · Выносливость: 12–20 · 3–5 подходов","Strength: 3–6 reps · Size: 6–12 · Endurance: 12–20 · 3–5 sets")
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

    static var short: [String] { [tr("Пн", "Mon"), tr("Вт", "Tue"), tr("Ср", "Wed"), tr("Чт", "Thu"), tr("Пт", "Fri"), tr("Сб", "Sat"), tr("Вс", "Sun")] }
    static var full: [String] { [tr("Понедельник", "Monday"), tr("Вторник", "Tuesday"), tr("Среда", "Wednesday"), tr("Четверг", "Thursday"), tr("Пятница", "Friday"), tr("Суббота", "Saturday"), tr("Воскресенье", "Sunday")] }
    static var monthsGen: [String] { [tr("января", "January"), tr("февраля", "February"), tr("марта", "March"), tr("апреля", "April"), tr("мая", "May"), tr("июня", "June"),
                            tr("июля", "July"), tr("августа", "August"), tr("сентября", "September"), tr("октября", "October"), tr("ноября", "November"), tr("декабря", "December")] }
    static var months: [String] { [tr("Январь", "January"), tr("Февраль", "February"), tr("Март", "March"), tr("Апрель", "April"), tr("Май", "May"), tr("Июнь", "June"),
                         tr("Июль", "July"), tr("Август", "August"), tr("Сентябрь", "September"), tr("Октябрь", "October"), tr("Ноябрь", "November"), tr("Декабрь", "December")] }

    // «Пн, Ср, Пт»
    static func list(_ days: [Int]) -> String {
        let d = days.filter { $0 >= 0 && $0 < 7 }.sorted()
        if d.isEmpty { return tr("дни не выбраны", "No days selected") }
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
        if d == t { return tr("Сегодня", "Today") }
        if d == add(t, -1) { return tr("Вчера", "Yesterday") }
        if d == add(t, 1) { return tr("Завтра", "Tomorrow") }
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
        return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: d)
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

    static var label: String { tr("\(version) (сборка \(build))","\(version) (build \(build))") }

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
