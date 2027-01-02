import Foundation

/// The interface language. Russian is the default, English is the switch in settings.
enum Lang {
    static var english = false
}

/// Picks the text for the current language.
@inline(__always)
func L(_ ru: String, _ en: String) -> String { Lang.english ? en : ru }

/// "1 задача", "2 задачи", "5 задач".
func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let a = Int(n.magnitude % 100), b = a % 10
    if a > 10 && a < 20 { return many }
    if b == 1 { return one }
    return (2...4).contains(b) ? few : many
}

/// Count together with the right noun form in both languages.
func countText(_ n: Int, _ one: String, _ few: String, _ many: String, _ enOne: String, _ enMany: String) -> String {
    Lang.english ? "\(n) \(n == 1 ? enOne : enMany)" : "\(n) \(plural(n, one, few, many))"
}

enum Fmt {
    /// Nothing in the app is that big, and `Int` stops the app on larger numbers.
    private static let top = 1e12

    /// Number for data files: a dot, up to three digits after it, no trailing zeros.
    static func file(_ v: Double) -> String {
        guard v.isFinite else { return "0" }
        let scaled = (min(top, max(-top, v)) * 1000).rounded()
        if scaled == 0 { return "0" }
        let whole = Int(abs(scaled)) / 1000, frac = Int(abs(scaled)) % 1000
        var text = "\(whole)"
        if frac > 0 {
            var tail = String(format: "%03d", frac)
            while tail.hasSuffix("0") { tail.removeLast() }
            text += "." + tail
        }
        return scaled < 0 ? "-" + text : text
    }

    /// Number for the screen: rounded, a comma in Russian.
    static func num(_ v: Double, _ digits: Int = 1) -> String {
        guard v.isFinite else { return "0" }
        let p = pow(10.0, Double(digits))
        let text = file((v * p).rounded() / p)
        return Lang.english ? text : text.replacingOccurrences(of: ".", with: ",")
    }

    /// Whole number with thin groups: 12 500.
    static func whole(_ v: Double) -> String {
        guard v.isFinite else { return "0" }
        let n = Int(min(top, max(-top, v)).rounded())
        var digits = String(abs(n)), out = ""
        while digits.count > 3 {
            out = "\u{202F}" + digits.suffix(3) + out
            digits = String(digits.dropLast(3))
        }
        return (n < 0 ? "-" : "") + digits + out
    }

    static func signed(_ v: Double, _ digits: Int = 1) -> String {
        (v > 0 ? "+" : "") + num(v, digits)
    }

    static func double(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
        guard !t.isEmpty, let v = Double(t), abs(v) <= top else { return nil }
        return v
    }

    /// 75 → "1:15", 3700 → "1:01:40".
    static func timer(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// 90 → "1 ч 30 мин".
    static func duration(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return L("\(m) мин", "\(m) min") }
        if m == 0 { return L("\(h) ч", "\(h) h") }
        return L("\(h) ч \(m) мин", "\(h) h \(m) min")
    }
}

enum Names {
    static var months: [String] {
        Lang.english
            ? ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
            : ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]
    }
    static let monthsOf = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"]
    static var monthsShort: [String] {
        Lang.english
            ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            : ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    }
    static var weekdays: [String] {
        Lang.english
            ? ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
            : ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
    }
    static var weekdaysShort: [String] {
        Lang.english ? ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"] : ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
    }

    /// "5 января" / "Jan 5", with the year when it is not the current one.
    static func dayMonth(_ d: Day, today: Day = .today) -> String {
        let p = d.parts
        let base = Lang.english ? "\(monthsShort[p.month - 1]) \(p.day)" : "\(p.day) \(monthsOf[p.month - 1])"
        return p.year == today.year ? base : "\(base) \(p.year)"
    }

    static func short(_ d: Day) -> String {
        let p = d.parts
        return Lang.english ? "\(monthsShort[p.month - 1]) \(p.day)" : "\(p.day) \(monthsShort[p.month - 1])"
    }

    /// "Сегодня", "Завтра", "Вчера" or the date.
    static func relative(_ d: Day, today: Day = .today) -> String {
        switch d - today {
        case 0: return L("Сегодня", "Today")
        case 1: return L("Завтра", "Tomorrow")
        case 2: return L("Послезавтра", "In 2 days")
        case -1: return L("Вчера", "Yesterday")
        case -2: return L("Позавчера", "2 days ago")
        default: return dayMonth(d, today: today)
        }
    }

    static func monthYear(_ d: Day) -> String {
        let p = d.parts
        return "\(months[p.month - 1]) \(p.year)"
    }

    /// Weekday mask as text: "каждый день", "по будням", "Пн, Ср, Пт".
    static func mask(_ mask: Int) -> String {
        switch mask & 127 {
        case 127: return L("каждый день", "every day")
        case 31: return L("по будням", "weekdays")
        case 96: return L("по выходным", "weekends")
        case 0: return L("дни не выбраны", "no days")
        default: return (0..<7).filter { mask >> $0 & 1 == 1 }.map { weekdaysShort[$0] }.joined(separator: ", ")
        }
    }
}

extension Comparable {
    /// Keeps a number from a file inside sensible limits. Counting on with a huge one stops the app,
    /// and then it stops at every start.
    func within(_ limits: ClosedRange<Self>) -> Self { min(max(self, limits.lowerBound), limits.upperBound) }
}

/// Helpers for the tab-separated files.
enum Lines {
    /// Splits file text into lines, dropping a BOM and Windows line ends.
    static func split(_ text: String) -> [String] {
        var t = text
        if t.unicodeScalars.first == "\u{FEFF}" { t = String(String.UnicodeScalarView(t.unicodeScalars.dropFirst())) }
        t = t.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return t.components(separatedBy: "\n").filter { !$0.isEmpty }
    }

    static func join(_ lines: [String]) -> String {
        lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
    }

    /// Makes a value safe for a tab-separated line.
    static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    static func parts(_ text: String) -> [String] {
        text.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func join(parts: [String]) -> String {
        parts.map { clean($0).replacingOccurrences(of: "|", with: "/") }.filter { !$0.isEmpty }.joined(separator: "|")
    }
}

enum Ids {
    /// 12 lowercase hex characters, like ids made by the Windows program.
    static func new() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
    }
}

enum Json {
    static func encode<T: Encodable>(_ value: T) -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? e.encode(value) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ text: String) -> T? {
        // Foundation stops the whole app on a control character inside a name, instead of an error.
        // What the app writes itself never has one.
        if text.utf8.contains(where: { $0 < 0x20 }) { return nil }
        return try? JSONDecoder().decode(type, from: Data(text.utf8))
    }
}
