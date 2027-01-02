import Foundation

/// Reads one line such as «Купить молоко завтра в 18:00 !! #дом» or "Gym every mon 7pm" and
/// fills in the date, time, repeat, priority, list, length and daily goal.
struct QuickAdd: Equatable {
    var title = ""
    var day: Day?
    var time: Int?
    var rule: RepeatRule?
    var priority: TaskPriority = .none
    var tags: [String] = []
    var length: Int?
    var goal = 1

    /// Everything recognised, for the hint chips under the field.
    var isPlain: Bool {
        day == nil && time == nil && rule == nil && priority == .none && tags.isEmpty && length == nil && goal == 1
    }

    static func parse(_ text: String, today: Day = .today, now: Int = Clock.minutes(of: Date())) -> QuickAdd {
        if text.allSatisfy(\.isWhitespace) { return QuickAdd() }
        var p = Parser(text: text, today: today, now: now)
        return p.run()
    }

    private struct Parser {
        var text: String
        let today: Day
        let now: Int
        var out = QuickAdd()

        init(text: String, today: Day, now: Int) {
            self.text = " " + text.replacingOccurrences(of: "\n", with: " ") + " "
            self.today = today
            self.now = now
        }

        mutating func run() -> QuickAdd {
            tags()
            priority()
            goal()
            repeats()
            later()
            length()
            date()
            time()
            let clean = text.components(separatedBy: " ").filter { !$0.isEmpty }.joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,;–—-"))
            out.title = clean.isEmpty ? "" : clean.prefix(1).uppercased() + clean.dropFirst()
            return out
        }

        // Word borders are spaces or commas, because \b does not know Cyrillic in every engine.
        static let left = "(?<=[\\s,(])"
        static let right = "(?=[\\s,.;!)])"

        /// Ready patterns. There are about fifty, and making them takes longer than a letter is typed.
        private static let known = NSCache<NSString, NSRegularExpression>()

        static func expression(_ pattern: String) -> NSRegularExpression? {
            if let re = known.object(forKey: pattern as NSString) { return re }
            guard let re = try? NSRegularExpression(pattern: left + pattern + right, options: [.caseInsensitive]) else { return nil }
            known.setObject(re, forKey: pattern as NSString)
            return re
        }

        /// Finds the pattern, cuts it out of the text and returns its groups.
        mutating func take(_ pattern: String) -> [String]? {
            guard let re = Parser.expression(pattern),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let whole = Range(m.range, in: text) else { return nil }
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                groups.append(r.location == NSNotFound ? "" : Range(r, in: text).map { String(text[$0]) } ?? "")
            }
            text.replaceSubrange(whole, with: " ")
            return groups
        }

        mutating func tags() {
            while let g = take("#([\\p{L}\\p{N}_-]+)") { out.tags.append(g[1]) }
        }

        mutating func priority() {
            // Marks may stand alone or right after a word.
            for (mark, value) in [("!!!", TaskPriority.high), ("!!", .medium), ("!", .low)] {
                if let r = text.range(of: mark + " ") {
                    text.replaceSubrange(r, with: " ")
                    out.priority = value
                    return
                }
            }
            if take("(?:очень важно|срочно|urgent|asap)") != nil { out.priority = .high }
        }

        mutating func goal() {
            if let g = take("[xх×*](\\d{1,3})"), let n = Int(g[1]), n > 1 { out.goal = n; return }
            if let g = take("(\\d{1,3})\\s?(?:раз|раза|times)(?!\\s+в\\s+нед|\\s+a\\s+week)(?:\\s+в\\s+день|\\s+a\\s+day)?"),
               let n = Int(g[1]), n > 1 { out.goal = n }
        }

        static let days: [(String, Int)] = [
            ("понедельник(?:ам)?|пн|mon(?:day)?s?", 0), ("вторник(?:ам)?|вт|tue(?:sday)?s?", 1), ("сред(?:а|у|ам)|ср|wed(?:nesday)?s?", 2),
            ("четверг(?:ам)?|чт|thu(?:rsday)?s?", 3), ("пятниц(?:а|у|ам)|пт|fri(?:day)?s?", 4), ("суббот(?:а|у|ам)|сб|sat(?:urday)?s?", 5),
            ("воскресень(?:е|ям)|вс|sun(?:day)?s?", 6),
        ]
        static let anyDay = "(?:" + days.map(\.0).joined(separator: "|") + ")"

