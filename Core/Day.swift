import Foundation

/// A calendar day without time. Stored as days since 1970-01-01, so arithmetic never
/// touches time zones or daylight saving. In files a day is always `yyyy-MM-dd`.
struct Day: Hashable, Comparable, Codable, Identifiable {
    var ordinal: Int

    var id: Int { ordinal }

    init(ordinal: Int) { self.ordinal = ordinal }

    init(year: Int, month: Int, day: Int) {
        ordinal = Day.ordinal(year, month, day)
    }

    init(_ date: Date) { ordinal = Day.local(date).day }

    /// Day and second of the day in the current time zone. Lists ask for it many times, and a
    /// calendar takes far longer to answer.
    static func local(_ date: Date) -> (day: Int, second: Int) {
        let t = Int(date.timeIntervalSince1970.rounded(.down)) + TimeZone.current.secondsFromGMT(for: date)
        let day = t >= 0 ? t / 86400 : (t - 86399) / 86400
        return (day, t - day * 86400)
    }

    /// Parses `yyyy-MM-dd`. Anything else, including impossible dates, gives nil.
    init?(key: String) {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), d >= 1, d <= Day.daysIn(month: m, year: y) else { return nil }
        ordinal = Day.ordinal(y, m, d)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let text = try c.decode(String.self)
        guard let day = Day(key: text) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad day \(text)")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(key)
    }

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        // Made once, so it has to follow the phone into another time zone.
        c.timeZone = .autoupdatingCurrent
        return c
    }()

    static var today: Day { Day(Date()) }

    var parts: (year: Int, month: Int, day: Int) { Day.civil(ordinal) }
    var year: Int { parts.year }
    var month: Int { parts.month }
    var dayOfMonth: Int { parts.day }

    /// 0 is Monday, 6 is Sunday.
    var weekday: Int { ((ordinal % 7) + 10) % 7 }

    var key: String {
        let p = parts
        return String(format: "%04d-%02d-%02d", p.year, p.month, p.day)
    }

    var weekStart: Day { self - weekday }
    var monthStart: Day { let p = parts; return Day(year: p.year, month: p.month, day: 1) }
    var daysInMonth: Int { let p = parts; return Day.daysIn(month: p.month, year: p.year) }

    /// Midnight of this day in the current time zone.
    var date: Date { at(minutes: 0) }

    /// The moment `minutes` after midnight. Minutes may go past the day or before it.
    func at(minutes: Int) -> Date {
        let extra = Int((Double(minutes) / 1440).rounded(.down))
        let inside = minutes - extra * 1440
        let p = (self + extra).parts
        var c = DateComponents()
        c.year = p.year; c.month = p.month; c.day = p.day
        c.hour = inside / 60; c.minute = inside % 60
        return Day.calendar.date(from: c) ?? Date(timeIntervalSince1970: Double(ordinal) * 86400)
    }

    func addingMonths(_ n: Int) -> Day {
        let p = parts
        let index = p.year * 12 + (p.month - 1) + n
        let y = Int((Double(index) / 12).rounded(.down))
        let m = index - y * 12 + 1
        return Day(year: y, month: m, day: min(p.day, Day.daysIn(month: m, year: y)))
    }

    static func < (a: Day, b: Day) -> Bool { a.ordinal < b.ordinal }
    static func + (a: Day, n: Int) -> Day { Day(ordinal: a.ordinal + n) }
    static func - (a: Day, n: Int) -> Day { Day(ordinal: a.ordinal - n) }
    static func - (a: Day, b: Day) -> Int { a.ordinal - b.ordinal }

    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: return isLeap(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    // Howard Hinnant's civil calendar algorithms.
    private static func ordinal(_ year: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    private static func civil(_ n: Int) -> (year: Int, month: Int, day: Int) {
        let z = n + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }
}

/// Time of day as minutes since midnight, written as `HH:mm`.
enum Clock {
    /// "18:30", and also "18.30", "18-30" and "18", which the computer accepts too.
    static func parse(_ text: String) -> Int? {
        let p = text.trimmingCharacters(in: .whitespaces).split(omittingEmptySubsequences: false) { ":.-".contains($0) }
        guard (1...2).contains(p.count), p[0].count <= 2, let h = Int(p[0]), let m = p.count == 2 ? Int(p[1]) : 0, (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    static func text(_ minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    static func minutes(of date: Date) -> Int { Day.local(date).second / 60 }

    /// True when `minute` falls into the window, which may cross midnight.
    static func inside(_ minute: Int, from: Int, to: Int) -> Bool {
        if from == to { return false }
        return from < to ? (minute >= from && minute < to) : (minute >= from || minute < to)
    }
}
