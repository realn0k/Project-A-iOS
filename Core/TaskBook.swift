import Foundation

/// Tasks, journal and meditation.
///
/// `base` is the old `daily.txt`, understood by the Windows program. `plus` holds everything it
/// cannot store: subtasks, lists, richer repeats, notes, reminders. See docs/FORMATS.md.
struct TaskBook {
    struct Version: Equatable {
        var from: Day
        /// nil means the task ends before this day.
        var item: TaskItem?
    }

    enum Status: Equatable {
        case notDue, open, partial(Double), done, skipped
    }

    private(set) var base = StampedRows()
    private(set) var plus = StampedRows()

    private(set) var series: [String: [Version]] = [:]
    private(set) var order: [String: Double] = [:]
    private(set) var lists: [TaskList] = []
    private(set) var journalDays: Set<Day> = []
    private(set) var sessions: [Day: [Int]] = [:]
    private(set) var moods: [Day: DayMood] = [:]
    private(set) var templates: [String: TaskItem] = [:]
    private var doneDays: [Day: Set<String>] = [:]
    private var states: [Day: [String: TaskState]] = [:]
    /// One-off tasks by their day, and the ids of repeating ones. After a year most tasks are old
    /// one-off ones, and a day must not look through all of them.
    private var single: [Day: Set<String>] = [:]
    private var repeating: Set<String> = []

    init(base: [String] = [], plus: [String] = []) {
        self.base = StampedRows(lines: base)
        self.plus = StampedRows(lines: plus)
        rebuild()
    }

    // MARK: Merging

    mutating func merge(base lines: [String]) {
        if !base.merge(lines).isEmpty { rebuild() }
    }

    mutating func merge(plus lines: [String]) {
        if !plus.merge(lines).isEmpty { rebuild() }
    }

    // MARK: Reading

    /// The version of a task that is in force on `day`.
    func version(_ id: String, on day: Day) -> TaskItem? {
        guard let versions = series[id] else { return nil }
        var found: TaskItem?
        for v in versions {
            if v.from > day { break }
            found = v.item
        }
        return found
    }

    /// The newest version, even when it starts later or the task has ended.
    func latest(_ id: String) -> TaskItem? {
        series[id]?.last(where: { $0.item != nil })?.item
    }

    /// Day the task first appeared.
    func firstDay(_ id: String) -> Day? {
        series[id]?.first(where: { $0.item != nil })?.from
    }

    func isEnded(_ id: String, today: Day) -> Bool {
        guard let last = series[id]?.last else { return true }
        guard let item = last.item else { return last.from <= today }
        if item.rule.kind == .once { return isDone(item, item.from) }
        if let until = item.until { return until < today }
        return false
    }

    /// Tasks of a day by time, then by priority and name.
    func tasks(on day: Day) -> [TaskItem] {
        due(on: day).sorted { a, b in
            let x = a.time ?? 1440, y = b.time ?? 1440
            if x != y { return x < y }
            if a.priority != b.priority { return a.priority > b.priority }
            return (a.title, a.id) < (b.title, b.id)
        }
    }

    private func due(on day: Day) -> [TaskItem] {
        repeating.union(single[day] ?? []).compactMap { id in
            guard let item = version(id, on: day), item.falls(on: day) else { return nil }
            if item.rule.kind == .quota, !isDone(item, day), doneInWeek(item, before: day) >= item.rule.n { return nil }
            return item
        }
    }

    /// One-off tasks from the past that were not done and do not move by themselves.
    func overdue(today: Day) -> [TaskItem] {
        series.keys.compactMap { id -> TaskItem? in
            guard let item = series[id]?.last?.item, item.rule.kind == .once, item.kind == .manual,
                  item.from < today, !isDone(item, item.from), !state(id, item.from).skip else { return nil }
            return item
        }.sorted { ($0.from, $0.title) < ($1.from, $1.title) }
    }