        static func weekday(_ word: String) -> Int? {
            for (pattern, index) in days {
                if word.range(of: "^(?:" + pattern + ")$", options: [.regularExpression, .caseInsensitive]) != nil { return index }
            }
            return nil
        }

        mutating func repeats() {
            if take("(?:каждый день|ежедневно|every ?day|daily)") != nil { out.rule = .daily; return }
            if take("(?:по будням|в будни|каждый будний день|weekdays|every weekday)") != nil { out.rule = RepeatRule(.week, mask: 31); return }
            if take("(?:по выходным|в выходные|каждые выходные|weekends)") != nil { out.rule = RepeatRule(.week, mask: 96); return }
            if take("(?:через день|every other day)") != nil { out.rule = RepeatRule(.days, n: 2); return }
            if let g = take("(?:кажды[ей]|every)\\s+(\\d{1,3})\\s+(?:дн(?:я|ей)|день|days?)"), let n = Int(g[1]), n > 0 {
                out.rule = RepeatRule(.days, n: n); return
            }
            if let g = take("(?:кажды[ей]|every)\\s+(\\d{1,2})\\s+(?:недел[иь]|weeks?)"), let n = Int(g[1]), n > 0 {
                out.rule = RepeatRule(.week, n: n, mask: 1 << today.weekday); return
            }
            if let g = take("(\\d)\\s?(?:раз|раза|times)\\s+(?:в\\s+неделю|a\\s+week)"), let n = Int(g[1]), (1...7).contains(n) {
                out.rule = RepeatRule(.quota, n: n); return
            }
            if take("(?:раз в неделю|once a week)") != nil { out.rule = RepeatRule(.quota, n: 1); return }
            if take("(?:каждый месяц|ежемесячно|every month|monthly)") != nil { out.rule = RepeatRule(.month); return }
            if take("(?:каждый год|ежегодно|every year|yearly)") != nil { out.rule = RepeatRule(.year); return }
            let list = Parser.anyDay + "(?:(?:\\s*,\\s*|\\s+и\\s+|\\s+and\\s+|\\s+)" + Parser.anyDay + ")*"
            if let g = take("(?:кажд(?:ый|ую|ое)|по|every)\\s+(" + list + ")") {
                var mask = 0
                for word in g[1].components(separatedBy: CharacterSet(charactersIn: " ,")) {
                    if let d = Parser.weekday(word) { mask |= 1 << d }
                }
                if mask != 0 { out.rule = RepeatRule(.week, mask: mask) }
            }
        }

        /// «через 15 минут», «через 2 часа».
        mutating func later() {
            var minutes = 0
            if let g = take("(?:через|in)\\s+(\\d{1,3})\\s?(?:мин|минут[ыу]?|min|mins|minutes?)"), let m = Int(g[1]) { minutes = m }
            else if take("(?:через полчаса|in half an hour)") != nil { minutes = 30 }
            else if take("(?:через час|in an hour)") != nil { minutes = 60 }
            else if let g = take("(?:через|in)\\s+(\\d{1,2})\\s?(?:ч|час|часа|часов|h|hours?)"), let h = Int(g[1]) { minutes = h * 60 }
            guard minutes > 0 else { return }
            let at = now + minutes
            out.day = today + at / 1440
            out.time = at % 1440
        }

        mutating func length() {
            if let g = take("(?:на\\s+|for\\s+)?(\\d{1,2})\\s?(?:ч|час|часа|часов|h|hours?)\\s+(\\d{1,2})\\s?(?:м|мин|минут[ыу]?|min(?:utes)?)"),
               let h = Int(g[1]), let m = Int(g[2]) { out.length = h * 60 + m; return }
            if let g = take("(?:на\\s+|for\\s+)?(\\d{1,3})\\s?(?:мин|минут[ыу]?|min|mins|minutes?)"), let m = Int(g[1]), m > 0 { out.length = m; return }
            if take("(?:на\\s+)?(?:полчаса|half an hour)") != nil { out.length = 30; return }
            if take("(?:на час|for an hour)") != nil { out.length = 60; return }
            if let g = take("(?:на\\s+|for\\s+)(\\d(?:[.,]5)?)\\s?(?:ч|часа?|часов|h|hours?)"), let h = Fmt.double(g[1]), h > 0 { out.length = Int(h * 60) }
        }

