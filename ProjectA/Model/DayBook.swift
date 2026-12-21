import Foundation

func tr(_ ru: String, _ en: String) -> String {
    UserDefaults.standard.bool(forKey: "english") ? en : ru
}

struct DailyItem: Identifiable {
    static let icons = "✓ ★ ♥ ☀ ☾ ☕ ♫ ✎ ✈ ⚡ ⚑ ✿ ♦ ☁ ☂ ♟ ⚽ ⌂ ✉ ✦ ♻ ☘ ◎ ▲ ♡ ✚ ♬ ♞ ☎ ✧ ☺ ☯ ♠ ◆ ✂ ✍ ⚙ ✪ ☑ ⚓".components(separatedBy: " ")
    static let colors: [UInt32] = [0x50D5AC,0x64ACFF,0xF7B955,0xFF797D,0xC69AFF,0xFF86C2,0x55D4EC,0xC6DD74]
    var id = UUID().uuidString
    var title = ""
    var mask = 127
    var until = "-"
    var time = "-"
    var icon = 0
    var color = 0
    var kind = 0
    var important = false
    var value: String {
        [String(mask),until,time,String(icon),String(color),String(kind),Data(title.utf8).base64EncodedString(),important ? "1":"0"].joined(separator: "|")
    }
    init() {}
    init?(_ key: String, _ raw: String) {
        let p = raw.components(separatedBy: "|")
        guard p.count >= 7, let m = Int(p[0]), let i = Int(p[3]), Self.icons.indices.contains(i),
              let c = Int(p[4]), Self.colors.indices.contains(c), let k = Int(p[5]), (0...2).contains(k),
              let data = Data(base64Encoded: p[6]) else { return nil }
        important = p.count > 7 && p[7] == "1"
        id = key
        title = String(decoding: data, as: UTF8.self)
        mask = m
        until = p[1]
        time = p[2]
        icon = i
        color = c
        kind = k
    }
}

// Shared TSV format with Windows. Each schedule change takes effect from its date.
struct DayBook {
    static let file = "daily.txt"
    private var schedules: Set<String> = []
    private var sessionKeys: [String:Set<String>] = [:]
    private mutating func index(_ key: String) {
        if key.hasPrefix("T.") { schedules.insert(key) }
        if key.hasPrefix("M.") { sessionKeys[String(key.prefix(13)),default:[]].insert(key) }
    }
    private var rows: [String:(Int64,String)] = [:]
    init(_ lines: [String] = []) {
        for line in lines {
            let p = line.components(separatedBy: "\t")
            guard p.count == 3, let stamp = Int64(p[1]) else { continue }
            if let old = rows[p[0]], old.0 > stamp || (old.0 == stamp && old.1 >= p[2]) { continue }
            rows[p[0]] = (stamp,p[2])
            index(p[0])
        }
    }
    var lines: [String] {
        rows.keys.sorted().compactMap { key in rows[key].map { "\(key)\t\($0.0)\t\($0.1)" } }
    }
    mutating func put(_ key: String, _ value: String) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let old = rows[key]?.0 ?? 0
        index(key)
        rows[key] = (max(now,old == Int64.max ? old : old + 1),value)
    }
    func tasks(_ day: Date) -> [DailyItem] {
        let date = Days.key(day)
        var latest: [String:String] = [:]
        for key in schedules {
            let p = key.components(separatedBy: ".")
            if p.count == 3 && p[2] <= date && key > (latest[p[1]] ?? "") { latest[p[1]] = key }
        }
        return latest.keys.sorted().compactMap { id in
            guard let key = latest[id], let raw = rows[key]?.1, let item = DailyItem(id,raw),
                  item.mask & (1 << Days.dow(day)) != 0, item.until == "-" || item.until >= date else { return nil }
            return item
        }
    }
    func orderedTasks(_ day: Date) -> [DailyItem] {
        tasks(day).sorted { a,b in
            let x = done(a,day), y = done(b,day)
            if x != y { return !x }
            if a.important != b.important { return a.important }
            return (a.time == "-" ? "99" : a.time) < (b.time == "-" ? "99" : b.time)
        }
    }
    func note(_ day: Date) -> String {
        guard let raw = rows["J."+Days.key(day)]?.1, let data = Data(base64Encoded: raw) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    var history: [Date] {
        rows.keys.filter { $0.hasPrefix("J.") && rows[$0]?.1 != "-" }.sorted(by: >).compactMap { Days.date(String($0.dropFirst(2))) }
    }
    func sessions(_ day: Date) -> [Int] {
        let prefix = "M."+Days.key(day)+"."
        return (sessionKeys[prefix] ?? []).sorted().compactMap {
            guard let raw = rows[$0]?.1, let n = Int(raw), (1...86400).contains(n) else { return nil }
            return n
        }
    }
    func done(_ item: DailyItem, _ day: Date) -> Bool {
        if item.kind == 1 { return !note(day).isEmpty }
        if item.kind == 2 { return !sessions(day).isEmpty }
        return rows["D."+Days.key(day)+"."+item.id]?.1 == "1"
    }
    func urgentCount(_ day: Date) -> Int {
        tasks(day).filter { $0.important && !done($0,day) }.count
    }
    func counts(_ day: Date) -> (Int,Int) {
        let all = tasks(day)
        return (all.filter { done($0,day) }.count,all.count)
    }
    static func clock(_ n: Int) -> String { String(format: "%02d:%02d",n/60,n%60) }
}