    func isDone(_ item: TaskItem, _ day: Day) -> Bool {
        switch item.kind {
        case .manual: return doneDays[day]?.contains(item.id) ?? false
        case .journal: return journalDays.contains(day)
        case .meditation: return !(sessions[day] ?? []).isEmpty
        }
    }

    func state(_ id: String, _ day: Day) -> TaskState { states[day]?[id] ?? .empty }

    func fraction(_ item: TaskItem, _ day: Day) -> Double {
        if isDone(item, day) { return 1 }
        let s = state(item.id, day)
        if item.counts { return min(1, Double(s.count) / Double(item.goal)) }
        if !item.subtasks.isEmpty {
            let done = item.subtasks.filter { s.subs.contains($0.id) }.count
            return Double(done) / Double(item.subtasks.count)
        }
        if let length = item.length, length > 0, s.focus > 0 { return min(0.99, Double(s.focus) / Double(length * 60)) }
        return 0
    }

    func status(_ id: String, _ day: Day) -> Status {
        guard let item = version(id, on: day), item.falls(on: day) else { return .notDue }
        if isDone(item, day) { return .done }
        if state(id, day).skip { return .skipped }
        let f = fraction(item, day)
        return f > 0 ? .partial(f) : .open
    }

    /// Done and planned tasks of a day; skipped ones are not counted.
    func progress(_ day: Day) -> (done: Int, total: Int) {
        var done = 0, total = 0
        for item in due(on: day) {
            if isDone(item, day) { done += 1; total += 1 } else if !state(item.id, day).skip { total += 1 }
        }
        return (done, total)
    }

    func doneInWeek(_ item: TaskItem, before day: Day) -> Int {
        var n = 0, d = day.weekStart
        while d < day {
            if isDone(item, d) { n += 1 }
            d = d + 1
        }
        return n
    }

    func doneInWeek(_ item: TaskItem, week: Day) -> Int {
        (0..<7).filter { isDone(item, week.weekStart + $0) }.count
    }

    /// Nothing is counted further back than twenty years: a wrong date in a file must not mean two
    /// thousand years of counting.
    private static let longest = 7320

    /// Current and best streak. For weekly quotas the unit is a week, otherwise a planned day.
    func streak(_ id: String, today: Day) -> (current: Int, best: Int) {
        guard let born = firstDay(id), let item = latest(id) else { return (0, 0) }
        let first = max(born, today - TaskBook.longest)
        var run = 0, best = 0
        if item.rule.kind == .quota {
            var week = first.weekStart
            while week <= today {
                let n = doneInWeek(item, week: week)
                if n >= item.rule.n { run += 1; best = max(best, run) } else if week + 6 < today { run = 0 }
                week = week + 7
            }
            return (run, best)
        }
        var day = first
        while day <= today {
            switch status(id, day) {
            case .done: run += 1; best = max(best, run)
            case .open, .partial: if day < today { run = 0 }
            case .notDue, .skipped: break
            }
            day = day + 1
        }
        return (run, best)
    }

    /// The same current streak, counted back from today: a long history costs nothing.
    func currentStreak(_ id: String, today: Day) -> Int {
        guard let born = firstDay(id), let item = latest(id) else { return 0 }
        let first = max(born, today - TaskBook.longest)
        var run = 0
        if item.rule.kind == .quota {
            var week = today.weekStart
            while week >= first.weekStart {
                if doneInWeek(item, week: week) >= item.rule.n { run += 1 } else if week + 6 < today { return run }
                week = week - 7
            }
            return run
        }
        var day = today
        while day >= first {
            switch status(id, day) {
            case .done: run += 1
            case .open, .partial: if day < today { return run }
            case .notDue, .skipped: break
            }
            day = day - 1
        }
        return run
    }

    /// Done and planned days between two dates, today counted only when done.
    func totals(_ id: String, from: Day, to: Day, today: Day) -> (done: Int, due: Int) {
        var done = 0, due = 0
        var day = max(from, firstDay(id) ?? from, today - TaskBook.longest)
        while day <= min(to, today) {
            switch status(id, day) {
            case .done: done += 1; due += 1
            case .open, .partial: if day < today { due += 1 }
            case .notDue, .skipped: break
            }
            day = day + 1
        }
        return (done, due)
    }

