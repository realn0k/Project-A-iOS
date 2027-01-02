import Foundation

/// How a task repeats.
struct RepeatRule: Hashable, Codable {
    enum Kind: String, Codable, CaseIterable {
        case once, week, days, month, year, quota
    }

    var kind: Kind
    /// Interval for week, days and month. For quota: times per week.
    var n: Int
    /// Weekdays for `week`, bit 0 is Monday.
    var mask: Int

    init(_ kind: Kind, n: Int = 1, mask: Int = 127) {
        self.kind = kind
        self.n = max(1, n)
        self.mask = mask & 127
    }

    enum CodingKeys: String, CodingKey { case kind, n, mask }

    static let once = RepeatRule(.once)
    static let daily = RepeatRule(.week)

    var repeats: Bool { kind != .once }

    /// Whether the rule falls on `day`, counting intervals from `anchor`.
    func falls(on day: Day, anchor: Day) -> Bool {
        // A file made elsewhere may hold a zero, and dividing by it stops the app.
        let n = max(1, self.n)
        guard day >= anchor || kind == .week && n == 1 || kind == .quota else { return false }
        switch kind {
        case .once:
            return day == anchor
        case .week:
            guard mask >> day.weekday & 1 == 1 else { return false }
            return n == 1 || ((day.weekStart - anchor.weekStart) / 7) % n == 0
        case .days:
            return (day - anchor) % n == 0
        case .month:
            let a = anchor.parts, d = day.parts
            let months = (d.year - a.year) * 12 + d.month - a.month
            return months % n == 0 && d.day == min(a.day, day.daysInMonth)
        case .year:
            let a = anchor.parts, d = day.parts
            return (d.year - a.year) % n == 0 && d.month == a.month && d.day == min(a.day, day.daysInMonth)
        case .quota:
            return true
        }
    }

    var text: String {
        switch kind {
        case .once:
            return L("один раз", "once")
        case .week:
            return n == 1 ? Names.mask(mask) : L("раз в \(n) нед.: \(Names.mask(mask))", "every \(n) weeks: \(Names.mask(mask))")
        case .days:
            if n == 1 { return L("каждый день", "every day") }
            if n == 2 { return L("через день", "every other day") }
            return L("каждые \(n) \(plural(n, "день", "дня", "дней"))", "every \(n) days")
        case .month:
            return n == 1 ? L("каждый месяц", "every month") : L("каждые \(n) мес.", "every \(n) months")
        case .year:
            return L("каждый год", "every year")
        case .quota:
            return L("\(n) \(plural(n, "раз", "раза", "раз")) в неделю", n == 1 ? "once a week" : "\(n) times a week")
        }
    }
}

extension RepeatRule {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(Kind.self, forKey: .kind), n: (try c.decode(Int.self, forKey: .n)).within(1...10_000), mask: try c.decode(Int.self, forKey: .mask))
    }
}

struct Subtask: Hashable, Codable, Identifiable {
    var id: String = Ids.new()
    var title: String
}

enum TaskKind: Int, Codable {
    case manual = 0, journal = 1, meditation = 2
}

enum TaskPriority: Int, Codable, CaseIterable, Comparable {
    case none = 0, low, medium, high

    static func < (a: TaskPriority, b: TaskPriority) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .none: return L("Обычная", "Normal")
        case .low: return L("Низкий", "Low")
        case .medium: return L("Средний", "Medium")
        case .high: return L("Важная", "High")
        }
    }
}