        static let months = ["янв", "фев", "мар", "апр", "ма[йя]", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
        static let monthsEn = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

        mutating func date() {
            if take("(?:послезавтра|the day after tomorrow)") != nil { out.day = today + 2; return }
            if take("(?:завтра|tomorrow)") != nil { out.day = today + 1; return }
            if out.day != nil { return }
            if take("(?:сегодня|today)") != nil { out.day = today; return }
            if let g = take("(?:через|in)\\s+(\\d{1,3})\\s+(?:дн(?:я|ей)|день|days?)"), let n = Int(g[1]) { out.day = today + n; return }
            if let g = take("(?:через|in)\\s+(\\d{1,2})\\s+(?:недел[иью]|weeks?)"), let n = Int(g[1]) { out.day = today + 7 * n; return }
            if take("(?:через неделю|in a week)") != nil { out.day = today + 7; return }
            if take("(?:через месяц|in a month)") != nil { out.day = today.addingMonths(1); return }
            for i in 0..<12 {
                if let g = take("(\\d{1,2})\\s+(?:" + Parser.months[i] + "[а-я]*|" + Parser.monthsEn[i] + "[a-z]*)(?:\\s+(\\d{4}))?"), let d = Int(g[1]) {
                    out.day = make(day: d, month: i + 1, year: Int(g[2])); return
                }
            }
            if let g = take("(\\d{1,2})\\.(\\d{1,2})(?:\\.(\\d{4}|\\d{2}))?"), let d = Int(g[1]), let m = Int(g[2]), (1...12).contains(m) {
                var y = Int(g[3])
                if let short = y, short < 100 { y = 2000 + short }
                out.day = make(day: d, month: m, year: y)
                return
            }
            if let g = take("(?:в|во|on|next)\\s+(" + Parser.anyDay + ")"), let w = Parser.weekday(g[1]) {
                out.day = today + ((w - today.weekday + 6) % 7 + 1)
            }
        }

        /// A date without a year is the next one that has not passed.
        func make(day d: Int, month m: Int, year y: Int?) -> Day? {
            let year = y ?? today.year
            guard d >= 1, d <= Day.daysIn(month: m, year: year) else { return nil }
            let date = Day(year: year, month: m, day: d)
            if y == nil && date < today {
                return d <= Day.daysIn(month: m, year: year + 1) ? Day(year: year + 1, month: m, day: d) : nil
            }
            return date
        }

        mutating func time() {
            if out.time != nil { return }
            if let g = take("(?:в\\s+|к\\s+|at\\s+)?([01]?\\d|2[0-3])[:.]([0-5]\\d)\\s?(am|pm)?"), let h = Int(g[1]), let m = Int(g[2]) {
                out.time = hour(h, g[3]) * 60 + m; return
            }
            if let g = take("(?:at\\s+)?(1[0-2]|[1-9])\\s?(am|pm)"), let h = Int(g[1]) { out.time = hour(h, g[2]) * 60; return }
            if let g = take("(?:в|к)\\s+([01]?\\d|2[0-3])(?:\\s+час(?:а|ов)?)?(?:\\s+(утра|дня|вечера|ночи))?"), let h = Int(g[1]) {
                out.time = hour(h, g[2]) * 60; return
            }
            for (pattern, value) in [("(?:утром|in the morning)", 9 * 60), ("(?:днём|днем|in the afternoon)", 14 * 60),
                                     ("(?:вечером|in the evening|tonight)", 19 * 60), ("(?:в полдень|at noon)", 12 * 60)] {
                if take(pattern) != nil { out.time = value; return }
            }
        }

        func hour(_ h: Int, _ suffix: String) -> Int {
            switch suffix.lowercased() {
            case "pm", "вечера", "дня": return h < 12 ? h + 12 : h
            case "am", "ночи": return h == 12 ? 0 : h
            default: return h
            }
        }
    }
}