    /// Days in a row when everything planned was done.
    func perfectStreak(today: Day) -> Int {
        var run = 0, day = today, looked = 0
        while looked < 730 {
            let p = progress(day)
            if p.total > 0 {
                if p.done == p.total { run += 1 } else if day < today { break }
            }
            day = day - 1
            looked += 1
            if run == 0 && looked > 60 { break }
        }
        return run
    }

    /// Every task once, newest version, for the overview and search.
    func overview() -> [TaskItem] {
        series.keys.compactMap { latest($0) }
    }

    func search(_ text: String) -> [TaskItem] {
        let words = text.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return overview().filter { item in
            let all = ([item.title, item.note] + item.tags + item.subtasks.map(\.title)).joined(separator: " ").lowercased()
            return words.allSatisfy { all.contains($0) }
        }
    }

    var allTags: [String] {
        var seen: [String: Int] = [:]
        for item in overview() { for t in item.tags { seen[t, default: 0] += 1 } }
        return seen.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    func note(_ day: Day) -> String {
        guard let raw = base["J.\(day.key)"], let data = Data(base64Encoded: raw) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: Editing

    /// Saves a task. `old` is the version being edited; its past days stay as they were.
    mutating func save(_ task: TaskItem, replacing old: TaskItem?, today: Day) {
        var item = task
        item.title = Lines.clean(item.title)
        if item.rule.kind == .once { item.until = item.from; item.anchor = item.from }
        if let old {
            let cut = min(item.from, max(today, old.from))
            for day in rowDays(old.id) where day >= cut && day < item.from { erase(old.id, day) }
            if old.rule.kind == .once && old.from != item.from { erase(old.id, old.from) }
            if cut < item.from && old.from < cut { base.put("T.\(old.id).\(cut.key)", "-") }
        }
        let value = TaskBook.encode(item)
        // Later rows would bring old content back, or end the task, on their day.
        for day in rowDays(item.id) where day > item.from {
            base.put("T.\(item.id).\(day.key)", item.repeats ? value : "-")
            dropExtra(item.id, day)
        }
        base.put("T.\(item.id).\(item.from.key)", value)
        plus.put("X.\(item.id).\(item.from.key)", Json.encode(TaskExtra(item)))
        rebuildSeries(item.id)
    }

    /// Stops a task from `day` on. Earlier days keep their marks.
    mutating func end(_ id: String, from day: Day) {
        for d in rowDays(id) where d >= day { erase(id, d) }
        base.put("T.\(id).\(day.key)", "-")
        rebuildSeries(id)
    }

    /// Removes a task together with its history.
    mutating func delete(_ id: String) {
        for d in rowDays(id) { erase(id, d) }
        rebuildSeries(id)
    }

    /// Brings an ended task back from `day`.
    mutating func restore(_ id: String, on day: Day) {
        guard var item = latest(id) else { return }
        item.from = day
        if item.rule.kind == .once { item.until = day; item.anchor = day } else { item.until = nil }
        save(item, replacing: nil, today: day)
    }

    /// Moves a task from one day to another. A repeating task is skipped on that day and a
    /// one-off copy appears on the new one.
    @discardableResult
    mutating func move(_ item: TaskItem, from day: Day, to target: Day, today: Day) -> TaskItem {
        guard day != target else { return item }
        if item.repeats {
            var copy = item
            copy.id = Ids.new()
            copy.rule = .once
            copy.from = target
            copy.subtasks = item.subtasks.map { Subtask(title: $0.title) }
            setSkip(item.id, day, true)
            save(copy, replacing: nil, today: today)
            return copy
        }
        var moved = item
        moved.from = target
        moved.carried = 0
        let state = self.state(item.id, day)
        erase(item.id, item.from)
        save(moved, replacing: nil, today: today)
        if state != .empty { put(state, item.id, target); put(.empty, item.id, day) }
        return moved
    }

    /// Moves unfinished one-off tasks to today. Returns how many moved.
    @discardableResult
    mutating func carryOver(today: Day) -> Int {
        var n = 0
        for item in overdue(today: today) where item.carry {
            let days = item.carried + (today - item.from)
            let moved = move(item, from: item.from, to: today, today: today)
            var kept = moved
            kept.carried = days
            save(kept, replacing: nil, today: today)
            n += 1
        }
        return n
    }

    mutating func setDone(_ id: String, _ day: Day, _ done: Bool, now: Date = Date()) {
        base.put("D.\(day.key).\(id)", done ? "1" : "0")
        if done { doneDays[day, default: []].insert(id) } else { doneDays[day]?.remove(id) }
        var s = state(id, day)
        s.at = done ? now.timeIntervalSince1970.rounded() : nil
        if done { s.skip = false }
        put(s, id, day)
    }

    /// Ticks a task or takes the tick back, together with its counter and subtasks.
    mutating func toggle(_ item: TaskItem, _ day: Day) {
        guard item.kind == .manual else { return }
        let done = !isDone(item, day)
        var s = state(item.id, day)
        if item.counts { s.count = done ? max(s.count, item.goal) : 0 }
        if !item.subtasks.isEmpty { s.subs = done ? item.subtasks.map(\.id) : [] }
        put(s, item.id, day)
        setDone(item.id, day, done)
    }

    /// Changes the counter of a task that has to be done several times a day.
    mutating func add(_ delta: Int, to item: TaskItem, _ day: Day) {
        var s = state(item.id, day)
        s.count = max(0, s.count + delta)
        put(s, item.id, day)
        let done = s.count >= item.goal
        if done != isDone(item, day) { setDone(item.id, day, done) }
    }

    mutating func toggle(subtask: String, of item: TaskItem, _ day: Day, autoComplete: Bool = true) {
        var s = state(item.id, day)
        if let i = s.subs.firstIndex(of: subtask) { s.subs.remove(at: i) } else { s.subs.append(subtask) }
        put(s, item.id, day)
        let all = item.subtasks.allSatisfy { s.subs.contains($0.id) }
        if all && autoComplete && !isDone(item, day) { setDone(item.id, day, true) }
        if !all && isDone(item, day) { setDone(item.id, day, false) }
    }

    mutating func setSkip(_ id: String, _ day: Day, _ skip: Bool) {
        var s = state(id, day)
        s.skip = skip
        put(s, id, day)
    }

    mutating func addFocus(_ seconds: Int, _ id: String, _ day: Day) {
        var s = state(id, day)
        s.focus += max(0, seconds)
        put(s, id, day)
    }

    mutating func setOrder(_ ids: [String]) {
        for (i, id) in ids.enumerated() where order[id] != Double(i) {
            order[id] = Double(i)
            plus.put("O.\(id)", "\(i)")
        }
    }

    mutating func setNote(_ day: Day, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        base.put("J.\(day.key)", t.isEmpty ? "-" : Data(t.utf8).base64EncodedString())
        if t.isEmpty { journalDays.remove(day) } else { journalDays.insert(day) }
    }

    mutating func setMood(_ day: Day, _ mood: DayMood) {
        plus.put("R.\(day.key)", mood == DayMood() ? "-" : Json.encode(mood))
        moods[day] = mood == DayMood() ? nil : mood
    }

    mutating func addSession(end: Date, seconds: Int) {
        guard (1...86400).contains(seconds) else { return }
        let ms = Int64((end.timeIntervalSince1970 * 1000).rounded())
        base.put("M.\(Day(end).key).\(ms)", "\(seconds)")
        rebuild()
    }

    mutating func saveList(_ list: TaskList) {
        plus.put("L.\(list.id)", Json.encode(list))
        lists.removeAll { $0.id == list.id }
        lists.append(list)
        sortLists()
    }

    /// Deletes a list; its tasks stay without a list.
    mutating func deleteList(_ id: String, today: Day) {
        plus.put("L.\(id)", "-")
        lists.removeAll { $0.id == id }
        for var item in overview() where item.list == id && !isEnded(item.id, today: today) {
            let old = item
            item.list = nil
            if item.repeats && item.from < today { item.from = today }
            save(item, replacing: old, today: today)
        }
    }

    mutating func saveTemplate(_ item: TaskItem) {
        var t = item
        t.id = Ids.new()
        plus.put("P.\(t.id)", Json.encode(TaskTemplate(t)))
        templates[t.id] = t
    }

    mutating func deleteTemplate(_ id: String) {
        plus.put("P.\(id)", "-")
        templates[id] = nil
    }

    /// Undo: brings every row back to what it was in `old`, with fresh stamps so that the
    /// computer sees the change too.
    mutating func revert(to old: TaskBook) {
        for (key, row) in base.rows where old.base[key] != row.value { base.put(key, old.base[key] ?? old.missing(key)) }
        for (key, row) in plus.rows where old.plus[key] != row.value { plus.put(key, old.plus[key] ?? "-") }
        rebuild()
    }

    // MARK: Internals

    /// Every day that has a row for the task, live or not.
    private func rowDays(_ id: String) -> [Day] {
        let prefix = "T.\(id)."
        return base.rows.keys.compactMap { $0.hasPrefix(prefix) ? Day(key: String($0.dropFirst(prefix.count))) : nil }
    }

    /// The value that stands for a row this book does not have. For a task it is the schedule in
    /// force on that day, because "-" would end it there.
    private func missing(_ key: String) -> String {
        if key.hasPrefix("D.") { return "0" }
        let p = key.components(separatedBy: ".")
        guard p.count == 3, p[0] == "T", let day = Day(key: p[2]), let before = rowDays(p[1]).filter({ $0 < day }).max(),
              let value = base["T.\(p[1]).\(before.key)"], let t = BaseTask(value), t.until.map({ $0 >= day }) ?? true else { return "-" }
        return value
    }

    private mutating func erase(_ id: String, _ day: Day) {
        base.put("T.\(id).\(day.key)", "-")
        dropExtra(id, day)
    }

    private mutating func dropExtra(_ id: String, _ day: Day) {
        if (plus["X.\(id).\(day.key)"] ?? "-") != "-" { plus.put("X.\(id).\(day.key)", "-") }
    }

    private mutating func put(_ state: TaskState, _ id: String, _ day: Day) {
        let old = states[day]?[id] ?? .empty
        guard old != state else { return }
        plus.put("S.\(day.key).\(id)", state == .empty ? "-" : Json.encode(state))
        states[day, default: [:]][id] = state == .empty ? nil : state
    }

    private mutating func sortLists() {
        lists.sort { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    private mutating func rebuild() {
        series = [:]; order = [:]; lists = []; journalDays = []; sessions = [:]; moods = [:]
        doneDays = [:]; states = [:]; templates = [:]
        single = [:]; repeating = []

        var baseRows: [String: [(Day, String)]] = [:]
        for (key, row) in base.rows {
            let p = key.components(separatedBy: ".")
            switch p[0] {
            case "T" where p.count == 3:
                if let day = Day(key: p[2]) { baseRows[p[1], default: []].append((day, row.value)) }
            case "D" where p.count == 3:
                if row.value == "1", let day = Day(key: p[1]) { doneDays[day, default: []].insert(p[2]) }
            case "J" where p.count == 2:
                if let day = Day(key: p[1]), row.value != "-", let data = Data(base64Encoded: row.value), !data.isEmpty {
                    journalDays.insert(day)
                }
            case "M" where p.count == 3:
                if let day = Day(key: p[1]), let s = Int(row.value), (1...86400).contains(s) { sessions[day, default: []].append(s) }
            default: break
            }
        }

        var extraRows: [String: [(Day, String)]] = [:]
        for (key, row) in plus.rows where row.value != "-" {
            let p = key.components(separatedBy: ".")
            switch p[0] {
            case "X" where p.count == 3:
                if let day = Day(key: p[2]) { extraRows[p[1], default: []].append((day, row.value)) }
            case "S" where p.count == 3:
                if let day = Day(key: p[1]), let s = Json.decode(TaskState.self, row.value) { states[day, default: [:]][p[2]] = s }
            case "O" where p.count == 2:
                if let v = Double(row.value) { order[p[1]] = v }
            case "L" where p.count == 2:
                if let list = Json.decode(TaskList.self, row.value) { lists.append(list) }
            case "R" where p.count == 2:
                if let day = Day(key: p[1]), let m = Json.decode(DayMood.self, row.value) { moods[day] = m }
            case "P" where p.count == 2:
                if let t = Json.decode(TaskTemplate.self, row.value) { templates[p[1]] = t.item(id: p[1]) }
            default: break
            }
        }
        sortLists()
        for (id, rows) in baseRows { set(TaskBook.versions(id, rows, extraRows[id] ?? []), for: id) }
    }

    private mutating func set(_ versions: [Version], for id: String) {
        for old in series[id] ?? [] { single[old.from]?.remove(id) }
        repeating.remove(id)
        series[id] = versions
        if versions.contains(where: { $0.item?.repeats ?? false }) {
            repeating.insert(id)
        } else {
            for v in versions where v.item != nil { single[v.from, default: []].insert(id) }
        }
    }

    private mutating func rebuildSeries(_ id: String) {
        func rows(_ book: StampedRows, _ prefix: String) -> [(Day, String)] {
            book.rows.compactMap { key, row -> (Day, String)? in
                guard key.hasPrefix(prefix), let day = Day(key: String(key.dropFirst(prefix.count))) else { return nil }
                return (day, row.value)
            }
        }
        let extra = rows(plus, "X.\(id).").filter { $0.1 != "-" }
        set(TaskBook.versions(id, rows(base, "T.\(id)."), extra), for: id)
    }

    private static func versions(_ id: String, _ rows: [(Day, String)], _ extra: [(Day, String)]) -> [Version] {
        let extras = extra.sorted { $0.0 < $1.0 }.compactMap { day, text -> (Day, TaskExtra)? in
            Json.decode(TaskExtra.self, text).map { (day, $0) }
        }
        var out: [Version] = []
        for (day, value) in rows.sorted(by: { $0.0 < $1.0 }) {
            guard let base = BaseTask(value) else {
                // An end mark matters only after a live repeating version.
                if var last = out.last?.item, last.repeats {
                    if last.until.map({ $0 >= day }) ?? true { last.until = day - 1 }
                    out[out.count - 1].item = last
                    out.append(Version(from: day, item: nil))
                }
                continue
            }
            let match = extras.last { $0.0 <= day }?.1
            let item = base.item(id: id, from: day, extra: match)
            // The same schedule once more changes nothing.
            if let last = out.last?.item, last.repeats {
                var same = item
                same.from = last.from
                if same.rule.kind == .week && same.rule.n == 1 { same.anchor = last.anchor }
                if same == last { continue }
            }
            out.append(Version(from: day, item: item))
        }
        return out
    }

    static func encode(_ t: TaskItem) -> String {
        let until = t.rule.kind == .once ? t.from.key : (t.until?.key ?? "-")
        return [
            "\(BaseTask.mask(for: t.rule))", until, t.time.map(Clock.text) ?? "-",
            "\(TaskPalette.legacy(icon: t.icon))", "\(TaskPalette.legacy(color: t.color))", "\(t.kind.rawValue)",
            Data(t.title.utf8).base64EncodedString(), t.priority == .high ? "1" : "0",
        ].joined(separator: "|")
    }
}

/// A task as the old format stores it.
struct BaseTask: Equatable {
    var mask: Int
    var until: Day?
    var time: Int?
    var icon: Int
    var color: Int
    var kind: TaskKind
    var title: String
    var important: Bool

    init?(_ value: String) {
        let p = value.components(separatedBy: "|")
        guard p.count >= 7, let mask = Int(p[0]), let icon = Int(p[3]), let color = Int(p[4]),
              TaskPalette.glyphs.indices.contains(icon), TaskPalette.colors.indices.contains(color),
              let kind = Int(p[5]).flatMap(TaskKind.init(rawValue:)), let data = Data(base64Encoded: p[6]) else { return nil }
        self.mask = mask & 127
        until = Day(key: p[1])
        time = Clock.parse(p[2])
        self.icon = icon
        self.color = color
        self.kind = kind
        title = String(decoding: data, as: UTF8.self)
        important = p.count > 7 && p[7] == "1"
    }

    /// Weekdays the Windows program will show. It has no intervals, so such tasks stay hidden there.
    static func mask(for rule: RepeatRule) -> Int {
        switch rule.kind {
        case .once, .quota: return 127
        case .week: return rule.n == 1 ? rule.mask : 0
        case .days: return rule.n == 1 ? 127 : 0
        case .month, .year: return 0
        }
    }

    /// Joins the old fields with the extra ones. A field that no longer matches what this app wrote
    /// was edited on the computer, and the computer's value is kept.
    func item(id: String, from: Day, extra: TaskExtra?) -> TaskItem {
        var t = TaskItem(title: title, on: from)
        t.id = id
        t.kind = kind
        t.time = time
        let once = until == from
        let plain: RepeatRule = once ? .once : RepeatRule(.week, mask: mask)
        t.until = until
        t.icon = TaskPalette.icon(legacy: icon)
        t.color = TaskPalette.colors[color]
        t.priority = important ? .high : .none
        t.rule = plain
        guard let e = extra else { return t }
        if TaskPalette.legacy(icon: e.icon) == icon { t.icon = e.icon }
        if TaskPalette.legacy(color: e.color) == color { t.color = e.color }
        if (e.priority == .high) == important { t.priority = e.priority }
        if once == (e.rule.kind == .once) && BaseTask.mask(for: e.rule) == mask {
            t.rule = e.rule
            t.anchor = once ? from : e.anchor
        }
        t.note = e.note ?? ""
        t.list = e.list
        t.tags = e.tags ?? []
        t.length = e.length.map { $0.within(0...10_080) }
        t.goal = (e.goal ?? 1).within(1...100_000)
        t.unit = e.unit ?? ""
        t.subtasks = e.subtasks ?? []
        t.alerts = (e.alerts ?? [0]).map { $0.within(-1440...525_600) }
        t.nag = (e.nag ?? 0).within(0...1440)
        t.carry = e.carry ?? true
        t.carried = (e.carried ?? 0).within(0...100_000)
        return t
    }
}

/// A saved task template.
struct TaskTemplate: Codable {
    var title: String
    var time: Int?
    var extra: TaskExtra

    init(_ t: TaskItem) {
        title = t.title
        time = t.time
        extra = TaskExtra(t)
    }

    func item(id: String) -> TaskItem {
        var t = TaskItem(title: title, on: extra.anchor, rule: extra.rule)
        t.id = id
        t.time = time
        t.icon = extra.icon
        t.color = extra.color
        t.priority = extra.priority
        t.note = extra.note ?? ""
        t.list = extra.list
        t.tags = extra.tags ?? []
        t.length = extra.length.map { $0.within(0...10_080) }
        t.goal = (extra.goal ?? 1).within(1...100_000)
        t.unit = extra.unit ?? ""
        t.subtasks = extra.subtasks ?? []
        t.alerts = (extra.alerts ?? [0]).map { $0.within(-1440...525_600) }
        t.nag = (extra.nag ?? 0).within(0...1440)
        t.carry = extra.carry ?? true
        return t
    }
}