/// One version of a task. A repeating task keeps its past: editing it creates a new version from
/// the day of the edit, so earlier days and statistics do not change.
struct TaskItem: Hashable, Identifiable {
    var id: String = Ids.new()
    var title: String = ""
    var note: String = ""
    /// `sf:<symbol>` or an emoji.
    var icon: String = "sf:checkmark"
    var color: String = TaskPalette.colors[0]
    var kind: TaskKind = .manual
    var priority: TaskPriority = .none
    var list: String?
    var tags: [String] = []
    /// First day of this version.
    var from: Day
    /// Day the interval rules count from; for one-off tasks the day itself.
    var anchor: Day
    /// Last day, inclusive.
    var until: Day?
    var rule: RepeatRule = .once
    /// Minutes after midnight.
    var time: Int?
    /// Planned length in minutes.
    var length: Int?
    /// How many times a day it has to be done.
    var goal: Int = 1
    var unit: String = ""
    var subtasks: [Subtask] = []
    /// Minutes before `time` for each reminder; 0 is at that time.
    var alerts: [Int] = [0]
    /// Repeat the reminder every N minutes until done; 0 is off.
    var nag: Int = 0
    /// An unfinished one-off task moves to today by itself.
    var carry: Bool = true
    /// How many days the task was carried over.
    var carried: Int = 0

    init(title: String = "", on day: Day = .today, rule: RepeatRule = .once) {
        self.title = title
        self.from = day
        self.anchor = day
        self.rule = rule
        if rule.kind == .once { until = day }
    }

    var repeats: Bool { rule.repeats }
    var isAuto: Bool { kind != .manual }
    var counts: Bool { goal > 1 && kind == .manual }

    func falls(on day: Day) -> Bool {
        if day < from { return false }
        if let until, day > until { return false }
        if rule.kind == .once { return day == from }
        return rule.falls(on: day, anchor: anchor)
    }

    /// Reminder times as minutes after midnight of the task's day; may be negative.
    var alertMinutes: [Int] {
        guard let time else { return [] }
        return Array(Set(alerts.map { time - $0 })).sorted()
    }
}

/// Progress of a task on one day.
struct TaskState: Codable, Equatable {
    /// Times done, for tasks with a goal above one.
    var count: Int = 0
    /// Ids of finished subtasks.
    var subs: [String] = []
    /// The day was skipped on purpose and does not break the streak.
    var skip: Bool = false
    /// Seconds spent with the focus timer.
    var focus: Int = 0
    /// Moment of completion, seconds since 1970.
    var at: Double?

    static let empty = TaskState()

    enum CodingKeys: String, CodingKey { case count = "c", subs = "s", skip = "k", focus = "f", at = "t" }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        count = (try c.decodeIfPresent(Int.self, forKey: .count) ?? 0).within(0...1_000_000)
        subs = try c.decodeIfPresent([String].self, forKey: .subs) ?? []
        skip = try c.decodeIfPresent(Bool.self, forKey: .skip) ?? false
        focus = (try c.decodeIfPresent(Int.self, forKey: .focus) ?? 0).within(0...86_400)
        at = try c.decodeIfPresent(Double.self, forKey: .at).map { $0.within(0...1e11) }
    }
}

struct TaskList: Hashable, Codable, Identifiable {
    var id: String = Ids.new()
    var name: String
    var icon: String
    var color: String
    var order: Double = 0

    enum CodingKeys: String, CodingKey { case id = "i", name = "n", icon = "g", color = "c", order = "o" }
}

/// Mood and energy of a day, 1–5, and journal tags.
struct DayMood: Codable, Equatable {
    var mood: Int = 0
    var energy: Int = 0
    var tags: [String] = []

    enum CodingKeys: String, CodingKey { case mood = "m", energy = "e", tags = "t" }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mood = (try c.decodeIfPresent(Int.self, forKey: .mood) ?? 0).within(0...5)
        energy = (try c.decodeIfPresent(Int.self, forKey: .energy) ?? 0).within(0...5)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
    }
}

/// Fields that the old `daily.txt` row has no room for.
struct TaskExtra: Codable, Equatable {
    var icon: String
    var color: String
    var rule: RepeatRule
    var priority: TaskPriority
    var anchor: Day
    var note: String?
    var list: String?
    var tags: [String]?
    var length: Int?
    var goal: Int?
    var unit: String?
    var subtasks: [Subtask]?
    var alerts: [Int]?
    var nag: Int?
    var carry: Bool?
    var carried: Int?

