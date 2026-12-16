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
}

struct PlanExercise: Hashable {
    var id: String
    var sets: Int
    var reps: String
    var note: String
}

struct PlanDay {
    var index: Int
    var short: String = "Отдых"
    var focus: String = "Отдых"
    var muscles: [String] = []
    var notes: [String] = []
    var exercises: [PlanExercise] = []

    var isRest: Bool { exercises.isEmpty }
}

struct TrainingProgram {
    var id: String
    var name: String
    var description: String
    var days: [PlanDay]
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

    static func parse(_ s: String) -> Double? {
        Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let a = n % 10, b = n % 100
        if a == 1 && b != 11 { return one }
        if a >= 2 && a <= 4 && (b < 12 || b > 14) { return few }
        return many
    }

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }
}

// MARK: - Версия приложения

enum AppInfo {
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1"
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
