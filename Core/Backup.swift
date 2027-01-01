import Foundation

/// The `.pab` text format, used for backups and for the exchange with the computer.
enum Backup {
    static let header = "PROJECTA-BACKUP 1"

    /// Files the Windows program knows, in the order it expects.
    static let shared = [
        "visits.txt", "protein.txt", "strength.txt", "weight.txt", "settings.txt", "profile.txt", "programs.txt", "food.txt",
        "supplements.txt", "supp_log.txt", "workouts.txt", "custom_exercises.txt", "daily.txt",
    ]

    /// Files that only this app has.
    static let own = ["tasks_plus.txt", "sets.txt", "sessions.txt", "measures.txt", "foods.txt", "supp_stock.txt"]

    static var all: [String] { shared + own }

    struct Content {
        var meta: [String: String] = [:]
        var files: [String: [String]] = [:]
    }

    /// nil when the text is not a Project A file.
    static func parse(_ text: String) -> Content? {
        let lines = Lines.split(text)
        guard let first = lines.first, first.hasPrefix("PROJECTA-BACKUP") else { return nil }
        var out = Content(), current: String?
        for line in lines.dropFirst() {
            if line.hasPrefix("@@META ") {
                let body = String(line.dropFirst(7))
                if let i = body.firstIndex(of: "=") {
                    out.meta[body[..<i].trimmingCharacters(in: .whitespaces)] = body[body.index(after: i)...].trimmingCharacters(in: .whitespaces)
                }
            } else if line.hasPrefix("@@FILE ") {
                let name = line.dropFirst(7).trimmingCharacters(in: .whitespaces)
                // A file name is used as a path, so nothing but a plain name is allowed.
                let safe = !name.contains("/") && !name.contains("\\") && !name.contains("..") && name.hasSuffix(".txt")
                current = safe ? name : nil
                if let current, out.files[current] == nil { out.files[current] = [] }
            } else if let current {
                out.files[current]?.append(line)
            }
        }
        return out
    }

    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\t", with: " ")
    }

    private static func body(_ names: [String], _ files: [String: [String]]) -> [String] {
        names.flatMap { name in ["@@FILE \(name)"] + (files[name] ?? []) }
    }

    /// What goes to the computer. Journal lines leave the phone only when the user allowed it.
    static func forComputer(files: [String: [String]], changed: Set<String>, profileKeys: Set<String>, auto: Bool,
                            app: String, device: String, created: String, shareJournal: Bool) -> String {
        var data = files
        if !shareJournal { data["daily.txt"] = (files["daily.txt"] ?? []).filter { !$0.hasPrefix("J.") } }
        let head = [
            header, "@@META source=iphone", "@@META auto=\(auto ? 1 : 0)", "@@META app=\(app)", "@@META device=\(clean(device))",
            "@@META created=\(created)", "@@META changed=\(changed.filter(shared.contains).sorted().joined(separator: ","))",
            "@@META profileKeys=\(profileKeys.sorted().joined(separator: ","))",
        ]
        return Lines.join(head + body(shared, data))
    }

    static func full(files: [String: [String]], app: String, device: String, created: String) -> String {
        let head = [header, "@@META source=backup", "@@META app=\(app)", "@@META device=\(clean(device))", "@@META created=\(created)"]
        return Lines.join(head + body(all, files))
    }

    /// The date format in backup files.
    static func stamp(_ date: Date) -> String {
        let d = Day(date)
        return "\(d.key) \(Clock.text(Clock.minutes(of: date)))"
    }

    /// `key=value` lines of the answers from the computer.
    static func keyValues(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.components(separatedBy: "\n") {
            guard let i = line.firstIndex(of: "=") else { continue }
            let key = line[..<i].trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty { out[key] = line[line.index(after: i)...].trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        return out
    }
}

extension Backup.Content {
    /// Written by the Windows program: tasks are merged then, not replaced.
    var fromComputer: Bool { !["iphone", "backup"].contains(meta["source"] ?? "") }

    /// What is inside, for the question before loading.
    var summary: String {
        func rows(_ name: String) -> Int { (files[name] ?? []).filter { !$0.isEmpty }.count }
        var out: [String] = []
        if let made = meta["created"] { out.append(L("Создан: \(made)", "Created: \(made)")) }
        if let device = meta["device"], !device.isEmpty { out.append(L("Устройство: \(device)", "Device: \(device)")) }
        let tasks = Set((files["daily.txt"] ?? []).filter { $0.hasPrefix("T.") }.map { $0.components(separatedBy: ".")[1] }).count
        let days = Set((files["food.txt"] ?? []).compactMap { $0.components(separatedBy: "\t").first }).count
        out.append(L("Тренировок: \(rows("visits.txt")), задач: \(tasks), дней с едой: \(days)", "Workouts: \(rows("visits.txt")), tasks: \(tasks), days with food: \(days)"))
        return out.joined(separator: "\n")
    }
}

/// `key=value` files: profile and settings.
enum Profile {
    /// Later lines win. An empty value means that the key was cleared.
    static func parse(_ lines: [String]) -> [String: String] {
        var out: [String: String] = [:]
        for line in lines {
            guard let i = line.firstIndex(of: "=") else { continue }
            let key = line[..<i].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { out[key] = line[line.index(after: i)...].trimmingCharacters(in: .whitespaces) }
        }
        return out
    }

    /// Cleared keys are written as `key=`, otherwise the computer would keep the old value.
    static func lines(_ profile: [String: String], cleared: Set<String> = []) -> [String] {
        Set(profile.keys).union(cleared).sorted().map { "\($0)=\(Lines.clean(profile[$0] ?? ""))" }
    }
}

/// CSV for spreadsheets: a semicolon in Russian Excel, quotes where needed.
enum Csv {
    static func line(_ cells: [String]) -> String {
        cells.map { c in
            c.contains(where: { $0 == ";" || $0 == "\"" || $0 == "\n" }) ? "\"" + c.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : c
        }.joined(separator: ";")
    }

    static func file(_ rows: [[String]]) -> String { "\u{FEFF}" + rows.map(line).joined(separator: "\r\n") + "\r\n" }
}