    init(_ t: TaskItem) {
        icon = t.icon
        color = t.color
        rule = t.rule
        priority = t.priority
        anchor = t.anchor
        note = t.note.isEmpty ? nil : t.note
        list = t.list
        tags = t.tags.isEmpty ? nil : t.tags
        length = t.length
        goal = t.goal > 1 ? t.goal : nil
        unit = t.unit.isEmpty ? nil : t.unit
        subtasks = t.subtasks.isEmpty ? nil : t.subtasks
        alerts = t.alerts == [0] ? nil : t.alerts
        nag = t.nag > 0 ? t.nag : nil
        carry = t.carry ? nil : false
        carried = t.carried > 0 ? t.carried : nil
    }
}

/// Colours and icons shared with the Windows program: it knows only these 8 colours and
/// 40 glyphs by number, so every richer choice maps to the closest of them.
enum TaskPalette {
    static let colors = ["#50D5AC", "#64ACFF", "#F7B955", "#FF797D", "#C69AFF", "#FF86C2", "#55D4EC", "#C6DD74"]

    /// Wider set offered in the editor.
    static let extended = colors + [
        "#0A84FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#FF453A", "#FF9F0A", "#30D158", "#64D2FF",
        "#FFD60A", "#66D4CF", "#AC8E68", "#8E8E93", "#7D7AFF", "#FF7A45", "#A3E635", "#94A3B8",
    ]

    static let glyphs = "✓ ★ ♥ ☀ ☾ ☕ ♫ ✎ ✈ ⚡ ⚑ ✿ ♦ ☁ ☂ ♟ ⚽ ⌂ ✉ ✦ ♻ ☘ ◎ ▲ ♡ ✚ ♬ ♞ ☎ ✧ ☺ ☯ ♠ ◆ ✂ ✍ ⚙ ✪ ☑ ⚓"
        .components(separatedBy: " ")

    /// SF Symbol for every glyph, in the same order.
    static let symbols = [
        "checkmark", "star.fill", "heart.fill", "sun.max.fill", "moon.fill", "cup.and.saucer.fill", "music.note", "pencil",
        "airplane", "bolt.fill", "flag.fill", "camera.macro", "suit.diamond.fill", "cloud.fill", "umbrella.fill", "crown.fill",
        "soccerball", "house.fill", "envelope.fill", "sparkle", "arrow.3.trianglepath", "leaf.fill", "target", "triangle.fill",
        "heart", "cross.fill", "music.note.list", "puzzlepiece.fill", "phone.fill", "sparkles", "face.smiling", "circle.lefthalf.filled",
        "suit.spade.fill", "diamond.fill", "scissors", "signature", "gearshape.fill", "medal.fill", "checkmark.square.fill", "ferry.fill",
    ]

    static func icon(legacy index: Int) -> String {
        "sf:" + (symbols.indices.contains(index) ? symbols[index] : symbols[0])
    }

    static func legacy(icon: String) -> Int {
        guard icon.hasPrefix("sf:") else { return 0 }
        return symbols.firstIndex(of: String(icon.dropFirst(3))) ?? 0
    }

    static func legacy(color: String) -> Int {
        guard let c = rgb(color) else { return 0 }
        var best = 0, bestDistance = Int.max
        for (i, hex) in colors.enumerated() {
            guard let k = rgb(hex) else { continue }
            let dr = k.r - c.r, dg = k.g - c.g, db = k.b - c.b
            let distance = dr * dr + dg * dg + db * db
            if distance < bestDistance { best = i; bestDistance = distance }
        }
        return best
    }

    static func rgb(_ hex: String) -> (r: Int, g: Int, b: Int)? {
        let t = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard t.count == 6, let v = Int(t, radix: 16) else { return nil }
        return (v >> 16 & 255, v >> 8 & 255, v & 255)
    }
}
